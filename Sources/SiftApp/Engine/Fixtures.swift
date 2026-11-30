import AppKit
import SiftCore

// Stand-ins for the engines W1, W2 and W3 are building, used only in isolated runs (SIFT_DATA_DIR or SIFT_DEBUG).
// They work on the synthetic files of that run and go through `Library.apply`, so what they do is real and undoable,
// but their finders are deliberately simple. Nothing here ships as product behaviour.

// MARK: - Ask

final class FixtureAsk: AskEngine, @unchecked Sendable {
    let isAvailable = true

    private struct Doc { let url: URL; let a: Analysis; let text: String }

    @MainActor private func corpus() -> [Doc] {
        let m = AppModel.shared
        var out: [String: Doc] = [:]
        for f in m.library { out[f.path] = Doc(url: f.url, a: f.analysis, text: f.text) }
        for s in m.scans { for i in s.items { if let p = i.proposal { out[p.source.path] = Doc(url: p.source, a: p.analysis, text: p.analysis.excerpt) } } }
        return out.values.sorted { $0.url.lastPathComponent < $1.url.lastPathComponent }
    }

    @MainActor func indexedCount() async -> Int { corpus().count }

    @MainActor func answer(_ question: String) async throws -> AskAnswer {
        try? await Task.sleep(for: .milliseconds(450))
        let q = question.lowercased()
        let stop: Set<String> = ["how", "much", "many", "did", "do", "does", "i", "spend", "spent", "at", "in", "on", "the", "my", "is", "are", "when", "what", "which", "who", "to", "of", "a", "an",
                                 "total", "list", "show", "me", "for", "from", "was", "over", "under", "pay", "paid", "have", "there", "all", "says", "say", "about", "summarise", "summarize", "it", "and"]
        var words = q.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        let months = Calendar.current.monthSymbols.map { $0.lowercased() }
        let month = words.compactMap { w in months.firstIndex { $0 == w || ($0.prefix(3) == w && w.count == 3) } }.first.map { $0 + 1 }
        words.removeAll { w in stop.contains(w) || months.contains { $0 == w || $0.prefix(3) == w } }
        let terms = words.map { $0.hasSuffix("s") && $0.count > 4 ? String($0.dropLast()) : $0 }
        guard !terms.isEmpty else { return AskAnswer(question: question, route: .notFound, text: "") }
        let cal = Calendar.current
        let hits = corpus().filter { d in
            let hay = [d.a.who, d.a.what, d.a.place, d.a.kind.label, d.a.category, d.url.lastPathComponent, d.text].compactMap { $0 }.joined(separator: " ").lowercased()
            return terms.allSatisfy { hay.contains($0) } && (month == nil || d.a.date.map { cal.component(.month, from: $0) == month } ?? false)
        }
        guard !hits.isEmpty else { return AskAnswer(question: question, route: .notFound, text: "") }
        func cite(_ d: Doc, _ field: Field, _ n: Int) -> AskCitation {
            let e = d.a.evidence.first { $0.field == field && $0.box != nil } ?? d.a.evidence.first { $0.box != nil }
            let line = e.flatMap { ev in d.a.regions.first { $0.page == ev.page && $0.text.contains(ev.text) }?.text } ?? e?.text
            return AskCitation(id: n, url: d.url, page: e?.page ?? 0, quote: line ?? String(d.text.prefix(90)), box: e?.box)
        }
        let who = hits.compactMap(\.a.who).first
        let period = month.map { " dated " + Calendar.current.monthSymbols[$0 - 1] + (hits.compactMap(\.a.date).first.map { " \(cal.component(.year, from: $0))" } ?? "") } ?? ""

        if q.contains("how much") || q.contains("total") || q.contains("spen") || q.contains("how many") || q.hasPrefix("which") || q.hasPrefix("list") {
            let priced = hits.filter { $0.a.amount != nil }.sorted { ($0.a.date ?? .distantPast) < ($1.a.date ?? .distantPast) }
            let counting = q.contains("how many")
            let used = counting || priced.isEmpty ? hits : priced
            var rows: [AskRow] = [], cites: [AskCitation] = [], sums: [String: Double] = [:]
            for (i, d) in used.enumerated() {
                let money = d.a.amount.flatMap { Parse.amount(in: $0) }
                let symbol = money.map { String($0.display.prefix { !$0.isNumber }).trimmingCharacters(in: .whitespaces) } ?? ""
                if let money { sums[symbol, default: 0] += money.number }
                rows.append(AskRow(id: i + 1, date: d.a.date, who: d.a.who ?? "", what: d.a.kind.label, amount: d.a.amount ?? "", value: money?.number ?? 0, citation: i + 1))
                cites.append(cite(d, priced.isEmpty ? .who : .amount, i + 1))
            }
            let totals = sums.sorted { $0.value > $1.value }.map { Format.money($0.value, symbol: $0.key) }
            let kind = Set(used.map(\.a.kind)).count == 1 ? used[0].a.kind.label.lowercased() : "file"
            let n = used.count
            let noun = n == 1 ? kind : kind + "s"
            let lead = n == 1 ? "One" : (NumberFormatter.localizedString(from: NSNumber(value: n), number: .spellOut).capitalized)
            let text = "\(lead) \(noun)\(who.map { Set(used.compactMap(\.a.who)).count == 1 ? " from \($0)" : "" } ?? "")\(period)."
            let listing = q.hasPrefix("which") || q.hasPrefix("list")
            return AskAnswer(question: question, route: .computed, headline: counting ? "\(n)" : listing ? nil : totals.joined(separator: " + "),
                             text: text, rows: rows, totals: counting ? [] : totals, citations: cites)
        }
        let best = hits[0]
        if q.hasPrefix("when"), let d = hits.first(where: { $0.a.date != nil }), let date = d.a.date {
            let name = (d.url.lastPathComponent as NSString).deletingPathExtension
            return AskAnswer(question: question, route: .quoted, headline: date.formatted(.dateTime.day().month(.abbreviated).year()),
                             text: "\(name) is dated \(date.formatted(.dateTime.day().month(.wide).year())).", citations: [cite(d, .date, 1)])
        }
        let engine = AppModel.shared.settings.engine
        let cites = hits.prefix(3).enumerated().map { cite($0.element, .who, $0.offset + 1) }
        if engine != "builtIn", q.hasPrefix("what") || q.hasPrefix("summar") || q.hasPrefix("who") {
            let parts = [best.a.who.map { "It is from \($0)" }, best.a.date.map { "dated \($0.formatted(.dateTime.day().month(.wide).year()))" }, best.a.amount.map { "for \($0)" }].compactMap { $0 }
            return AskAnswer(question: question, route: .generated(by: engine == "apple" ? "Apple Intelligence" : "the Sift Model"),
                             text: "\(best.a.kind.label) \((best.url.lastPathComponent as NSString).deletingPathExtension). \(parts.joined(separator: ", ")).", citations: cites)
        }
        return AskAnswer(question: question, route: .quoted, text: "“\(cites[0].quote)”", citations: cites)
    }
}

