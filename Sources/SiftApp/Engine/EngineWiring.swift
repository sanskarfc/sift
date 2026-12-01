import Foundation
import CoreGraphics
import SiftCore

/// The one place the app chooses its engines: W1 (Ask, index), W2 (cleanup, tidy, rules, bundles, moves) and
/// W3 (`SystemHooks`). Settings the engines read live in `Settings.intelligence / sorting / system`; the app
/// binds to those fields directly, so there is one source of truth.
@MainActor
enum EngineHub {
    static let ask: AskEngine = LiveAsk()
    static let index: IndexPrivacy = LiveIndex()
    static let cleanup: CleanupEngine = LiveCleanup()
    static let tidy: TidyEngine = LiveTidy()
    static let rules: RuleParsing = LiveRules()
    static let bundles: BundleEngine = LiveBundles()
    static let bulk: BulkEngine = LiveBulk()
    static let system: SystemHooksProtocol = LiveSystem()
    static let extras: SortingExtras = LiveSortingExtras()

    /// At launch: resume the opt-in folder crawl where it left off.
    static func start(model: AppModel) {
        // Better search: resume preparing if it was not finished; loads nothing unless it is installed.
        BetterSearchUI.shared.start()
        let s = model.settings
        guard s.intelligence.crawlFolders, !s.watchedFolders.isEmpty else { return }
        Task { await IndexCrawler.shared.start(folders: s.watchedFolders.map { URL(fileURLWithPath: $0) }, settings: s) }
    }

    /// The app's live settings, read from any isolation.
    static func settings() async -> Settings { await MainActor.run { AppModel.shared.settings } }
}

/// A `Batch` from the history by the id an engine result carries.
private func batch(_ id: String?) async -> Batch? {
    guard let id else { return nil }
    return await Library.shared.history().first { $0.id.uuidString == id }
}

/// Keep the index in step with what a batch moved.
private func reindex(_ b: Batch?) async {
    for m in b?.moves ?? [] where !m.toTrash && m.effectiveKind == .move { await SearchIndex.shared.moved(from: m.from, to: m.to) }
}

// MARK: - Ask (W1)

struct LiveAsk: AskEngine {
    var isAvailable: Bool { true }

    func indexedCount() async -> Int { await SearchIndex.shared.count }

    func answer(_ question: String) async throws -> AskAnswer {
        let s = await EngineHub.settings()
        let a = await Ask.answer(question, writer: await Writers.available(settings: s))
        return Self.map(a)
    }

    static func map(_ a: Answer) -> AskAnswer {
        let route: AskAnswer.Route
        switch a.route {
        case .computed: route = .computed
        case .quoted: route = .quoted
        case .generated:
            let by = a.routeLabel.replacingOccurrences(of: "Written by ", with: "")
            route = .generated(by: by == "Sift Model" ? "the Sift Model" : by)
        case .none: route = .notFound
        }
        guard a.answered else { return AskAnswer(question: a.question, route: .notFound, text: a.text) }
        let citations = a.citations.enumerated().map { i, c in
            AskCitation(id: i + 1, url: URL(fileURLWithPath: c.path), page: c.page, quote: c.quote,
                        box: c.box.flatMap { $0.count == 4 ? CGRect(x: $0[0], y: $0[1], width: $0[2], height: $0[3]) : nil })
        }
        let rows = a.rows.enumerated().map { i, r in
            AskRow(id: i + 1, date: r.date.flatMap(Self.day), who: r.who ?? "", what: DocKind(rawValue: r.kind)?.label ?? r.kind,
                   amount: r.amount ?? "", value: r.value ?? 0,
                   citation: (a.citations.firstIndex { $0.path == r.path && $0.field == "amount" } ?? a.citations.firstIndex { $0.path == r.path }).map { $0 + 1 })
        }
        // Largest total first; amounts as the files print them.
        let totals = a.totals.sorted { $0.value > $1.value }.map { Format.money(($0.value * 100).rounded() / 100, symbol: $0.key) }
        var headline: String?
        if a.route == .computed {
            switch a.intent {
            case "total": headline = totals.isEmpty ? nil : totals.joined(separator: " + ")
            case "count": headline = "\(a.rows.count)"
            case "when", "latest", "earliest": headline = a.rows.first?.date.flatMap(Self.day)?.formatted(.dateTime.day().month(.abbreviated).year())
            default: break
            }
        }
        var out = AskAnswer(question: a.question, route: route, headline: headline, text: a.text, rows: rows,
                            totals: a.intent == "total" ? totals : [], citations: citations)
        out.fellBack = a.route != .generated && !a.notes.isEmpty
        return out
    }

