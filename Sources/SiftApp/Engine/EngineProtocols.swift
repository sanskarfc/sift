import Foundation
import CoreGraphics
import SiftCore

// The app talks to the 0.2.0 engines through these small protocols. The engines themselves are built by
// W1 (Ask, index), W2 (cleanup, tidy, bundles, rule parser, bulk moves) and W3 (background agent, Focus, sounds).
// `EngineWiring.swift` is the only file that knows which implementation is behind each one.

enum EngineError: LocalizedError {
    /// The engine is not part of this build.
    case unavailable
    case failed(String)
    var errorDescription: String? {
        switch self {
        case .unavailable: L("This build of Sift does not include it yet.")
        case .failed(let why): why
        }
    }
}

// MARK: - Ask (W1: `Ask.answer`)

struct AskCitation: Identifiable, Hashable, Sendable, Codable {
    /// 1-based mark shown beside the answer.
    var id: Int
    var url: URL
    var page: Int = 0
    var quote: String
    /// Normalised (0–1) rect, origin top-left, like `Evidence.box`. Nil when the source has no geometry.
    var box: CGRect?
}

struct AskRow: Identifiable, Hashable, Sendable, Codable {
    var id: Int
    var date: Date?
    var who: String
    var what: String
    /// As printed, with its currency ("₹1,284").
    var amount: String
    var value: Double
    /// Citation mark for this row.
    var citation: Int?
}

struct AskAnswer: Identifiable, Hashable, Sendable, Codable {
    enum Route: Hashable, Sendable, Codable {
        case computed, quoted
        /// "Apple Intelligence" or "the Sift Model".
        case generated(by: String)
        case notFound
    }
    var id = UUID()
    var question: String
    var route: Route
    /// A total, count or date worth showing large. Nil for prose answers.
    var headline: String?
    var text: String
    var rows: [AskRow] = []
    /// One line per currency ("₹3,812").
    var totals: [String] = []
    var citations: [AskCitation] = []
    /// Set when a written answer failed its check and Sift fell back to quoting.
    var fellBack = false
    var asked = Date()
}

protocol AskEngine: Sendable {
    var isAvailable: Bool { get }
    /// Never guesses: an unanswerable question returns route `.notFound` with no citations.
    func answer(_ question: String) async throws -> AskAnswer
    /// Files the index covers, for "Looking through 1,284 files".
    func indexedCount() async -> Int
}

// MARK: - Cleanup (W2: `Cleanup.find`, `Cleanup.apply`)

enum CleanupSection: String, CaseIterable, Sendable, Codable { case installers, screenshots, unopened, largest, similarPhotos }

struct CleanupItem: Identifiable, Hashable, Sendable {
    var id: String { section.rawValue + "|" + url.path }
    var url: URL
    var section: CleanupSection
    var size: Int64
    /// Why Sift suggests it, in plain words ("Figma 124.3 is in Applications").
    var reason: String
    /// Similar photos: the set this shot belongs to, and whether it is Sift's best shot.
    var set: String?
    var best = false
}

enum CleanupAction: String, Sendable { case trash, hold }

protocol CleanupEngine: Sendable {
    var isAvailable: Bool { get }
    /// Finds candidates. Moves nothing.
    func find(in folders: [URL], unopenedMonths: Int) async throws -> [CleanupItem]
    /// Trash, or hold in a `Cleanup` folder beside each file. One undoable batch.
    func apply(_ urls: [URL], action: CleanupAction) async throws -> (batch: Batch?, failures: [String])
}

// MARK: - Tidy (W2: `FolderTidy.plan`, `FolderTidy.apply`)

struct TidyFolder: Identifiable, Hashable, Sendable {
    var id: URL { url }
    var url: URL
    var isRepository = false
    /// Folders Sift made (Finance, Travel…) are listed but dimmed.
    var siftCreated = false
}

struct TidyGroup: Identifiable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var folders: [TidyFolder]
    var reason: String
    /// Grouped by meaning by the model: shown as Check, never preselected.
    var suggested = false
    var checked = true
}

struct TidyPlan: Hashable, Sendable {
    var root: URL
    var groups: [TidyGroup]
    var others: [TidyFolder]
}

protocol TidyEngine: Sendable {
    var isAvailable: Bool { get }
    func plan(for folder: URL) async throws -> TidyPlan
    /// Moves each group's folders, whole, into `root/<name>/`. One undoable batch.
    func apply(_ groups: [TidyGroup], in root: URL) async throws -> (batch: Batch?, failures: [String])
}

// MARK: - Plain-English rules (W2: `RuleParser.parse`)

struct RuleCondition: Hashable, Sendable {
    var subject: Rule.Subject
    var value: String
}

struct ParsedRule: Hashable, Sendable {
    var rule: Rule
    /// Further conditions joined with "and" (`Rule.also` once W2 lands it).
    var also: [RuleCondition] = []
    var modelAssisted = false
}

enum RuleParse: Hashable, Sendable {
    case understood(ParsedRule)
    /// Could not understand; this is the nearest rule Sift can offer.
    case closest(ParsedRule)
    case failed
}

protocol RuleParsing: Sendable {
    var isAvailable: Bool { get }
    func parse(_ sentence: String, settings: Settings) async -> RuleParse
    /// The rule to store. With W2's engine this carries the `also` conditions.
    func rule(from parsed: ParsedRule) -> Rule
    func matchCount(_ parsed: ParsedRule, in files: [IndexedFile]) -> Int
}