// MARK: - Cleanup

final class FixtureCleanup: CleanupEngine, @unchecked Sendable {
    let isAvailable = true

    func find(in folders: [URL], unopenedMonths: Int) async throws -> [CleanupItem] {
        try? await Task.sleep(for: .milliseconds(500))
        let fm = FileManager.default
        var out: [CleanupItem] = []
        let day = Date.FormatStyle().day().month(.abbreviated)
        for folder in folders {
            let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey]
            var urls = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
            // One level down as well, so files Sift already filed are found; never inside a project.
            for sub in urls where (try? sub.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true && sub.pathExtension.isEmpty
                && !["Cleanup", "Duplicates"].contains(sub.lastPathComponent) && !Scanner.isInsideRepository(sub) && !fm.fileExists(atPath: sub.appendingPathComponent("README.md").path) {
                urls += (try? fm.contentsOfDirectory(at: sub, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
            }
            var files: [(URL, Int64, Date)] = []
            for u in urls {
                guard let v = try? u.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey]), v.isDirectory != true else { continue }
                files.append((u, Int64(v.fileSize ?? 0), v.contentModificationDate ?? Date()))
            }
            let cutoff = Calendar.current.date(byAdding: .month, value: -unopenedMonths, to: Date()) ?? Date()
            for (u, size, date) in files {
                let ext = u.pathExtension.lowercased(), name = u.deletingPathExtension().lastPathComponent
                if ["dmg", "pkg"].contains(ext) {
                    let app = name.split { $0 == "-" || $0 == "_" || $0 == " " }.first.map(String.init) ?? name
                    out.append(CleanupItem(url: u, section: .installers, size: size, reason: "\(app) is in Applications"))
                } else if name.hasPrefix("Screenshot"), Date().timeIntervalSince(date) > 30 * 86400 {
                    out.append(CleanupItem(url: u, section: .screenshots, size: size, reason: "Taken \(date.formatted(day)), not opened since"))
                } else if date < cutoff, !name.hasPrefix("IMG_") {
                    out.append(CleanupItem(url: u, section: .unopened, size: size, reason: "Last opened \(date.formatted(day.year()))"))
                }
            }
            for (i, f) in files.sorted(by: { $0.1 > $1.1 }).prefix(4).enumerated() where f.1 > 200_000 {
                out.append(CleanupItem(url: f.0, section: .largest, size: f.1, reason: i == 0 ? "Largest file in \(folder.lastPathComponent)" : "One of the largest in \(folder.lastPathComponent)"))
            }
            // Shots whose names differ only by their last digit stand in for near-identical photos.
            let shots = Dictionary(grouping: files.filter { $0.0.lastPathComponent.hasPrefix("IMG_") && ["jpg", "jpeg", "heic", "png"].contains($0.0.pathExtension.lowercased()) }) {
                String($0.0.deletingPathExtension().lastPathComponent.dropLast())
            }
            for (key, set) in shots.sorted(by: { $0.key < $1.key }) where set.count > 1 {
                let ranked = set.sorted { $0.1 > $1.1 }
                for (i, f) in ranked.enumerated() {
                    out.append(CleanupItem(url: f.0, section: .similarPhotos, size: f.1, reason: i == 0 ? "Sharpest, highest resolution" : i == 1 ? "Slightly blurred" : "Smaller copy",
                                           set: folder.path + "/" + key, best: i == 0))
                }
            }
        }
        return out
    }