    private static func day(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)
    }
}

// MARK: - Index privacy (W1)

struct LiveIndex: IndexPrivacy {
    var isAvailable: Bool { true }

    func status(folders: [URL]) async -> IndexStatus {
        let index = SearchIndex.shared
        let s = await index.status()
        let p = await IndexCrawler.shared.progress
        var out = IndexStatus(files: s.files, bytes: Int64(s.bytes), location: URL(fileURLWithPath: s.path))
        for f in folders {
            let stat = await index.stats(under: f)
            out.folders.append(IndexFolderStat(folder: f, files: stat.files, bytes: stat.bytes, indexed: !(await index.isExcluded(f.standardizedFileURL.path))))
        }
        out.crawlOn = await EngineHub.settings().intelligence.crawlFolders
        out.crawlDone = p.done; out.crawlTotal = p.total; out.crawlPaused = p.state == .paused
        return out
    }

    func setIndexed(_ on: Bool, folder: URL) async {
        if on { await SearchIndex.shared.include(folder: folder) } else { await SearchIndex.shared.exclude(folder: folder) }
    }
    func forget(folder: URL) async { await SearchIndex.shared.forget(folder: folder) }
    func forget(file: URL) async { await SearchIndex.shared.forget(file) }
    func erase() async {
        await IndexCrawler.shared.cancel()
        await SearchIndex.shared.erase()
    }

    func setCrawl(_ on: Bool) async {
        let s = await MainActor.run { () -> Settings in
            AppModel.shared.settings.intelligence.crawlFolders = on
            return AppModel.shared.settings
        }
        if on { await IndexCrawler.shared.start(folders: s.watchedFolders.map { URL(fileURLWithPath: $0) }, settings: s) }
        else { await IndexCrawler.shared.cancel() }
    }

    func setCrawlPaused(_ paused: Bool) async {
        if paused { await IndexCrawler.shared.pause() } else { await IndexCrawler.shared.resume() }
    }
}

// MARK: - Cleanup (W2)

struct LiveCleanup: CleanupEngine {
    var isAvailable: Bool { true }

