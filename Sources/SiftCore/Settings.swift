import Foundation

public struct Settings: Codable, Hashable, Sendable {
    /// Tokens: {who} {what} {amount} {date} {place} {original}
    public var template = "{who} {what} {date} {amount}"
    public var dateFormat = "yyyy-MM-dd"
    /// Between name parts: " ", " - " or "_".
    public var separator = " "
    /// DocKind.rawValue → template, overriding `template` for that kind.
    public var kindTemplates: [String: String] = [:]
    /// Folder path → also sort files in its subfolders.
    public var includeSubfolders: [String: Bool] = [:]
    public var rules: [Rule] = []
    /// Built-in category → folder name overrides (e.g. "Finance" → "Money").
    public var folderNames: [String: String] = [:]
    /// Categories the user switched off: those files are renamed but left in place.
    public var disabledCategories: Set<String> = []
    public var renameEnabled = true
    public var sortEnabled = true
    public var watchedFolders: [String] = []
    public var autoSort = false
    /// Auto-sort only files at or above this confidence; the rest wait for review.
    public var autoSortThreshold = 0.85
    public var useLocalModel = false
    public var localModelEndpoint = "http://127.0.0.1:8765/v1"
    public var transcribeAudio = true
    public var addFinderTags = true
    /// Folders where auto-sort is on (path → on). Missing means off.
    public var autoSortFolders: [String: Bool] = [:]
    public var showNotchToast = true
    public var playSound = false
    /// "builtIn", "apple", "local"
    public var engine = "builtIn"
    /// Ask a local Kev decision model (github.com/jaredpalmer/kev) for a second opinion on folders.
    public var useKev = false
    public var kevEndpoint = "http://127.0.0.1:8009"
    /// Grouped settings, one per workstream (Settings+*.swift).
    public var intelligence = IntelligenceSettings()
    public var sorting = SortingSettings()
    public var system = SystemSettings()
    public var appearance = AppearanceSettings()

    public init() {}

    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func get<T: Decodable>(_ k: CodingKeys, _ d: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) .flatMap { $0 } ?? d }
        template = get(.template, template); dateFormat = get(.dateFormat, dateFormat); rules = get(.rules, rules)
        folderNames = get(.folderNames, folderNames); disabledCategories = get(.disabledCategories, disabledCategories)
        renameEnabled = get(.renameEnabled, renameEnabled); sortEnabled = get(.sortEnabled, sortEnabled)
        watchedFolders = get(.watchedFolders, watchedFolders); autoSort = get(.autoSort, autoSort)
        autoSortThreshold = get(.autoSortThreshold, autoSortThreshold); useLocalModel = get(.useLocalModel, useLocalModel)
        localModelEndpoint = get(.localModelEndpoint, localModelEndpoint); transcribeAudio = get(.transcribeAudio, transcribeAudio)
        addFinderTags = get(.addFinderTags, addFinderTags); autoSortFolders = get(.autoSortFolders, autoSortFolders)
        showNotchToast = get(.showNotchToast, showNotchToast); playSound = get(.playSound, playSound); engine = get(.engine, engine)
        useKev = get(.useKev, useKev); kevEndpoint = get(.kevEndpoint, kevEndpoint)
        intelligence = get(.intelligence, intelligence); sorting = get(.sorting, sorting)
        system = get(.system, system); appearance = get(.appearance, appearance)
        separator = get(.separator, separator); kindTemplates = get(.kindTemplates, kindTemplates); includeSubfolders = get(.includeSubfolders, includeSubfolders)
    }

    public func category(for a: Analysis, extension ext: String, text: String) -> String {
        let base = a.kind.defaultCategory
        return folderNames[base] ?? base
    }

    // MARK: Persistence

    public static var directory: URL {
        // SIFT_DATA_DIR isolates history, index and settings (tests, sandboxes, agents).
        let d = ProcessInfo.processInfo.environment["SIFT_DATA_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Sift", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static var file: URL { directory.appendingPathComponent("settings.json") }

    public static func load() -> Settings {
        guard let data = try? Data(contentsOf: file), let s = try? JSONDecoder().decode(Settings.self, from: data) else { return Settings() }
        return s
    }

    public func save() {
        let enc = JSONEncoder(); enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? enc.encode(self).write(to: Settings.file, options: .atomic)
    }
}