    func apply(_ urls: [URL], action: CleanupAction) async throws -> (batch: Batch?, failures: [String]) {
        let proposals = urls.map { Proposal(source: $0, newName: $0.lastPathComponent, category: action == .trash ? Proposal.trash : "Cleanup", analysis: Analysis(category: action == .trash ? "Trash" : "Cleanup")) }
        var s = await MainActor.run { AppModel.shared.settings }
        s.sortEnabled = true; s.addFinderTags = false
        let r = await Library.shared.apply(proposals, settings: s, origin: .cleanup)
        return (r.batch, r.failures.map { "\($0.0.originalName): \($0.1)" })
    }
}

// MARK: - Tidy

final class FixtureTidy: TidyEngine, @unchecked Sendable {
    let isAvailable = true

    func plan(for folder: URL) async throws -> TidyPlan {
        try? await Task.sleep(for: .milliseconds(400))
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [.skipsHiddenFiles]) else {
            throw EngineError.failed(L("Sift cannot open %@.", folder.lastPathComponent))
        }
        let made = Set(DocKind.allCases.map(\.defaultCategory) + ["Cleanup", "Duplicates"])
        let dirs = urls.filter { u in
            let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            return v?.isDirectory == true && v?.isPackage != true
        }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map { TidyFolder(url: $0, isRepository: fm.fileExists(atPath: $0.appendingPathComponent(".git").path), siftCreated: made.contains($0.lastPathComponent)) }
        func prefix(_ name: String) -> String? {
            let parts = name.split { $0 == "-" || $0 == "_" || $0 == " " }
            guard parts.count > 1 else { return nil }
            return parts.count > 2 && parts[1].count > 2 && dirs.filter({ $0.url.lastPathComponent.hasPrefix(parts[0] + "-" + parts[1]) }).count > 1 ? parts[0] + "-" + parts[1] : String(parts[0])
        }
        var byPrefix: [String: [TidyFolder]] = [:]
        for d in dirs where !d.siftCreated { if let p = prefix(d.url.lastPathComponent) { byPrefix[p.lowercased(), default: []].append(d) } }
        var groups: [TidyGroup] = [], used = Set<URL>()
        for (_, members) in byPrefix.sorted(by: { $0.key < $1.key }) where members.count > 1 && !dirs.contains(where: { $0.url.lastPathComponent.lowercased() == prefix(members[0].url.lastPathComponent)?.lowercased() }) {
            let name = prefix(members[0].url.lastPathComponent) ?? ""
            groups.append(TidyGroup(name: name, folders: members, reason: members.count == 2 ? "Both start with “\(name)”." : "They all start with “\(name)”."))
            used.formUnion(members.map(\.url))
        }
        // One group by a shared last word, standing in for the model's semantic suggestion.
        let rest = dirs.filter { !used.contains($0.url) && !$0.siftCreated }
        let byTail = Dictionary(grouping: rest) { $0.url.lastPathComponent.split { $0 == "-" || $0 == "_" || $0 == " " }.last.map { $0.lowercased() } ?? "" }
        if let (tail, members) = byTail.filter({ $0.value.count > 1 && $0.key.count > 2 }).sorted(by: { $0.key < $1.key }).first {
            groups.append(TidyGroup(name: tail.capitalized, folders: members, reason: "These look related, but their names do not match.", suggested: true, checked: false))
            used.formUnion(members.map(\.url))
        }
        return TidyPlan(root: folder, groups: groups, others: dirs.filter { !used.contains($0.url) })
    }

    func apply(_ groups: [TidyGroup], in root: URL) async throws -> (batch: Batch?, failures: [String]) {
        let proposals = groups.flatMap { g in g.folders.map { Proposal(source: $0.url, newName: $0.url.lastPathComponent, category: g.name, analysis: Analysis(category: g.name)) } }
        var s = await MainActor.run { AppModel.shared.settings }
        s.sortEnabled = true; s.addFinderTags = false; s.disabledCategories = []
        let r = await Library.shared.apply(proposals, settings: s, origin: .tidy)
        return (r.batch, r.failures.map { "\($0.0.originalName): \($0.1)" })
    }
}