    func find(in folders: [URL], unopenedMonths: Int) -> AsyncThrowingStream<CleanupFinding, Error> {
        AsyncThrowingStream { continuation in
            let task = Task.detached(priority: .userInitiated) {
                let s = await EngineHub.settings()
                var options = CleanupOptions(settings: s.sorting)
                options.unopenedMonths = unopenedMonths
                var kept = Set<String>()
                _ = Cleanup.report(folders, options: options) { section in
                    let mine: CleanupSection = switch section.kind {
                    case .installers: .installers
                    case .oldScreenshots: .screenshots
                    case .unopened: .unopened
                    case .largest: .largest
                    case .similarPhotos: .similarPhotos
                    }
                    var out: [CleanupItem] = []
                    for i in section.items {
                        out.append(CleanupItem(url: i.url, section: mine, size: Int64(i.size), reason: i.reason, set: i.keep))
                        // The shot Sift keeps is shown in its set, marked, and never checked.
                        if let keep = i.keep, kept.insert(keep).inserted {
                            let u = URL(fileURLWithPath: keep)
                            let size = (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                            out.append(CleanupItem(url: u, section: .similarPhotos, size: Int64(size), reason: L("Sift keeps this one"), set: keep, best: true))
                        }
                    }
                    continuation.yield(CleanupFinding(section: mine, items: out))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func apply(_ urls: [URL], action: CleanupAction) async throws -> (batch: Batch?, failures: [String]) {
        let r = await Cleanup.apply(urls, action: action == .trash ? .trash : .hold)
        let b = await batch(r.batch?.id)
        await reindex(b)
        return (b, r.skipped.map { ($0 as NSString).lastPathComponent + ": " + L("could not be moved") })
    }
}

// MARK: - Tidy (W2)

struct LiveTidy: TidyEngine {
    var isAvailable: Bool { true }

    func plan(for folder: URL) async throws -> TidyPlan {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue else {
            throw EngineError.failed(L("Sift cannot open %@.", folder.lastPathComponent))
        }
        let s = await EngineHub.settings()
        let p = await Task.detached(priority: .userInitiated) { FolderTidy.plan(folder, settings: s) }.value
        let root = URL(fileURLWithPath: p.folder, isDirectory: true)
        let made = FolderTidy.leavesAlone(settings: s)
        func tidyFolder(_ u: URL) -> TidyFolder {
            TidyFolder(url: u, isRepository: FileManager.default.fileExists(atPath: u.appendingPathComponent(".git").path),
                       siftCreated: made.contains(u.lastPathComponent.lowercased()))
        }
        var others = p.untouched.map { tidyFolder(root.appendingPathComponent($0, isDirectory: true)) }
        let groups = p.groups.map { g in
            // A folder already named like the group is where the others go; it stays put and is listed with the rest.
            if g.existing { others.append(tidyFolder(root.appendingPathComponent(g.name, isDirectory: true))) }
            return TidyGroup(name: g.name, folders: g.members.map { m in
                TidyFolder(url: m.url, isRepository: m.isRepository, siftCreated: false)
            }, reason: g.reason, suggested: g.suggested, checked: g.include && !g.suggested)
        }
        others.sort { $0.url.lastPathComponent.localizedStandardCompare($1.url.lastPathComponent) == .orderedAscending }
        return TidyPlan(root: root, groups: groups, others: others)
    }

    func apply(_ groups: [TidyGroup], in root: URL) async throws -> (batch: Batch?, failures: [String]) {
        let plan = SiftCore.TidyPlan(folder: root.path, groups: groups.map { g in
            SiftCore.TidyGroup(name: g.name, members: g.folders.map { TidyMember(path: $0.url.path, name: $0.url.lastPathComponent, isRepository: $0.isRepository) },
                               reason: g.reason, suggested: g.suggested, include: true)
        }, untouched: [])
        let r = await FolderTidy.apply(plan)
        let b = await batch(r.batch?.id)
        await reindexFolders(b)
        return (b, r.skipped.map { ($0.path as NSString).lastPathComponent + ": " + $0.reason })
    }

    /// A moved folder carries its indexed files with it.
    private func reindexFolders(_ b: Batch?) async {
        for m in b?.moves ?? [] { await SearchIndex.shared.moved(folder: m.from, to: m.to) }
    }
}

// MARK: - Plain-English rules (W2)

struct LiveRules: RuleParsing {
    var isAvailable: Bool { true }

    func parse(_ sentence: String, settings: Settings) async -> RuleParse {
        let r = RuleParser.parse(sentence)
        func parsed(_ rule: Rule) -> ParsedRule {
            var base = rule
            base.also = []
            return ParsedRule(rule: base, also: rule.also.map { RuleCondition(subject: $0.subject, value: $0.value) })
        }
        if r.understood, let rule = r.rule { return .understood(parsed(rule)) }
        if let nearest = r.nearest { return .closest(parsed(nearest)) }
        return .failed
    }

    /// The rule to store, with every AND condition.
    func rule(from parsed: ParsedRule) -> Rule {
        var r = parsed.rule
        r.also = parsed.also.map { Rule.Condition($0.subject, $0.value) }
        return r
    }

    func matchCount(_ parsed: ParsedRule, in files: [IndexedFile]) -> Int { RuleEngine.matchCount(rule(from: parsed), in: files) }
}

// MARK: - Receipt bundles (W2)

struct LiveBundles: BundleEngine {
    var isAvailable: Bool { true }
    static let kinds: Set<DocKind> = [.receipt, .invoice, .bill]

    /// Receipts, bills and invoices Sift has read inside `folder`, with what it read.
    private func documents(in folder: URL) async -> [(url: URL, analysis: Analysis)] {
        let root = folder.standardizedFileURL.path
        return await SearchIndex.shared.entries(kinds: Self.kinds)
            .filter { $0.path.hasPrefix(root + "/") && FileManager.default.fileExists(atPath: $0.path) }
            .map { ($0.url, $0.analysis) }
    }

    func plan(_ period: BundlePeriod, in folder: URL) async throws -> BundlePlan {
        let p: String = switch period {
        case .month(let y, let m): String(format: "%04d-%02d", y, m)
        case .year(let y): String(y)
        }
        let rows = ReceiptBundler.rows(await documents(in: folder), period: p, kinds: Self.kinds)
        let totals = ReceiptBundler.totals(rows).sorted { $0.value > $1.value }.map { Format.money(($0.value * 100).rounded() / 100, symbol: $0.key) }
        // Beside the finance documents when Sift has filed some, else in the folder itself.
        let finance = folder.appendingPathComponent("Finance", isDirectory: true)
        var isDir: ObjCBool = false
        let into = FileManager.default.fileExists(atPath: finance.path, isDirectory: &isDir) && isDir.boolValue ? finance : folder
        return BundlePlan(name: "Receipts \(p).zip", period: p, source: folder, folder: into, files: rows.map { URL(fileURLWithPath: $0.path) }, totals: totals)
    }

    func create(_ plan: BundlePlan) async throws -> (zip: URL, batch: UUID?) {
        do {
            let r = try await ReceiptBundler.bundle(await documents(in: plan.source), period: plan.period, into: plan.folder, kinds: Self.kinds)
            return (URL(fileURLWithPath: r.path), r.batch.flatMap { UUID(uuidString: $0.id) })
        } catch let e as AgentError {
            throw EngineError.failed(e.error)
        }
    }
}

// MARK: - Mac integration (W3)

struct LiveSystem: SystemHooksProtocol {
    var isAvailable: Bool { true }

    func backgroundStatus() async -> BackgroundStatus {
        let st = LaunchAgent.status()
        guard st.installed else { return .notInstalled }
        let last = await Library.shared.history().first { $0.origin == .agent }?.date
        return .on(lastRan: last)
    }

    func setBackgroundSorting(_ on: Bool) async -> BackgroundStatus {
        do {
            try await MainActor.run { try SystemHooks.setBackgroundSorting(on) }
            return await backgroundStatus()
        } catch {
            await MainActor.run { AppModel.shared.settings.system.backgroundSorting = false }
            return .failed((error as? LaunchAgent.Failure)?.description ?? error.localizedDescription)
        }
    }

    func requestFocusAccess() async -> Bool {
        await withCheckedContinuation { c in Task { @MainActor in SystemHooks.requestFocusAccess { c.resume(returning: $0) } } }
    }

    func play(_ sound: SiftSound) {
        let s: DropSound = switch sound { case .filed: .filed; case .held: .held; case .undone: .undo }
        Task { @MainActor in Sounds.shared.play(s, volume: AppModel.shared.settings.system.soundVolume) }
    }
}

// MARK: - Sorting extras (W2)

struct LiveSortingExtras: SortingExtras {
    var iCloudDownloads: URL? {
        // Isolated runs never offer the real iCloud Drive: a stand-in inside the run's data folder.
        if Debug.safe {
            let u = Settings.directory.appendingPathComponent("iCloud Drive/Downloads", isDirectory: true)
            try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
            return u
        }
        let p = FolderPreset.iCloudDownloads()
        return p.available ? URL(fileURLWithPath: p.path, isDirectory: true) : nil
    }
    var regionalFinancialYearStart: Int { FinancialYear.defaultStart() }
}

// MARK: - Bulk actions

/// Rename, Trash and Move on `Library`: one batch, undoable. Moves between folders (files already filed) use `Library.perform`.
struct LiveBulk: BulkEngine {
    /// The added folder a file lives in, at any depth.
    private func root(of u: URL, in roots: [URL]) -> URL? {
        let p = u.standardizedFileURL.path
        return roots.filter { p.hasPrefix($0.path + "/") }.max { $0.path.count < $1.path.count }
    }

    func preview(_ action: BulkAction, urls: [URL], settings: Settings) async -> [BulkChange] {
        let roots = settings.watchedFolders.map { URL(fileURLWithPath: $0).standardizedFileURL }
        let index = SearchIndex.shared
        var taken = Set<String>(), out: [BulkChange] = []
        for u in urls {
            let dir = u.deletingLastPathComponent().standardizedFileURL
            let here = await MainActor.run { shortLocation(u) }
            let ext = u.pathExtension, stem = u.deletingPathExtension().lastPathComponent
            var c = BulkChange(url: u, newName: u.lastPathComponent, newLocation: here)
            func named(_ s: String) -> String { let clean = Format.sanitize(s); return ext.isEmpty ? clean : clean + "." + ext }
            switch action {
            case .trash: c.newLocation = "Trash"
            case .siftNames:
                if let e = await index.entry(for: u) { c.newName = Namer.name(for: e.analysis, original: dir.appendingPathComponent(e.originalName), settings: settings) }
                else { c.skip = L("Sift has not read it") }
            case .replace(let find, let with):
                if find.isEmpty || stem.range(of: find, options: .caseInsensitive) == nil { c.skip = L("Does not contain “%@”", find) }
                else { c.newName = named(stem.replacingOccurrences(of: find, with: with, options: .caseInsensitive)) }
            case .add(let text, let before): c.newName = named(before ? text + stem : stem + text)
            case .move(let folder):
                if let root = root(of: u, in: roots) {
                    let target = root.appendingPathComponent(folder, isDirectory: true).standardizedFileURL
                    if dir.path == target.path { c.skip = L("Already there") } else { c.newLocation = root.lastPathComponent + "/" + folder }
                } else { c.skip = L("Not in a folder Sift sorts") }
            }
            if c.skip == nil, action != .trash {
                if case .move = action {} else if c.newName == u.lastPathComponent { c.skip = L("Name stays the same") }
                else if Format.sanitize((c.newName as NSString).deletingPathExtension).isEmpty { c.skip = L("Name would be empty") }
                else if !taken.insert(dir.path + "/" + c.newName.lowercased()).inserted || FileManager.default.fileExists(atPath: dir.appendingPathComponent(c.newName).path) { c.skip = L("Name is already taken") }
            }
            out.append(c)
        }
        return out
    }

    func apply(_ changes: [BulkChange], action: BulkAction, settings: Settings) async -> (batch: Batch?, failures: [String]) {
        let going = changes.filter { $0.skip == nil }
        if case .move(let folder) = action {
            let roots = settings.watchedFolders.map { URL(fileURLWithPath: $0).standardizedFileURL }
            var ops: [FileOp] = []
            for c in going {
                guard let root = root(of: c.url, in: roots) else { continue }
                var op = FileOp.move(c.url, to: root.appendingPathComponent(folder, isDirectory: true).appendingPathComponent(c.url.lastPathComponent), category: folder)
                if let a = await SearchIndex.shared.entry(for: c.url)?.analysis { op.analysis = a }
                ops.append(op)
            }
            let r = await Library.shared.perform(ops, origin: .manual)
            await reindex(r.batch)
            return (r.batch, r.failures.map { "\($0.0.from.lastPathComponent): \($0.1)" })
        }
        var s = settings
        s.addFinderTags = false; s.sortEnabled = true; s.disabledCategories = []
        var proposals: [Proposal] = []
        for c in going {
            let known = await SearchIndex.shared.entry(for: c.url)?.analysis ?? Analysis()
            // Renames stay in their folder: an empty category with sorting on keeps the file where it is.
            var p = Proposal(source: c.url, newName: c.newName, category: "", analysis: known)
            if case .trash = action { p.category = Proposal.trash }
            proposals.append(p)
        }
        let r = await Library.shared.apply(proposals, settings: s, origin: .manual)
        await reindex(r.batch)
        return (r.batch, r.failures.map { "\($0.0.originalName): \($0.1)" })
    }
}
