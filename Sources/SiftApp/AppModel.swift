import SwiftUI
import AppKit
import Combine
import SiftCore

// MARK: - Review data

typealias Band = Analysis.Band

extension Proposal {
    /// Kinds that are filed by type but keep their name.
    var sortsOnly: Bool { [.archive, .installer, .audio, .video, .ebook].contains(analysis.kind) }
    var folderLabel: String { goesToTrash ? "Trash" : category }
}

struct ReviewItem: Identifiable, Hashable {
    let url: URL
    /// `url.path`, worked out once: lists ask for it per row on every render.
    let path: String
    var proposal: Proposal?
    var checked = false
    var edited = false
    var forced = false
    var dismissed = false
    var resolvedAt: Date?
    var failure: String?
    var id: URL { url }

    init(url: URL, proposal: Proposal? = nil, checked: Bool = false) {
        self.url = url; self.path = url.path; self.proposal = proposal; self.checked = checked
    }

    var band: Band { edited || forced ? .sure : (proposal?.analysis.band ?? .leftAlone) }

    var leftAloneReason: String? {
        guard let p = proposal else { return nil }
        if dismissed { return "Left alone" }
        if edited || forced { return nil }
        if p.goesToTrash { return nil }
        switch p.leftAloneReason {
        case .ignoredByRule: return "Ignored by rule"
        case .project: return p.analysis.kind == .code ? "Code stays put" : "Inside a project"
        case .unreadable: return "Could not read"
        case .unsure: return "Not sure enough"
        // Kept names can still be filed by type.
        case .sortedByTypeOnly: return p.category.isEmpty ? "Name kept" : nil
        case .alreadyNamed: return p.category.isEmpty || p.analysis.band == .leftAlone ? "Already named" : nil
        case nil: return p.renames || !p.category.isEmpty ? nil : "Nothing to change"
        }
    }

    /// The specific doubt, in at most three words. Check band only.
    var doubt: String? {
        guard let p = proposal, band == .check, leftAloneReason == nil else { return nil }
        guard let d = p.analysis.doubts.first else { return "Worth a look" }
        switch d {
        case "Two totals found": return "Two totals"
        case "No total found": return "No total found"
        case "Amount may be misread": return "Check the amount"
        case "Several dates, none labelled": return "Several dates"
        case "Couldn't tell who it's from": return "Sender unclear"
        default: return d.split(separator: " ").prefix(3).joined(separator: " ")
        }
    }

    var isActionable: Bool { proposal != nil && leftAloneReason == nil }
    var defaultChecked: Bool { isActionable && (band == .sure || (proposal?.sortsOnly ?? false) || proposal?.goesToTrash == true) }
}

struct SortResult: Equatable {
    var batchID: UUID?
    var count = 0
    var byCategory: [String] = []
    var counts: [String: Int] = [:]
    var leftAlone = 0
    var inbox = 0
    var waiting = 0
    var failures: [String] = []
    var revealURL: URL?
    var renameOnly = false
}

@MainActor
final class FolderScan: ObservableObject, Identifiable {
    enum Phase: Equatable { case idle, scanning, ready, sorting, done }
    enum Access: Equatable { case ok, denied, missing }

    let folder: URL
    @Published var phase: Phase = .idle
    /// Every change bumps `AppModel.itemsVersion`, so folder lists derived from all rows are rebuilt only then.
    @Published var items: [ReviewItem] = [] { didSet { AppModel.itemsVersion &+= 1 } }
    var done = 0 { willSet { if !batching { objectWillChange.send() } } }
    var total = 0 { willSet { if !batching { objectWillChange.send() } } }
    private var batching = false
    /// Rows and counters as one change. Each published property set on its own made the list render again,
    /// three times per batch of a read.
    func take(_ items: [ReviewItem]?, done: Int, total: Int) {
        batching = true; defer { batching = false }
        if let items { self.items = items } else { objectWillChange.send() }
        self.done = done; self.total = total
    }
    @Published var result: SortResult?
    @Published var filter: String?
    @Published var fileCount: Int?
    @Published var access: Access = .ok
    @Published var landed: [String: Int] = [:]
    @Published var showLeftAlone = false
    var generation = 0
    var task: Task<Void, Never>?
    /// Rows as they were when Sort was pressed, so Undo can bring them straight back.
    var snapshot: [ReviewItem] = []
    /// Files flying back from their folders (undo, or a move that failed).
    @Published var returning: [URL] = []
    @Published var returnToken = 0

    nonisolated var id: URL { folder }
    init(folder: URL) { self.folder = folder }

    var name: String { folder.lastPathComponent }
    var actionable: [ReviewItem] { items.filter(\.isActionable) }
    var checked: [ReviewItem] { items.filter { $0.isActionable && $0.checked } }
    var leftAlone: [ReviewItem] { items.filter { $0.leftAloneReason != nil } }
    var toCheck: Int { items.filter { $0.isActionable && $0.band == .check }.count }

    /// Category names in shelf order with the number of files headed there.
    var shelf: [(name: String, count: Int)] {
        var order: [String] = [], counts: [String: Int] = [:]
        for i in actionable {
            guard let c = i.proposal?.folderLabel, !c.isEmpty else { continue }
            if counts[c] == nil { order.append(c) }
            counts[c, default: 0] += 1
        }
        let rank = ["Finance", "Travel", "Work", "Personal", "Screenshots", "Photos", "Audio", "Video", "Books", "Installers"]
        return order.sorted { (rank.firstIndex(of: $0) ?? 99, $0) < (rank.firstIndex(of: $1) ?? 99, $1) }.map { ($0, counts[$0] ?? 0) }
    }