// MARK: - Plain-English rules

final class FixtureRuleParser: RuleParsing, @unchecked Sendable {
    let isAvailable = true

    func parse(_ sentence: String, settings: Settings) async -> RuleParse {
        try? await Task.sleep(for: .milliseconds(250))
        let s = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        func capture(_ pattern: String) -> [String]? {
            guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
                  let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
            return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]).trimmingCharacters(in: .whitespaces) } ?? "" }
        }
        let folderTail = #"(?:goes?|go|file[ds]?|put|move[ds]?)\s+(?:in|into|under|to)\s+(.+)$"#
        if let c = capture(#"^(?:anything|everything|files?|documents?)?\s*from\s+(.+?)\s+(over|above|under|below)\s+[$₹€£]?\s*([\d,.]+)\s+"# + folderTail) {
            let amount = c[2].replacingOccurrences(of: ",", with: "")
            return .understood(ParsedRule(rule: .route(.from, c[0], to: c[3]), also: [RuleCondition(subject: ["over", "above"].contains(c[1].lowercased()) ? .amountOver : .amountUnder, value: amount)]))
        }
        if let c = capture(#"^(?:anything|everything|files?|documents?)?\s*from\s+(.+?)\s+"# + folderTail) { return .understood(ParsedRule(rule: .route(.from, c[0], to: c[1]))) }
        if let c = capture(#"^(?:all\s+)?(\w+?)s?\s+"# + folderTail), let k = DocKind.allCases.first(where: { $0.label.lowercased() == c[0].lowercased() || $0.rawValue.lowercased() == c[0].lowercased() }) {
            return .understood(ParsedRule(rule: .route(.kind, k.label, to: c[1])))
        }
        if let c = capture(#"^call\s+(.+?)\s+(?:just\s+)?(?:as\s+)?(.+)$"#), !c[1].isEmpty, s.lowercased().contains(" just ") || s.contains("→") == false, c[0] != c[1] { return .understood(ParsedRule(rule: .alias(c[0], to: c[1]))) }
        if let c = capture(#"^(?:never|don'?t|do not)\s+(?:touch|rename|move|sort)\s+(?:anything|files?)?\s*(?:in|inside)\s+(.+)$"#) { return .understood(ParsedRule(rule: .ignore(.inFolder, c[0]))) }
        if let c = capture(#"^(?:never|don'?t|do not)\s+rename\s+(?:anything|files?)?\s*from\s+(.+)$"#) { return .understood(ParsedRule(rule: .ignore(.from, c[0], rename: true))) }
        // Nearest thing Sift can offer: a sender it knows, mentioned anywhere in the sentence.
        let senders = await MainActor.run { Set(AppModel.shared.library.compactMap(\.analysis.who)) }
        if let who = senders.first(where: { w in w.split(separator: " ").contains { s.localizedCaseInsensitiveContains($0) && $0.count > 3 } }) {
            return .closest(ParsedRule(rule: .route(.from, who, to: "Work")))
        }
        return .failed
    }

    func rule(from parsed: ParsedRule) -> Rule { parsed.rule }

    func matchCount(_ parsed: ParsedRule, in files: [IndexedFile]) -> Int {
        files.filter { f in
            parsed.rule.matches(f.analysis, url: f.url, text: f.text) && parsed.also.allSatisfy { c in
                var r = parsed.rule; r.subject = c.subject; r.value = c.value
                return r.matches(f.analysis, url: f.url, text: f.text)
            }
        }.count
    }
}

// MARK: - Index privacy

final class FixtureIndex: IndexPrivacy, @unchecked Sendable {
    let isAvailable = true
    private var excluded = Set<String>(), forgotten = Set<String>(), crawlOn = false, paused = false

    @MainActor func status(folders: [URL]) async -> IndexStatus {
        let m = AppModel.shared
        var st = IndexStatus(location: Settings.directory.appendingPathComponent("index.sqlite"))
        for f in folders {
            let root = f.standardizedFileURL.path
            let files = m.library.filter { $0.path.hasPrefix(root + "/") && !forgotten.contains($0.path) }
            let on = !excluded.contains(root)
            let bytes = Int64(files.reduce(0) { $0 + $1.text.utf8.count + 2400 })
            st.folders.append(IndexFolderStat(folder: f, files: on ? files.count : 0, bytes: on ? bytes : 0, indexed: on))
        }
        st.files = st.folders.reduce(0) { $0 + $1.files }
        st.bytes = st.folders.reduce(0) { $0 + $1.bytes }
        st.crawlOn = crawlOn; st.crawlPaused = paused
        if crawlOn { st.crawlDone = 212; st.crawlTotal = 1940 }
        return st
    }
    func setIndexed(_ on: Bool, folder: URL) async { let p = folder.standardizedFileURL.path; if on { excluded.remove(p) } else { excluded.insert(p) } }
    @MainActor func forget(folder: URL) async { let root = folder.standardizedFileURL.path; for f in AppModel.shared.library where f.path.hasPrefix(root + "/") { forgotten.insert(f.path) } }
    func forget(file: URL) async { forgotten.insert(file.standardizedFileURL.path) }
    @MainActor func erase() async { for f in AppModel.shared.library { forgotten.insert(f.path) } }
    func setCrawl(_ on: Bool) async { crawlOn = on; paused = false }
    func setCrawlPaused(_ p: Bool) async { paused = p }
}

// MARK: - Receipt bundles

final class FixtureBundles: BundleEngine, @unchecked Sendable {
    let isAvailable = true

    @MainActor func plan(_ period: BundlePeriod, in folder: URL) async throws -> BundlePlan {
        let cal = Calendar.current
        let root = folder.standardizedFileURL.path
        let files = AppModel.shared.library.filter { f in
            guard [.receipt, .bill, .invoice].contains(f.analysis.kind), f.path.hasPrefix(root + "/"), let d = f.analysis.date else { return false }
            switch period {
            case .month(let y, let m): return cal.component(.year, from: d) == y && cal.component(.month, from: d) == m
            case .year(let y): return cal.component(.year, from: d) == y
            }
        }.sorted { ($0.analysis.date ?? .distantPast) < ($1.analysis.date ?? .distantPast) }
        var sums: [String: Double] = [:]
        for f in files { if let m = f.analysis.amount.flatMap({ Parse.amount(in: $0) }) { sums[String(m.display.prefix { !$0.isNumber }).trimmingCharacters(in: .whitespaces), default: 0] += m.number } }
        let name: String
        switch period {
        case .month(let y, let m): name = String(format: "Receipts %04d-%02d.zip", y, m)
        case .year(let y): name = "Receipts \(y).zip"
        }
        return BundlePlan(name: name, folder: folder.appendingPathComponent("Finance"), files: files.map(\.url), totals: sums.sorted { $0.value > $1.value }.map { Format.money($0.value, symbol: $0.key) })
    }

    /// Pretends: writing the ZIP and recording it for Undo is W2's `Bundles.create`.
    func create(_ plan: BundlePlan) async throws -> (zip: URL, batch: UUID?) { (plan.folder.appendingPathComponent(plan.name), nil) }
}

// MARK: - Mac integration

final class FixtureSystem: SystemHooksProtocol, @unchecked Sendable {
    let isAvailable = true
    private var on = false
    func backgroundStatus() async -> BackgroundStatus { on ? .on(lastRan: Date().addingTimeInterval(-120)) : .notInstalled }
    func setBackgroundSorting(_ value: Bool) async -> BackgroundStatus { on = value; return await backgroundStatus() }
    func play(_ sound: SiftSound) { DispatchQueue.main.async { NSSound(named: sound == .filed ? "Glass" : sound == .held ? "Tink" : "Pop")?.play() } }
}

final class FixtureSortingExtras: SortingExtras, @unchecked Sendable {
    /// A stand-in inside the isolated data folder; the real one is never touched in a fixture run.
    var iCloudDownloads: URL? {
        let u = Settings.directory.appendingPathComponent("iCloud Drive/Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    var regionalFinancialYearStart: Int { ["IN": 4, "GB": 4, "AU": 7, "NZ": 4, "JP": 4][Locale.current.region?.identifier ?? ""] ?? 1 }
}

// MARK: - Synthetic files for screenshots and walkthroughs

enum FixtureFiles {
    private static func pdf(_ url: URL, _ lines: [(String, CGFloat, Bool, CGFloat, CGFloat)]) {
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
        ctx.beginPDFPage(nil)
        let g = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = g
        for (text, size, bold, x, y) in lines {
            (text as NSString).draw(at: CGPoint(x: x, y: 792 - y - size), withAttributes: [.font: bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size), .foregroundColor: NSColor.black])
        }
        NSGraphicsContext.restoreGraphicsState()
        ctx.endPDFPage(); ctx.closePDF()
    }

    private static func age(_ url: URL, days: Int) {
        let d = Date().addingTimeInterval(-Double(days) * 86400)
        try? FileManager.default.setAttributes([.modificationDate: d, .creationDate: d], ofItemAtPath: url.path)
    }

    /// Bills, invoices and a ticket Ask can answer questions about.
    static func documents(in folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (i, bill) in [("02 Nov 2026", "1,284.00"), ("09 Nov 2026", "1,284.00"), ("23 Nov 2026", "1,244.00"), ("12 Oct 2026", "986.00")].enumerated() {
            pdf(folder.appendingPathComponent("scan_000\(i + 1).pdf"), [
                ("DAILY BASKET", 22, true, 60, 60), ("Fresh groceries · Indiranagar, Bengaluru", 10, false, 60, 90),
                ("TAX INVOICE / BILL", 12, true, 60, 130), ("Bill no. DB-\(4410 + i)", 10, false, 60, 150), ("Date: \(bill.0)", 10, false, 400, 150),
                ("Item", 9, true, 60, 200), ("Amount", 9, true, 470, 200),
                ("Vegetables and fruit", 11, false, 60, 222), ("₹612.00", 11, false, 470, 222),
                ("Dairy", 11, false, 60, 244), ("₹288.00", 11, false, 470, 244),
                ("Household", 11, false, 60, 266), ("₹\(i == 3 ? "86" : i == 2 ? "344" : "384").00", 11, false, 470, 266),
                ("Grand Total", 12, true, 360, 320), ("₹\(bill.1)", 12, true, 470, 320),
                ("Paid by UPI. Thank you for shopping at Daily Basket.", 9, false, 60, 380),
            ])
        }
        for (i, inv) in [("02 Oct 2026", "138.80"), ("02 Nov 2026", "142.10")].enumerated() {
            pdf(folder.appendingPathComponent("invoice (\(i + 3)).pdf"), [
                ("Nimbus Cloud Services, Inc.", 20, true, 60, 60), ("410 Townsend St, San Francisco, CA 94107", 10, false, 60, 88),
                ("INVOICE", 30, true, 400, 56), ("Invoice no. NIM-2026-86\(i)2", 10, false, 400, 100), ("Issued \(inv.0)", 10, false, 400, 116),
                ("BILL TO", 9, true, 60, 170), ("Lumen Studio LLP", 12, true, 60, 186),
                ("Managed PostgreSQL — db.m3", 11, false, 60, 262), ("$\(inv.1)", 11, false, 470, 262),
                ("Total", 12, true, 360, 320), ("$\(inv.1)", 12, true, 470, 320),
            ])
        }
        pdf(folder.appendingPathComponent("eticket-7781.pdf"), [
            ("Indus Airways", 22, true, 60, 60), ("E-TICKET", 14, true, 430, 66),
            ("Passenger: Rohan Mehta", 11, false, 60, 120), ("Booking reference: QX7L2P", 11, false, 60, 140),
            ("Flight IA 302", 12, true, 60, 190), ("Delhi (DEL) to Tokyo (NRT)", 12, false, 60, 210),
            ("Departure: 16 Nov 2026, 21:40", 11, false, 60, 232), ("Seat 23A · Economy", 11, false, 60, 252),
        ])
    }

    /// Installers, old screenshots, stale and large files, and bursts of shots for Cleanup.
    static func clutter(in folder: URL) {
        let fm = FileManager.default
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        func blob(_ name: String, kb: Int, days: Int) {
            let u = folder.appendingPathComponent(name)
            fm.createFile(atPath: u.path, contents: Data(count: kb * 1024))
            age(u, days: days)
        }
        func picture(_ name: String, side: Int, hue: CGFloat, days: Int) {
            let img = NSImage(size: NSSize(width: side, height: side * 3 / 4))
            img.lockFocus()
            NSGradient(colors: [NSColor(hue: hue, saturation: 0.55, brightness: 0.95, alpha: 1), NSColor(hue: hue + 0.08, saturation: 0.7, brightness: 0.55, alpha: 1)])?.draw(in: NSRect(origin: .zero, size: img.size), angle: 80)
            NSColor(white: 1, alpha: 0.85).setFill(); NSBezierPath(ovalIn: NSRect(x: Double(side) * 0.62, y: Double(side) * 0.42, width: Double(side) * 0.14, height: Double(side) * 0.14)).fill()
            img.unlockFocus()
            let u = folder.appendingPathComponent(name)
            if let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let data = rep.representation(using: name.hasSuffix("png") ? .png : .jpeg, properties: [.compressionFactor: 0.9]) { try? data.write(to: u) }
            age(u, days: days)
        }
        blob("Figma-124.3.dmg", kb: 4200, days: 40); blob("Zoom-6.2.pkg", kb: 2600, days: 75); blob("Blender-4.2.dmg", kb: 6100, days: 12)
        for (i, d) in [120, 96, 64, 41].enumerated() { picture("Screenshot 2026-0\(6 + i)-1\(i) at 10.12.4\(i).png", side: 640, hue: 0.55 + CGFloat(i) * 0.05, days: d) }
        blob("conference-talk-raw.mov", kb: 9800, days: 20); blob("q2-design-review.key", kb: 3300, days: 230); blob("old-laptop-backup.zip", kb: 7400, days: 400)
        blob("lease-draft-v2.docx", kb: 180, days: 290)
        for (i, side) in [1600, 1280, 800].enumerated() { picture("IMG_447\(i + 1).jpg", side: side, hue: 0.07, days: 9) }
        for (i, side) in [1500, 1100].enumerated() { picture("IMG_512\(i + 1).jpg", side: side, hue: 0.33, days: 5) }
    }

    /// Sibling project folders for Tidy, two of them git repositories.
    static func projects(in folder: URL) {
        let fm = FileManager.default
        for name in ["paper-era-web", "paper-era-api", "paper-era-docs", "supahealth-ios", "supahealth-web", "invoices-lumen", "brand refresh lumen", "notes", "Archive", "Finance"] {
            let d = folder.appendingPathComponent(name, isDirectory: true)
            try? fm.createDirectory(at: d, withIntermediateDirectories: true)
            fm.createFile(atPath: d.appendingPathComponent("README.md").path, contents: Data("# \(name)\n".utf8))
            if name.hasSuffix("-web") || name.hasSuffix("-api") || name.hasSuffix("-ios") { try? fm.createDirectory(at: d.appendingPathComponent(".git"), withIntermediateDirectories: true) }
        }
    }
}
