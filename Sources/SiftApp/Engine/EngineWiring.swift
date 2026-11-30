import Foundation
import SiftCore

/// The one place the app chooses its engines.
///
/// Wiring the real ones in, as each lands on `main`:
///   ask      → W1 `Ask.answer(_:)`                      (map `Ask.Answer` to `AskAnswer`; citations are `{path, page, quote, box}`)
///   index    → W1 index status / forget / erase / exclusions / crawl
///   cleanup  → W2 `Cleanup.find` + apply through `Library` with origin `.cleanup`
///   tidy     → W2 `FolderTidy.plan` / `.apply` with origin `.tidy`
///   rules    → W2 `RuleParser.parse`; `rule(from:)` then sets `Rule.also`
///   bundles  → W2 `Bundles.plan` / `.create` with origin `.bundle`
///   bulk     → `LiveBulk` below already uses `Library.apply`; moves between folders need W2's `Library.move`
///   system   → W3 `SystemHooks`
///   extras   → W2 iCloud preset and regional financial year
/// and `sync(_:into:)` hands `EngineSettings` to `Settings.intelligence / sorting / system`.
@MainActor
enum EngineHub {
    /// Isolated runs (SIFT_DATA_DIR, SIFT_DEBUG) use the fixture engines over their own synthetic files.
    static let fixtures = Debug.safe

    static let ask: AskEngine = fixtures ? FixtureAsk() : Unwired()
    static let index: IndexPrivacy = fixtures ? FixtureIndex() : Unwired()
    static let cleanup: CleanupEngine = fixtures ? FixtureCleanup() : Unwired()
    static let tidy: TidyEngine = fixtures ? FixtureTidy() : Unwired()
    static let rules: RuleParsing = fixtures ? FixtureRuleParser() : Unwired()
    static let bundles: BundleEngine = fixtures ? FixtureBundles() : Unwired()
    static let bulk: BulkEngine = LiveBulk()
    static let system: SystemHooksProtocol = fixtures ? FixtureSystem() : Unwired()
    static let extras: SortingExtras = fixtures ? FixtureSortingExtras() : Unwired()

    /// Called whenever the user changes one of the settings the engines own.
    static func sync(_ e: EngineSettings, into settings: inout Settings) {
        // settings.sorting.financialYearStart = e.financialYearStart … once W1, W2 and W3 add their fields.
        _ = (e, settings)
    }
}

/// Stands in for an engine that is not part of this build. The app hides what it cannot do.
struct Unwired: AskEngine, IndexPrivacy, CleanupEngine, TidyEngine, RuleParsing, BundleEngine, SystemHooksProtocol, SortingExtras {
    var isAvailable: Bool { false }
    func answer(_ question: String) async throws -> AskAnswer { throw EngineError.unavailable }
    func indexedCount() async -> Int { 0 }
    func status(folders: [URL]) async -> IndexStatus { IndexStatus(location: Settings.directory) }
    func setIndexed(_ on: Bool, folder: URL) async {}
    func forget(folder: URL) async {}
    func forget(file: URL) async {}
    func erase() async {}
    func setCrawl(_ on: Bool) async {}
    func setCrawlPaused(_ paused: Bool) async {}
    func find(in folders: [URL], unopenedMonths: Int) async throws -> [CleanupItem] { throw EngineError.unavailable }
    func apply(_ urls: [URL], action: CleanupAction) async throws -> (batch: Batch?, failures: [String]) { throw EngineError.unavailable }
    func plan(for folder: URL) async throws -> TidyPlan { throw EngineError.unavailable }
    func apply(_ groups: [TidyGroup], in root: URL) async throws -> (batch: Batch?, failures: [String]) { throw EngineError.unavailable }
    func parse(_ sentence: String, settings: Settings) async -> RuleParse { .failed }
    func rule(from parsed: ParsedRule) -> Rule { parsed.rule }
    func matchCount(_ parsed: ParsedRule, in files: [IndexedFile]) -> Int { 0 }
    func plan(_ period: BundlePeriod, in folder: URL) async throws -> BundlePlan { throw EngineError.unavailable }
    func create(_ plan: BundlePlan) async throws -> (zip: URL, batch: UUID?) { throw EngineError.unavailable }
    func backgroundStatus() async -> BackgroundStatus { .notInstalled }
    func setBackgroundSorting(_ on: Bool) async -> BackgroundStatus { .failed(L("This build of Sift does not include it yet.")) }
    func play(_ sound: SiftSound) {}
    var iCloudDownloads: URL? { nil }
    var regionalFinancialYearStart: Int { 1 }
}

/// Bulk rename and Trash on today's `Library.apply`: one batch, undoable.
struct LiveBulk: BulkEngine {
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
                if let root = roots.first(where: { dir.path == $0.path }) { c.newLocation = root.lastPathComponent + "/" + folder }
                else if here.hasSuffix("/" + folder) { c.skip = L("Already there") }
                else { c.skip = L("Sift cannot move a filed file yet") }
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
        var s = settings
        s.addFinderTags = false; s.sortEnabled = true; s.disabledCategories = []
        var proposals: [Proposal] = []
        for c in changes where c.skip == nil {
            let known = await SearchIndex.shared.entry(for: c.url)?.analysis ?? Analysis()
            var category = ""
            if case .trash = action { category = Proposal.trash }
            if case .move(let folder) = action { category = folder }
            proposals.append(Proposal(source: c.url, newName: c.newName, category: category, analysis: known))
        }
        let r = await Library.shared.apply(proposals, settings: s, origin: .manual)
        for m in r.batch?.moves ?? [] where !m.toTrash { await SearchIndex.shared.moved(from: m.from, to: m.to) }
        await SearchIndex.shared.flush()
        return (r.batch, r.failures.map { "\($0.0.originalName): \($0.1)" })
    }
}