// MARK: - Index privacy (W1: index status, forget, erase, exclusions, crawl)

struct IndexFolderStat: Identifiable, Hashable, Sendable {
    var id: URL { folder }
    var folder: URL
    var files: Int
    var bytes: Int64
    var indexed: Bool
}

struct IndexStatus: Hashable, Sendable {
    var files = 0
    var bytes: Int64 = 0
    var location: URL
    var folders: [IndexFolderStat] = []
    var crawlOn = false
    /// Files read and to read while the background crawl runs.
    var crawlDone = 0
    var crawlTotal = 0
    var crawlPaused = false
}

protocol IndexPrivacy: Sendable {
    var isAvailable: Bool { get }
    func status(folders: [URL]) async -> IndexStatus
    func setIndexed(_ on: Bool, folder: URL) async
    func forget(folder: URL) async
    func forget(file: URL) async
    func erase() async
    func setCrawl(_ on: Bool) async
    func setCrawlPaused(_ paused: Bool) async
}

// MARK: - Receipt bundles (W2: `Bundles.plan`, `Bundles.create`)

enum BundlePeriod: Hashable, Sendable {
    case month(year: Int, month: Int)
    case year(Int)
}

struct BundlePlan: Hashable, Sendable {
    /// "Receipts 2026-11.zip"
    var name: String
    var folder: URL
    var files: [URL]
    /// One per currency.
    var totals: [String]
}

protocol BundleEngine: Sendable {
    var isAvailable: Bool { get }
    func plan(_ period: BundlePeriod, in folder: URL) async throws -> BundlePlan
    /// Writes the ZIP with its summary.csv. Originals stay; undo trashes the ZIP.
    func create(_ plan: BundlePlan) async throws -> (zip: URL, batch: UUID?)
}

// MARK: - Bulk actions (W2: needs `Library.move(_:origin:)` for moves between folders)

enum BulkAction: Hashable, Sendable {
    case siftNames
    case replace(find: String, with: String)
    case add(text: String, before: Bool)
    case move(folder: String)
    case trash
}

struct BulkChange: Identifiable, Hashable, Sendable {
    var id: URL { url }
    var url: URL
    var newName: String
    /// Folder shown after the arrow, relative to the sorted folder ("Downloads/Work").
    var newLocation: String
    /// Why this file will be left as it is. Nil when it will change.
    var skip: String?
}

protocol BulkEngine: Sendable {
    func preview(_ action: BulkAction, urls: [URL], settings: Settings) async -> [BulkChange]
    func apply(_ changes: [BulkChange], action: BulkAction, settings: Settings) async -> (batch: Batch?, failures: [String])
}

// MARK: - Mac integration (W3: `SystemHooks`)

enum BackgroundStatus: Hashable, Sendable {
    case notInstalled
    case on(lastRan: Date?)
    case failed(String)
}

enum SiftSound: String, CaseIterable, Sendable { case filed, held, undone }

protocol SystemHooksProtocol: Sendable {
    var isAvailable: Bool { get }
    func backgroundStatus() async -> BackgroundStatus
    /// Installs or removes the LaunchAgent (`sift agent install|uninstall`).
    func setBackgroundSorting(_ on: Bool) async -> BackgroundStatus
    func play(_ sound: SiftSound)
}

// MARK: - Sorting extras (W2)

protocol SortingExtras: Sendable {
    /// iCloud Drive's Downloads folder when it exists on this Mac.
    var iCloudDownloads: URL? { get }
    /// 1–12, from the region (IN and UK April, AU July, US January).
    var regionalFinancialYearStart: Int { get }
}

// MARK: - Settings these features need

/// Settings that belong in `Settings.intelligence / sorting / system` (owned by W1, W2, W3). Held in the app's
/// own preferences until those fields land; `EngineHub.sync` is where they are handed to the engine.
struct EngineSettings: Codable, Hashable {
    // → Settings.sorting (W2)
    var financialYearStart = 0            // 0 = follow the region
    var taxByFinancialYear = true
    var financialYearForAllFinance = false
    var duplicatesToTrash = false         // false = a Duplicates folder beside them
    var cleanupUnopenedMonths = 6
    // → Settings.system (W3)
    var backgroundSorting = false
    var quietInFocus = true
    var sounds = "off"                    // off, filed, all
    // → Settings.intelligence (W1)
    var agentIndexAccess = true
    var crawl = false

    init() {}
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        financialYearStart = try c.decodeIfPresent(Int.self, forKey: .financialYearStart) ?? 0
        taxByFinancialYear = try c.decodeIfPresent(Bool.self, forKey: .taxByFinancialYear) ?? true
        financialYearForAllFinance = try c.decodeIfPresent(Bool.self, forKey: .financialYearForAllFinance) ?? false
        duplicatesToTrash = try c.decodeIfPresent(Bool.self, forKey: .duplicatesToTrash) ?? false
        cleanupUnopenedMonths = try c.decodeIfPresent(Int.self, forKey: .cleanupUnopenedMonths) ?? 6
        backgroundSorting = try c.decodeIfPresent(Bool.self, forKey: .backgroundSorting) ?? false
        quietInFocus = try c.decodeIfPresent(Bool.self, forKey: .quietInFocus) ?? true
        sounds = try c.decodeIfPresent(String.self, forKey: .sounds) ?? "off"
        agentIndexAccess = try c.decodeIfPresent(Bool.self, forKey: .agentIndexAccess) ?? true
        crawl = try c.decodeIfPresent(Bool.self, forKey: .crawl) ?? false
    }
}