    private var countTask: Task<Void, Never>?

    /// Looks at the folder off the main thread (listing a big Downloads folder takes tens of milliseconds).
    func refreshCount(settings: Settings) {
        let folder = folder
        countTask?.cancel()
        countTask = Task { [weak self] in
            let r = await Task.detached(priority: .userInitiated) { FolderScan.probe(folder, settings: settings) }.value
            guard let self, !Task.isCancelled else { return }
            self.access = r.access
            if r.access == .ok { self.fileCount = r.files.count }
        }
    }

    /// Whether the folder can be read, and the files Sift would read in it.
    nonisolated static func probe(_ folder: URL, settings: Settings) -> (access: Access, files: [URL]) {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue else { return (.missing, []) }
        guard FileManager.default.isReadableFile(atPath: folder.path), (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) != nil else { return (.denied, []) }
        return (.ok, Scanner.candidates(in: folder, settings: settings))
    }
}

// MARK: - App preferences (things the engine's Settings does not hold)

struct Prefs: Codable {
    var onboarded = false
    var startAtLogin = false
    var keptBoth: [String] = []
    /// Global search shortcut: virtual key code, Carbon modifier mask, and how it is shown.
    var hotKeyCode: UInt32 = 1
    var hotKeyMods: UInt32 = 0x1000 | 0x0800
    var hotKeyLabel: [String] = ["⌃", "⌥", "S"]
    var askHistory: [AskAnswer] = []
    /// Files the user said "Not This" to in Cleanup.
    var cleanupHidden: [String] = []

    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? false
        startAtLogin = try c.decodeIfPresent(Bool.self, forKey: .startAtLogin) ?? false
        keptBoth = try c.decodeIfPresent([String].self, forKey: .keptBoth) ?? []
        hotKeyCode = try c.decodeIfPresent(UInt32.self, forKey: .hotKeyCode) ?? hotKeyCode
        hotKeyMods = try c.decodeIfPresent(UInt32.self, forKey: .hotKeyMods) ?? hotKeyMods
        hotKeyLabel = try c.decodeIfPresent([String].self, forKey: .hotKeyLabel) ?? hotKeyLabel
        askHistory = (try? c.decodeIfPresent([AskAnswer].self, forKey: .askHistory)) ?? []
        cleanupHidden = (try? c.decodeIfPresent([String].self, forKey: .cleanupHidden)) ?? []
    }

    static var file: URL { Settings.directory.appendingPathComponent("app.json") }
    static func load() -> Prefs { (try? JSONDecoder().decode(Prefs.self, from: Data(contentsOf: file))) ?? Prefs() }
    func save() { try? JSONEncoder().encode(self).write(to: Prefs.file, options: .atomic) }
}

enum Pane: Hashable {
    case inbox, folder(URL), allFiles, category(String), duplicates, history, rules, ask, cleanup, tidy
}

// MARK: - The model

@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var settings: Settings { didSet { if settings != oldValue { settings.save(); settingsChanged(oldValue) } } }
    @Published var prefs: Prefs { didSet { prefs.save() } }
    @Published var pane: Pane = .inbox
    @Published var scans: [FolderScan] = []
    @Published var selection: URL?
    @Published var inspectorOpen = false
    @Published var hoverField: Field?
    @Published var zoomField: Field?
    @Published var query = ""
    @Published var searchFocus = 0
    @Published var hits: [SearchHit] = []
    @Published var history: [Batch] = []
    @Published var library: [IndexedFile] = [] { didSet { libraryDerived = nil } }
    @Published var duplicates: [DuplicateSet] = []
    @Published var duplicatesScanned = false
    @Published var working: String?
    @Published var workingProgress: Double = 0
    @Published var inbox: [Proposal] = []
    @Published var suggestions: [Learning.Suggestion] = []
    @Published var lastTrash: UUID?
    @Published var editing: URL?
    @Published var libraryRule: Rule?
    @Published var pageZoom: CGFloat = 1
    @Published var searchIndex = 0
    @Published var transient: FolderScan?
    @Published var searchActive = false
    /// The passage an Ask answer cites; the inspector opens on its page and box.
    @Published var citation: AskCitation?
    /// Files picked for a bulk action in search results and All Files.
    @Published var picked: Set<URL> = []
    @Published var bulk: BulkRequest?
    @Published var bundling = false

    private var watcher: FolderWatcher?
    private var bag = Set<AnyCancellable>()
    private var searchTask: Task<Void, Never>?
    private var dataSource: DispatchSourceFileSystemObject?
    private var dataRefresh: Task<Void, Never>?
    private var recentAuto: (date: Date, batches: [UUID], counts: [String: Int])?

    var folders: [URL] { settings.watchedFolders.map { URL(fileURLWithPath: $0) } }

    private init() {
        settings = Settings.load()
        prefs = Prefs.load()
        // 0.1's sound switch is now W3's, which also honours Focus.
        if settings.playSound { settings.system.sounds = true; settings.playSound = false }
        scans = folders.map { FolderScan(folder: $0) }
        TextSize.shared.scale = settings.appearance.textSize
        if let first = folders.first { pane = .folder(first) }
        $query.removeDuplicates().debounce(for: .milliseconds(30), scheduler: RunLoop.main).sink { [weak self] q in self?.runSearch(q) }.store(in: &bag)
        LocalEngine.shared.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }.store(in: &bag)
        Task { await refreshHistory(); await refreshLibrary(); await refreshInbox(); await refreshSuggestions() }
        restartWatcher()
        watchSharedData()
        if settings.engine == "local" { Task { await LocalEngine.shared.start() } }
    }

    // MARK: Engine

    func refiner() async -> NameRefiner? { await Engines.refiner(settings: settings) }

    func chooseEngine(_ id: String) {
        settings.engine = id
        settings.useLocalModel = id == "local"
        if id == "local" { Task { await LocalEngine.shared.start() } } else { LocalEngine.shared.stop() }
    }

    // MARK: Folders

    func scan(for folder: URL) -> FolderScan? { scans.first { $0.folder.standardizedFileURL == folder.standardizedFileURL } }

    func addFolder(_ url: URL, select: Bool = true) {
        let u = url.standardizedFileURL
        if scan(for: u) == nil {
            settings.watchedFolders.append(u.path)
            let s = FolderScan(folder: u)
            scans.append(s)
            s.refreshCount(settings: settings)
        }
        if select { pane = .folder(u) }
    }

    func chooseFolder() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = false; p.allowsMultipleSelection = false
        p.prompt = "Add Folder"
        if p.runModal() == .OK, let u = p.url { addFolder(u) }
    }

    func removeFolder(_ url: URL) {
        settings.watchedFolders.removeAll { URL(fileURLWithPath: $0).standardizedFileURL == url.standardizedFileURL }
        scans.removeAll { $0.folder.standardizedFileURL == url.standardizedFileURL }
        if case .folder(let f) = pane, f == url { pane = folders.first.map { .folder($0) } ?? .inbox }
    }

    private func settingsChanged(_ old: Settings) {
        if old.autoSort != settings.autoSort || old.watchedFolders != settings.watchedFolders { restartWatcher() }
        if old.watchedFolders != settings.watchedFolders { libraryDerived = nil }
        if old.appearance.textSize != settings.appearance.textSize { TextSize.shared.scale = settings.appearance.textSize }
        if old.watchedFolders != settings.watchedFolders, settings.intelligence.crawlFolders { EngineHub.start(model: self) }
    }

    var autoSortSubtitle: String {
        guard settings.autoSort else { return "Off" }
        let n = folders.filter { settings.autoSortFolders[$0.path] != false }.count
        return n == 0 ? "No folders yet" : n == 1 ? "Watching 1 folder" : "Watching \(n) folders"
    }

    /// The watched folders by name, for tooltips and the menu bar popover where there is room.
    var autoSortDetail: String {
        let names = folders.filter { settings.autoSortFolders[$0.path] != false }.map(\.lastPathComponent)
        guard settings.autoSort, !names.isEmpty else { return "New files stay where they land." }
        return "Watching " + ListFormatter.localizedString(byJoining: names)
    }

    /// The folder a filed file is actually in, relative to the folder Sift sorts ("Work/QA").
    /// The place on disk is the truth; the stored category is only a fallback.
    func folderName(of f: IndexedFile) -> String { folderName(of: f, roots: folders.map(\.standardizedFileURL.path)) }

    private func folderName(of f: IndexedFile, roots: [String]) -> String {
        let parent = (f.path as NSString).deletingLastPathComponent
        for root in roots {
            if parent == root { return "" }
            if parent.hasPrefix(root + "/") { return String(parent.dropFirst(root.count + 1)) }
        }
        return f.analysis.category
    }

    var libraryFolders: [(String, Int)] { derivedFromLibrary.folders }
    /// Senders Sift has read, for search chips.
    var librarySenders: Set<String> { derivedFromLibrary.senders }

    /// Folder counts and senders over the whole library (thousands of files). Views ask for them on every render
    /// (the ⌘K bar on every keystroke, where this was 20% of the main thread), so they are kept until the
    /// library or the added folders change.
    private var libraryDerived: (folders: [(String, Int)], senders: Set<String>)?
    private var derivedFromLibrary: (folders: [(String, Int)], senders: Set<String>) {
        if let d = libraryDerived { return d }
        let roots = folders.map(\.standardizedFileURL.path)
        var counts: [String: Int] = [:]
        for f in library { let n = folderName(of: f, roots: roots); if !n.isEmpty { counts[n, default: 0] += 1 } }
        let rank = ["Finance", "Travel", "Work", "Personal", "Screenshots", "Photos", "Audio", "Video", "Books", "Installers"]
        let d = (counts.sorted { (rank.firstIndex(of: $0.key) ?? 99, $0.key) < (rank.firstIndex(of: $1.key) ?? 99, $1.key) }.map { ($0.key, $0.value) },
                 Set(library.compactMap(\.analysis.who)))
        libraryDerived = d
        return d
    }

    // MARK: Reading

    func read(_ scan: FolderScan) {
        editing = nil
        scan.generation += 1
        let gen = scan.generation
        let settings = settings
        let folder = scan.folder
        scan.task?.cancel()
        scan.task = Task {
            // Listing the folder happens off the main thread.
            let probe = await Task.detached(priority: .userInitiated) { FolderScan.probe(folder, settings: settings) }.value
            guard scan.generation == gen else { return }
            scan.access = probe.access
            guard probe.access == .ok else { return }
            let urls = probe.files
            scan.fileCount = urls.count
            scan.result = nil
            scan.filter = nil
            scan.landed = [:]
            scan.items = urls.map { ReviewItem(url: $0) }
            scan.done = 0; scan.total = urls.count
            guard !urls.isEmpty else { scan.phase = .ready; return }
            scan.phase = .scanning
            self.working = "Reading \(scan.name)"
            let refiner = await self.refiner()
            // Proposals arrive from many files at once; the list takes them in batches (at most every 50 ms),
            // and the scan never waits for the main thread.
            let arrivals = ProposalBuffer()
            let flush: @MainActor () -> Void = { [weak self, weak scan] in
                let (ps, done, total) = arrivals.drain()
                guard let self, let scan, scan.generation == gen, !ps.isEmpty else { return }
                // One transaction per batch: rows, counts together (each separate change re-rendered the list).
                let items = self.resolved(ps, in: scan)
                withAnimation(Theme.Motion.glide) { scan.take(items, done: done, total: total) }
                // The app-wide progress bar redraws every view watching the model: move it in 2% steps,
                // and in a turn of its own, so a batch of rows and the bar are never one long turn.
                let progress = Double(done) / Double(max(total, 1))
                if abs(progress - self.workingProgress) >= 0.02 || done == total {
                    DispatchQueue.main.async { if scan.generation == gen { self.workingProgress = progress } }
                }
            }
            _ = await Scanner.scan(files: urls, settings: settings, refiner: refiner) { p, done, total in
                guard arrivals.add(p, done: done, total: total) else { return }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(50))
                    flush()
                }
            }
            flush()
            guard scan.generation == gen else { return }
            scan.phase = .ready
            self.working = nil
            let check = scan.toCheck
            NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                 userInfo: [.announcement: "\(scan.items.count) files read, \(check) need a look", .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        }
    }

    func stop(_ scan: FolderScan) {
        scan.generation += 1
        scan.task?.cancel(); scan.task = nil
        scan.items.removeAll { $0.proposal == nil }
        scan.phase = .ready
        working = nil
    }

    /// Fill in rows as their proposals arrive: one list change per batch.
    /// The scan's rows with these proposals filled in, or nil when none of them belongs to a pending row.
    private func resolved(_ ps: [Proposal], in scan: FolderScan) -> [ReviewItem]? {
        var items = scan.items
        var row: [URL: Int] = [:]
        for (i, item) in items.enumerated() where item.proposal == nil { row[item.url] = i }
        let now = Date()
        var changed = false
        for p in ps {
            guard let i = row[p.source] else { continue }
            items[i].proposal = p
            items[i].resolvedAt = now
            items[i].checked = items[i].defaultChecked
            changed = true
        }
        return changed ? items : nil
    }

    // MARK: Editing items (review rows and the Inbox share this)

    func item(_ url: URL) -> ReviewItem? {
        for s in scans + [transient].compactMap({ $0 }) { if let i = s.items.first(where: { $0.url == url }) { return i } }
        if let p = inbox.first(where: { $0.source == url }) { return ReviewItem(url: url, proposal: p, checked: true) }
        return nil
    }

    func update(_ url: URL, _ change: (inout ReviewItem) -> Void) {
        for s in scans + [transient].compactMap({ $0 }) {
            if let i = s.items.firstIndex(where: { $0.url == url }) {
                var item = s.items[i]
                change(&item)
                s.items[i] = item
                return
            }
        }
        if let i = inbox.firstIndex(where: { $0.source == url }) {
            var item = ReviewItem(url: url, proposal: inbox[i])
            change(&item)
            if let p = item.proposal { inbox[i] = p; Task { await Inbox.shared.update(p) } }
        }
    }

    func setField(_ field: Field, to value: String?, for url: URL) {
        let v = value?.trimmingCharacters(in: .whitespaces)
        let clean = (v?.isEmpty ?? true) ? nil : v
        var correction: (String, String)?
        update(url) { item in
            guard var p = item.proposal else { return }
            switch field {
            case .who:
                if let old = p.analysis.who, let new = clean, old != new { correction = (old, new) }
                p.analysis.who = clean
            case .what, .kind: p.analysis.what = clean
            case .amount: p.analysis.amount = clean
            case .place: p.analysis.place = clean
            case .date:
                if let clean { p.analysis.date = Parse.dates(in: clean).first?.0 ?? p.analysis.date } else { p.analysis.date = nil }
            }
            p.newName = Namer.name(for: p.analysis, original: p.source, settings: settings)
            item.proposal = p
            item.edited = true; item.checked = true; item.dismissed = false
        }
        if let (old, new) = correction { Task { await Learning.shared.corrected(.who, from: old, to: new); await refreshSuggestions() } }
    }

    func setName(_ name: String, for url: URL) {
        let ext = url.pathExtension
        var stem = Format.sanitize(name)
        if !ext.isEmpty, stem.lowercased().hasSuffix("." + ext.lowercased()) { stem = String(stem.dropLast(ext.count + 1)) }
        guard !stem.isEmpty else { return }
        update(url) { item in
            item.proposal?.newName = ext.isEmpty ? stem : "\(stem).\(ext)"
            item.edited = true; item.checked = true; item.dismissed = false
        }
    }

    func setCategory(_ category: String, for url: URL) {
        var correction: (String, String)?
        update(url) { item in
            if let p = item.proposal, !category.isEmpty, p.category != category { correction = (p.analysis.kind.label, category) }
            item.proposal?.category = category
            item.edited = true; item.checked = true; item.dismissed = false
        }
        if let (kind, folder) = correction { Task { await Learning.shared.corrected(.kind, from: kind, to: folder); await refreshSuggestions() } }
    }

    func toggleChecked(_ url: URL) { update(url) { $0.checked.toggle() } }
    func leaveAlone(_ url: URL) { withAnimation(Theme.Motion.glide) { update(url) { $0.dismissed = true; $0.checked = false } } }
    func renameAnyway(_ url: URL) {
        withAnimation(Theme.Motion.glide) {
            update(url) { item in
                item.dismissed = false; item.forced = true; item.checked = true
            }
        }
        if let i = item(url), let p = i.proposal, !p.renames { editing = url }
    }

    nonisolated(unsafe) static var itemsVersion = 0
    private var knownFoldersCache: (key: [AnyHashable], value: [String])?

    /// Folders offered in each row's menu: built from every row, so remembered until rows or settings change.
    var knownFolders: [String] {
        let key: [AnyHashable] = [Self.itemsVersion, scans.count, settings.folderNames, settings.rules.map(\.folder)]
        if let c = knownFoldersCache, c.key == key { return c.value }
        let value = computeKnownFolders()
        knownFoldersCache = (key, value)
        return value
    }

    private func computeKnownFolders() -> [String] {
        var out = ["Finance", "Travel", "Work", "Personal", "Screenshots", "Photos", "Audio", "Video", "Books", "Installers"].map { settings.folderNames[$0] ?? $0 }
        for r in settings.rules where !r.folder.isEmpty && !out.contains(r.folder) { out.append(r.folder) }
        for s in scans { for i in s.items { if let p = i.proposal, !p.category.isEmpty, !p.goesToTrash, !out.contains(p.category) { out.append(p.category) } } }
        return out
    }

    // MARK: Sorting

    func sort(_ scan: FolderScan) {
        let chosen = scan.checked
        guard !chosen.isEmpty, scan.phase != .sorting else { return }
        let proposals = chosen.compactMap(\.proposal).map { p -> Proposal in var p = p; p.included = true; return p }
        let leftAlone = scan.leftAlone.count
        scan.done = 0; scan.total = proposals.count
        scan.snapshot = chosen
        withAnimation(Theme.Motion.glide) { scan.phase = .sorting }
        let settings = settings
        let flight = Theme.Motion.reduced ? 0.3 : min(2.2, 0.75 + Double(min(proposals.count, 24)) * 0.04)
        Task {
            async let applied = Library.shared.apply(proposals, settings: settings, origin: .manual)
            let ticks = 12
            for t in 1...ticks {
                try? await Task.sleep(for: .milliseconds(Int(flight * 1000) / ticks))
                scan.done = proposals.count * t / ticks
            }
            let (batch, failures) = await applied
            var r = SortResult(batchID: batch?.id, count: batch?.moves.count ?? 0, leftAlone: leftAlone, inbox: inbox.count)
            for m in batch?.moves ?? [] {
                let c = m.toTrash ? "Trash" : m.category
                if r.counts[c] == nil { r.byCategory.append(c) }
                r.counts[c, default: 0] += 1
            }
            let rank = ["Finance", "Travel", "Work", "Personal", "Screenshots", "Photos", "Audio", "Video", "Books", "Installers"]
            r.byCategory.sort { (rank.firstIndex(of: $0) ?? 99, $0) < (rank.firstIndex(of: $1) ?? 99, $1) }
            r.waiting = scan.actionable.count - proposals.count
            r.failures = failures.map { "\($0.0.originalName): \(Self.friendly($0.1))" }
            r.revealURL = batch?.moves.first?.to.deletingLastPathComponent()
            let failed = Set(failures.map { $0.0.source })
            let moved = Set(proposals.map(\.source)).subtracting(failed)
            if !failed.isEmpty {
                // A move that failed sends its thumbnail back to its row before the result shows.
                scan.returning = Array(failed); scan.returnToken += 1
                try? await Task.sleep(for: .milliseconds(Theme.Motion.reduced ? 250 : 900))
            }
            scan.snapshot.removeAll { failed.contains($0.url) }
            if Theme.Motion.reduced == false { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default) }
            SystemHooks.play(.filed)
            withAnimation(Theme.Motion.glide) {
                scan.items.removeAll { moved.contains($0.url) }
                for i in scan.items.indices where failed.contains(scan.items[i].url) { scan.items[i].failure = "Could not be moved" }
                scan.result = r
                scan.phase = .done
            }
            scan.refreshCount(settings: settings)
            await refreshHistory()
            // Indexing for search happens after the result is on screen; it must never hold the card back.
            await self.index(batch)
            NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                 userInfo: [.announcement: "\(r.count) files named and sorted", .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        }
    }

    static func friendly(_ reason: String) -> String {
        let l = reason.lowercased()
        if l.contains("permission") { return "No permission" }
        if l.contains("space") { return "Disk is full" }
        if l.contains("gone") || l.contains("no such") { return "File is gone" }
        return reason
    }

    private func index(_ batch: Batch?) async {
        guard let batch else { return }
        await SearchIndex.shared.record(moves: batch.moves)
        await SearchIndex.shared.flush()
        await refreshLibrary()
    }

    func dismissResult(_ scan: FolderScan) {
        withAnimation(Theme.Motion.glide) {
            scan.result = nil
            scan.phase = scan.items.isEmpty ? .idle : .ready
        }
        scan.refreshCount(settings: settings)
    }

    // MARK: History and undo

    func refreshHistory() async { history = await Library.shared.history() }
    func refreshLibrary() async { library = await SearchIndex.shared.recent(limit: 5000) }
    func refreshInbox() async { let all = await Inbox.shared.all(); withAnimation(Theme.Motion.glide) { inbox = all } }
    func refreshSuggestions() async { suggestions = await Learning.shared.suggestions() }

    private func refreshAll() async {
        await refreshHistory(); await refreshLibrary()
        for s in scans { s.refreshCount(settings: settings) }
    }

    func undo(batch id: UUID, announce: Bool = false) {
        Task {
            guard let b = history.first(where: { $0.id == id }) else { return }
            _ = await Library.shared.undo(batch: id)
            // What came back is found where it is again (a Tidy undo brings whole folders back).
            for m in b.moves where !m.undone && !m.toTrash && m.effectiveKind == .move && FileManager.default.fileExists(atPath: m.from.path) {
                var dir: ObjCBool = false
                await SearchIndex.shared.moved(from: m.to, to: m.from)
                if FileManager.default.fileExists(atPath: m.from.path, isDirectory: &dir), dir.boolValue { await SearchIndex.shared.moved(folder: m.to, to: m.from) }
            }
            await refreshAll()
            for s in scans where s.result?.batchID == id {
                // Bring the rows back as they were and fly their thumbnails home; no need to read again.
                let back = s.snapshot.filter { item in !s.items.contains { $0.url == item.url } && FileManager.default.fileExists(atPath: item.url.path) }
                withAnimation(Theme.Motion.glide) {
                    s.items += back
                    s.result = nil
                    s.phase = .ready
                }
                s.snapshot = []
                s.returning = back.map(\.url); s.returnToken += 1
                s.refreshCount(settings: settings)
            }
            if lastTrash == id { lastTrash = nil; findDuplicates() }
            // Cleanup and Tidy show what is on disk: look again once their files are back.
            if b.origin == .cleanup, CleanupState.shared.phase == .ready { CleanupState.shared.look() }
            if b.origin == .tidy, TidyState.shared.phase == .ready || TidyState.shared.phase == .done { TidyState.shared.result = nil; TidyState.shared.phase = .idle; TidyState.shared.look() }
            if announce {
                SystemHooks.notify(.init(url: b.moves.first?.from, line1: "Put back", line2: b.moves.count == 1 ? b.moves[0].from.lastPathComponent : countText(b.moves.count, "file"), duration: 2), sound: .undo)
            }
            NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                 userInfo: [.announcement: "\(countText(b.moves.count, "file")) put back", .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        }
    }

    func undoLast() { if let b = history.first(where: { !$0.isUndone }) { undo(batch: b.id) } }

    func redo(batch id: UUID) {
        Task {
            _ = await Library.shared.redo(batch: id)
            if let b = await Library.shared.history().first(where: { $0.id == id }) { await index(b) }
            await refreshAll()
        }
    }

    func redoLast() { if let b = history.first(where: { $0.isUndone }) { redo(batch: b.id) } }

    func putBack(_ move: Move) {
        Task {
            _ = await Library.shared.undo(move: move.id)
            await refreshAll()
        }
    }

    func clearHistory() { Task { await Library.shared.clear(); await refreshHistory() } }

    // MARK: Changes made elsewhere (the sift CLI, MCP agents)

    /// History, the Inbox and the index live in files the CLI and MCP server also write.
    /// When any of them changes on disk, pick the change up so the app always shows the truth.
    private func watchSharedData() {
        let fd = Darwin.open(Settings.directory.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename, .delete, .extend], queue: .main)
        source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.sharedDataChanged() } }
        source.setCancelHandler { close(fd) }
        source.resume()
        dataSource = source
    }

    private func sharedDataChanged() {
        dataRefresh?.cancel()
        dataRefresh = Task {
            try? await Task.sleep(for: .milliseconds(350))
            if Task.isCancelled { return }
            let before = history.first?.id
            await refreshHistory(); await refreshInbox(); await refreshLibrary(); await refreshSuggestions()
            let fresh = Settings.load()
            if fresh.rules != settings.rules { settings.rules = fresh.rules }
            // Review rows whose files were moved by someone else no longer apply.
            for s in scans where s.phase == .ready || s.phase == .scanning {
                let gone = s.items.filter { !FileManager.default.fileExists(atPath: $0.url.path) }.map(\.url)
                if !gone.isEmpty { withAnimation(Theme.Motion.glide) { s.items.removeAll { gone.contains($0.url) } } }
                s.refreshCount(settings: settings)
            }
            if !query.isEmpty { runSearch(query) }
            if let newest = history.first, newest.id != before, [.cli, .agent, .shortcut].contains(newest.origin), !newest.isUndone {
                let id = newest.id
                SystemHooks.notify(.init(url: newest.moves.first?.to, line1: "An agent sorted \(countText(newest.moves.count, "file"))",
                                         line2: newest.categoryCounts.map { "\($0.0) \($0.1)" }.joined(separator: " · "), button: "Undo") { AppModel.shared.undo(batch: id, announce: true) }, sound: .filed)
            }
        }
    }

    // MARK: sift:// links

    /// sift://scan?path=… opens review for a folder, sift://why?path=… the Why view, sift://search?q=… search.
    func handle(link: URL) {
        let items = URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let path = items.first { $0.name == "path" }?.value.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath).standardizedFileURL }
        AppDelegate.shared.showMain()
        query = ""; searchActive = false
        switch link.host {
        case "scan":
            guard let path else { return }
            var dir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: path.path, isDirectory: &dir) else { return }
            let folder = dir.boolValue ? path : path.deletingLastPathComponent()
            addFolder(folder)
            if let s = scan(for: folder), s.phase == .idle || s.phase == .done { read(s) }
        case "why":
            guard let path else { return }
            if analysis(for: path) == nil {
                // Not something Sift has handled yet: read it in its folder's review.
                let folder = path.deletingLastPathComponent()
                addFolder(folder)
                if let s = scan(for: folder), s.phase == .idle { read(s) }
            }
            selection = path
            withAnimation(Theme.Motion.glide) { inspectorOpen = true }
        case "search":
            query = items.first { $0.name == "q" }?.value ?? ""
            searchActive = true
            searchFocus += 1
        default: break
        }
    }

    // MARK: Search

    private func runSearch(_ q: String) {
        searchTask?.cancel()
        guard !q.trimmingCharacters(in: .whitespaces).isEmpty else { hits = []; return }
        searchTask = Task {
            let found = await SearchIndex.shared.search(q)
            if !Task.isCancelled { hits = found }
        }
    }

    func analysis(for url: URL) -> (analysis: Analysis, original: String)? {
        if let p = item(url)?.proposal { return (p.analysis, p.originalName) }
        if let f = library.first(where: { $0.url.standardizedFileURL == url.standardizedFileURL }) { return (f.analysis, f.originalName) }
        for b in history { if let m = b.moves.first(where: { $0.to == url }) { return (m.analysis, m.from.lastPathComponent) } }
        return nil
    }

    // MARK: Inbox

    func fileInbox(_ urls: [URL]) {
        let chosen = inbox.filter { urls.contains($0.source) }.map { p -> Proposal in var p = p; p.included = true; return p }
        guard !chosen.isEmpty else { return }
        Task {
            let (batch, _) = await Library.shared.apply(chosen, settings: settings, origin: .auto)
            await Inbox.shared.remove(urls)
            if selection.map(urls.contains) == true { selection = nil }
            await index(batch)
            await refreshInbox()
            await refreshAll()
        }
    }

    func dropFromInbox(_ urls: [URL]) {
        Task { await Inbox.shared.remove(urls); await refreshInbox() }
        if selection.map(urls.contains) == true { selection = nil }
    }

    // MARK: Auto-sort

    func restartWatcher() {
        watcher?.stop()
        watcher = nil
        guard settings.autoSort, !folders.isEmpty else { return }
        let w = FolderWatcher { urls in Task { @MainActor in await AppModel.shared.arrived(urls) } }
        w.settle = 2
        w.watch(folders)
        watcher = w
    }

    func arrived(_ urls: [URL]) async {
        let watched = urls.filter { settings.autoSortFolders[$0.deletingLastPathComponent().path] != false }
        guard !watched.isEmpty else { return }
        working = "Reading \(countText(watched.count, "new file"))"
        let result = await AutoSorter.handle(watched, settings: settings, refiner: await refiner(), origin: .auto)
        working = nil
        await refreshInbox()
        await refreshAll()
        if result.batch == nil, let p = result.held.first {
            SystemHooks.notify(.init(url: p.source, line1: p.originalName, line2: "Sift is not sure about this one", button: "Review") {
                AppDelegate.shared.showMain(); AppModel.shared.pane = .inbox; AppModel.shared.selection = p.source; AppModel.shared.inspectorOpen = true
            }, sound: .held)
        }
        guard let batch = result.batch else { return }
        for m in batch.moves { watcher?.ignore(m.to) }
        // Bursts within 3 seconds share one toast.
        var ids = [batch.id], counts: [String: Int] = [:]
        if let r = recentAuto, Date().timeIntervalSince(r.date) < 3 { ids += r.batches; counts = r.counts }
        for m in batch.moves { counts[m.category, default: 0] += 1 }
        recentAuto = (Date(), ids, counts)
        let total = counts.values.reduce(0, +)
        let undoAll: () -> Void = { for id in ids { AppModel.shared.undo(batch: id, announce: id == ids.first) } }
        if total == 1, let m = batch.moves.first {
            SystemHooks.notify(.init(url: m.to, line1: (m.to.lastPathComponent as NSString).deletingPathExtension, line2: "Filed in \(m.category)", button: "Undo", action: undoAll), sound: .filed)
        } else {
            let line = counts.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: " · ")
            SystemHooks.notify(.init(url: batch.moves.first?.to, line1: "\(total) new files sorted", line2: line, button: "Undo", action: undoAll), sound: .filed)
        }
    }

    // MARK: Finder services and drops

    func handleIncoming(_ urls: [URL], sort: Bool) {
        Task {
            var files: [URL] = [], hadFolder = false
            for u in urls {
                var dir: ObjCBool = false
                guard FileManager.default.fileExists(atPath: u.path, isDirectory: &dir) else { continue }
                if dir.boolValue, (try? u.resourceValues(forKeys: [.isPackageKey]))?.isPackage != true {
                    hadFolder = true; files += Scanner.candidates(in: u, settings: settings)
                } else { files.append(u) }
            }
            guard !files.isEmpty else { return }
            working = "Reading \(countText(files.count, "file"))"
            let raw = await Scanner.scan(files: files, settings: settings, refiner: await refiner())
            working = nil
            let items: [ReviewItem] = raw.map { r in
                var i = ReviewItem(url: r.source, proposal: r)
                if !sort { i.proposal?.category = "" }
                i.checked = i.defaultChecked
                return i
            }
            let actionable = items.filter(\.isActionable)
            guard !actionable.isEmpty else {
                SystemHooks.notify(.init(url: files.first, line1: "Sift left these alone", line2: "They already have clear names."))
                return
            }
            if !hadFolder, actionable.count <= 5, actionable.allSatisfy({ $0.band == .sure }) {
                await applyIncoming(actionable.compactMap(\.proposal).map { p in var p = p; p.included = true; return p }, sort: sort)
            } else {
                CompactPanel.shared.show(items: items, sort: sort)
            }
        }
    }

    func applyIncoming(_ proposals: [Proposal], sort: Bool) async {
        var s = settings
        if !sort { s.sortEnabled = false }
        let (batch, failures) = await Library.shared.apply(proposals, settings: s, origin: .finder)
        await index(batch)
        await refreshHistory()
        for sc in scans { sc.refreshCount(settings: settings) }
        guard let batch, let first = batch.moves.first else {
            if let f = failures.first { SystemHooks.notify(.init(url: f.0.source, line1: f.0.originalName, line2: "Could not be moved. \(Self.friendly(f.1)).")) }
            return
        }
        let id = batch.id
        let n = batch.moves.count
        SystemHooks.notify(.init(url: first.to,
                                 line1: n == 1 ? (first.to.lastPathComponent as NSString).deletingPathExtension : "\(n) files \(sort ? "sorted" : "renamed")",
                                 line2: n == 1 ? (sort ? "Filed in \(first.category)" : "Renamed") : first.to.lastPathComponent,
                                 button: "Undo") { AppModel.shared.undo(batch: id, announce: true) }, sound: .filed)
    }

    // MARK: Duplicates

    func findDuplicates() {
        let folders = folders, settings = settings, kept = Set(prefs.keptBoth)
        let sorted = Set(library.map(\.path))
        Task.detached(priority: .userInitiated) {
            var urls: [URL] = []
            for f in folders {
                urls += Scanner.candidates(in: f, settings: settings)
                let subs = (try? FileManager.default.contentsOfDirectory(at: f, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
                for s in subs where (try? s.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true && s.pathExtension.isEmpty && !["Duplicates", "Cleanup"].contains(s.lastPathComponent) {
                    urls += Scanner.candidates(in: s, settings: settings)
                }
            }
            let groups = Duplicates.sets(urls, sortedPaths: sorted).filter { !kept.contains($0.id) }
                .sorted { ($0.kind == .identical ? 0 : 1, $0.members[0].url.lastPathComponent) < ($1.kind == .identical ? 0 : 1, $1.members[0].url.lastPathComponent) }
            await MainActor.run {
                withAnimation(Theme.Motion.glide) { self.duplicates = groups; self.duplicatesScanned = true }
            }
        }
    }

    /// Extra copies go to a Duplicates folder beside them, or to the Trash. One undoable batch either way.
    func moveDuplicates(toTrash: Bool) {
        let extras = duplicates.flatMap { set in set.members.enumerated().filter { $0.offset != set.keep }.map(\.element.url) }
        var s = settings
        s.sortEnabled = true; s.addFinderTags = false; s.disabledCategories = []
        Task {
            let batch: Batch?
            if toTrash { batch = await Library.shared.trash(extras) } else {
                let proposals = extras.map { Proposal(source: $0, newName: $0.lastPathComponent, category: "Duplicates", analysis: Analysis(category: "Duplicates")) }
                batch = await Library.shared.apply(proposals, settings: s, origin: .duplicates).batch
            }
            lastTrash = batch?.id
            withAnimation(Theme.Motion.glide) { duplicates = [] }
            await refreshAll()
        }
    }

    // MARK: Getting around

    func go(_ p: Pane) {
        AppDelegate.shared.showMain()
        query = ""; searchActive = false; libraryRule = nil; picked = []
        pane = p
    }

    /// Opens Ask with the question already asked.
    func ask(_ question: String) {
        go(.ask)
        AskState.shared.ask(question)
    }

    /// Opens the inspector on the page and box an answer cites.
    func show(_ c: AskCitation) {
        selection = c.url
        citation = c
        zoomField = nil; pageZoom = 1
        withAnimation(Theme.Motion.glide) { inspectorOpen = true }
    }

    // MARK: Samples

    static var samplesFolder: URL {
        if let custom = ProcessInfo.processInfo.environment["SIFT_SAMPLES_DIR"] { return URL(fileURLWithPath: custom) }
        // An isolated run keeps its sample files inside its own data folder.
        if ProcessInfo.processInfo.environment["SIFT_DATA_DIR"] != nil { return Settings.directory.appendingPathComponent("Sample Files", isDirectory: true) }
        return FileManager.default.temporaryDirectory.appendingPathComponent("Sift Samples", isDirectory: true)
    }

    @discardableResult
    func makeSamples() -> URL? {
        let dir = Self.samplesFolder
        try? FileManager.default.removeItem(at: dir)
        guard (try? Samples.make(in: dir)) != nil else { return nil }
        addFolder(dir, select: true)
        return dir
    }

    // MARK: File actions

    func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }
    func open(_ url: URL) { NSWorkspace.shared.open(url) }
    func openPrivacySettings() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders")!) }
    func openKeyboardSettings() { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension")!) }
}

/// Proposals finished by the scanner and not yet shown. `add` returns true when a flush should be scheduled.
final class ProposalBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var pending: [Proposal] = []
    private var done = 0, total = 0

    func add(_ p: Proposal, done: Int, total: Int) -> Bool {
        lock.lock(); defer { lock.unlock() }
        pending.append(p); self.done = done; self.total = total
        return pending.count == 1
    }

    func drain() -> ([Proposal], Int, Int) {
        lock.lock(); defer { lock.unlock() }
        let out = pending; pending = []
        return (out, done, total)
    }
}
