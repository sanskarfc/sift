import Foundation
import CoreServices
import UniformTypeIdentifiers

public enum CleanupKind: String, Codable, CaseIterable, Sendable {
    case installers, oldScreenshots = "old_screenshots", unopened, largest, similarPhotos = "similar_photos"

    public var title: String {
        switch self {
        case .installers: "Installers already installed"
        case .oldScreenshots: "Old screenshots"
        case .unopened: "Not opened in months"
        case .largest: "Largest files"
        case .similarPhotos: "Near-identical photos"
        }
    }
}

/// A file a finder suggests clearing, and why. Finders only suggest; nothing moves until the user applies.
public struct CleanupItem: Codable, Hashable, Sendable, Identifiable {
    public var id: String { path }
    public var path: String
    public var name: String
    public var size: Int
    public var reason: String
    /// Last opened (Spotlight's last-used date), ISO date, when known.
    public var lastUsed: String?
    /// Near-identical photos: the shot Sift keeps.
    public var keep: String?
    /// Preselected in the review (true for clear-cut finds; largest files are never preselected).
    public var include: Bool

    enum CodingKeys: String, CodingKey { case path, name, size, reason, lastUsed = "last_used", keep, include }
    public var url: URL { URL(fileURLWithPath: path) }
}

public struct CleanupSection: Codable, Hashable, Sendable, Identifiable {
    public var id: String { kind.rawValue }
    public var kind: CleanupKind
    public var title: String
    public var items: [CleanupItem]
    public var reclaimableBytes: Int
    enum CodingKeys: String, CodingKey { case kind, title, items, reclaimableBytes = "reclaimable_bytes" }
}

public struct CleanupReport: Codable, Sendable {
    public var folders: [String]
    public var sections: [CleanupSection]
    /// Distinct files across sections.
    public var reclaimableBytes: Int
    enum CodingKeys: String, CodingKey { case folders, sections, reclaimableBytes = "reclaimable_bytes" }
}

public struct CleanupOptions: @unchecked Sendable {
    public var kinds: Set<CleanupKind> = Set(CleanupKind.allCases)
    public var now = Date()
    public var screenshotAgeDays = 30
    public var unopenedMonths = 6
    public var largestCount = 20
    public var largestMinBytes = 50_000_000
    /// Where installed apps live.
    public var appFolders: [URL] = [URL(fileURLWithPath: "/Applications"), FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")]
    /// Last time a file was opened. Defaults to Spotlight's kMDItemLastUsedDate.
    public var lastUsed: (URL) -> Date? = Cleanup.spotlightLastUsed
    public var maxFiles = 50_000
    public init() {}
    public init(settings: SortingSettings) { self.init(); unopenedMonths = settings.unopenedMonths }
}

public enum CleanupAction: String, Codable, Sendable {
    /// Move to the macOS Trash.
    case trash
    /// Move into a `Cleanup/` folder beside the file, to decide later.
    case hold
}

/// Smart Cleanup: five read-only finders, then one undoable batch for what the user picks.
public enum Cleanup {
    public static let holdFolder = "Cleanup"

    struct FileInfo { let url: URL; let size: Int; let created: Date?; let modified: Date?; let lastUsed: Date?; let type: UTType? }

    /// Run the finders over folders (recursively, skipping hidden files, bundles, repositories and iCloud-only files).
    ///
    /// `onSection` is called on the calling thread as each finder finishes, in the order the sections are shown, so an
    /// interface can fill in section by section: the cheap finders report as soon as the folders are listed, and the
    /// photo comparison, which reads pixels, reports last. A section with nothing in it is still reported, so the
    /// caller knows that finder is done. The returned report is the same with or without the callback.
    public static func report(_ folders: [URL], options: CleanupOptions = CleanupOptions(), onSection: ((CleanupSection) -> Void)? = nil) -> CleanupReport {
        let files = enumerate(folders, options: options)
        var sections: [CleanupSection] = []
        func add(_ kind: CleanupKind, _ items: [CleanupItem]) {
            guard options.kinds.contains(kind) else { return }
            let section = CleanupSection(kind: kind, title: kind.title, items: items, reclaimableBytes: items.reduce(0) { $0 + $1.size })
            sections.append(section)
            onSection?(section)
        }
        if options.kinds.contains(.installers) { add(.installers, installers(files, options: options)) }
        if options.kinds.contains(.oldScreenshots) { add(.oldScreenshots, oldScreenshots(files, options: options)) }
        if options.kinds.contains(.unopened) { add(.unopened, unopened(files, options: options)) }
        if options.kinds.contains(.largest) { add(.largest, largest(files, options: options)) }
        if options.kinds.contains(.similarPhotos) { add(.similarPhotos, similarPhotos(files)) }
        var seen = Set<String>()
        let total = sections.flatMap(\.items).filter { seen.insert($0.path).inserted }.reduce(0) { $0 + $1.size }
        return CleanupReport(folders: folders.map(\.path), sections: sections, reclaimableBytes: total)
    }

    static func enumerate(_ folders: [URL], options: CleanupOptions) -> [FileInfo] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isPackageKey, .fileSizeKey, .creationDateKey, .contentModificationDateKey, .isSymbolicLinkKey]
        var out: [FileInfo] = []
        var seen = Set<String>()
        for folder in folders where !Scanner.isInsideRepository(folder) {
            guard let e = fm.enumerator(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { continue }
            for case let u as URL in e {
                guard out.count < options.maxFiles, let v = try? u.resourceValues(forKeys: Set(keys)) else { continue }
                if v.isDirectory == true {
                    if v.isPackage == true || fm.fileExists(atPath: u.appendingPathComponent(".git").path) || u.lastPathComponent == holdFolder { e.skipDescendants() }
                    if v.isPackage == true, ["dmg", "pkg"].contains(u.pathExtension.lowercased()) == false { continue }
                    if v.isPackage != true { continue }
                }
                if v.isSymbolicLink == true || CloudFiles.isCloudOnly(u) { continue }
                guard seen.insert(u.standardizedFileURL.path).inserted else { continue }
                let size = v.fileSize ?? (v.isPackage == true ? directorySize(u) : 0)
                out.append(FileInfo(url: u, size: size, created: v.creationDate, modified: v.contentModificationDate,
                                    lastUsed: options.lastUsed(u), type: UTType(filenameExtension: u.pathExtension.lowercased())))
            }
        }
        return out
    }

    static func directorySize(_ u: URL) -> Int {
        var n = 0
        if let e = FileManager.default.enumerator(at: u, includingPropertiesForKeys: [.fileSizeKey]) {
            for case let f as URL in e { n += (try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
        }
        return n
    }

    /// Spotlight's "last opened" date; nil when Spotlight doesn't know (never opened, or not indexed).
    public static func spotlightLastUsed(_ u: URL) -> Date? {
        guard let item = MDItemCreateWithURL(nil, u as CFURL) else { return nil }
        return MDItemCopyAttribute(item, kMDItemLastUsedDate) as? Date
    }

    static func ago(_ d: Date, now: Date) -> String {
        let days = Int(now.timeIntervalSince(d) / 86_400)
        if days >= 60 { return "\(days / 30) months ago" }
        if days >= 2 { return "\(days) days ago" }
        return days == 1 ? "yesterday" : "today"
    }

    static func item(_ f: FileInfo, _ reason: String, keep: URL? = nil, include: Bool = true) -> CleanupItem {
        CleanupItem(path: f.url.path, name: f.url.lastPathComponent, size: f.size, reason: reason,
                    lastUsed: f.lastUsed.map { Format.date($0) }, keep: keep?.path, include: include)
    }

    // MARK: Installers already installed

    public struct InstalledApp: Sendable { public var name: String; public var key: String; public var version: String?; public var url: URL }

    public static func installedApps(in folders: [URL]) -> [InstalledApp] {
        let fm = FileManager.default
        var out: [InstalledApp] = []
        func add(_ app: URL) {
            let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
            let name = app.deletingPathExtension().lastPathComponent
            let version = (info?["CFBundleShortVersionString"] as? String) ?? (info?["CFBundleVersion"] as? String)
            out.append(InstalledApp(name: name, key: appKey(name), version: version, url: app))
            if let display = info?["CFBundleDisplayName"] as? String ?? info?["CFBundleName"] as? String, appKey(display) != appKey(name) {
                out.append(InstalledApp(name: display, key: appKey(display), version: version, url: app))
            }
        }
        for folder in folders {
            for u in (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] {
                if u.pathExtension == "app" { add(u) }
                else if (try? u.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    for v in (try? fm.contentsOfDirectory(at: u, includingPropertiesForKeys: nil)) ?? [] where v.pathExtension == "app" { add(v) }
                }
            }
        }
        return out
    }

    static func appKey(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }

    static let installerNoise: Set<String> = ["mac", "macos", "osx", "darwin", "universal", "arm64", "aarch64", "x64", "x86", "x86_64", "amd64", "intel",
                                             "apple", "silicon", "applesilicon", "installer", "install", "setup", "release", "stable", "latest", "full", "dmg", "pkg", "for", "app", "v"]

    /// "Slack-4.35.131-macOS-arm64.dmg" → ("slack", "4.35.131").
    static func installerKey(_ stem: String) -> (key: String, version: String?) {
        let version = stem.range(of: #"\d+(\.\d+)+"#, options: .regularExpression).map { String(stem[$0]) }
        var t = stem
        if let r = t.range(of: #"[vV]?\d+(\.\d+)+.*$"#, options: .regularExpression) { t = String(t[..<r.lowerBound]) }
        let words = t.split { !$0.isLetter && !$0.isNumber }.map { $0.lowercased() }.filter { !installerNoise.contains($0) && !$0.allSatisfy(\.isNumber) }
        return (words.joined(), version)
    }

    /// -1, 0, 1 comparing dotted versions numerically.
    static func compareVersions(_ a: String, _ b: String) -> Int {
        let x = a.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }, y = b.split(separator: ".").map { Int($0.prefix { $0.isNumber }) ?? 0 }
        for i in 0..<max(x.count, y.count) {
            let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0
            if p != q { return p < q ? -1 : 1 }
        }
        return 0
    }

    static func installers(_ files: [FileInfo], options: CleanupOptions) -> [CleanupItem] {
        let apps = installedApps(in: options.appFolders)
        guard !apps.isEmpty else { return [] }
        var out: [CleanupItem] = []
        for f in files where ["dmg", "pkg", "mpkg", "zip"].contains(f.url.pathExtension.lowercased()) {
            // Exact match only: "SafariNotebook" is not Safari.
            let (key, version) = installerKey(f.url.deletingPathExtension().lastPathComponent)
            guard key.count >= 3, let app = apps.first(where: { $0.key == key }) else { continue }
            if let v = version, let installed = app.version {
                guard compareVersions(v, installed) <= 0 else { continue }   // a newer installer is an update, not clutter
                out.append(item(f, v == installed || compareVersions(v, installed) == 0
                    ? "\(app.name) \(installed) is installed; this is the same version."
                    : "\(app.name) \(installed) is installed; this installer is older (\(v))."))
            } else {
                out.append(item(f, "\(app.name) is installed in \(app.url.deletingLastPathComponent().lastPathComponent)."))
            }
        }
        return out.sorted { $0.size > $1.size }
    }

    // MARK: Old screenshots

    static func isScreenshot(_ f: FileInfo) -> Bool {
        guard f.type?.conforms(to: .image) == true || f.type?.conforms(to: .movie) == true else { return false }
        return Analyzer.screenshotName(f.url.deletingPathExtension().lastPathComponent) || Analyzer.screenRecordingName(f.url.deletingPathExtension().lastPathComponent)
            || Extractor.hasScreenCaptureFlag(f.url)
    }

    static func oldScreenshots(_ files: [FileInfo], options: CleanupOptions) -> [CleanupItem] {
        let cutoff = options.now.addingTimeInterval(-Double(options.screenshotAgeDays) * 86_400)
        return files.filter(isScreenshot).compactMap { f -> CleanupItem? in
            guard let taken = f.created ?? f.modified, taken < cutoff else { return nil }
            if let used = f.lastUsed, used > cutoff { return nil }
            let opened = f.lastUsed.map { "last opened \(ago($0, now: options.now))" } ?? "not opened since"
            return item(f, "Taken \(ago(taken, now: options.now)), \(opened).")
        }.sorted { $0.path < $1.path }
    }

    // MARK: Not opened in months

    static func unopened(_ files: [FileInfo], options: CleanupOptions) -> [CleanupItem] {
        let cutoff = Calendar(identifier: .gregorian).date(byAdding: .month, value: -options.unopenedMonths, to: options.now) ?? options.now
        return files.compactMap { f -> CleanupItem? in
            // Activity: last opened (or arrival when never opened) or last edited, whichever is later.
            let activity = [f.lastUsed ?? f.created, f.modified].compactMap { $0 }.max()
            guard let a = activity, a < cutoff else { return nil }
            let why = f.lastUsed.map { "Last opened \(ago($0, now: options.now))." } ?? "Not opened since it arrived \(ago(a, now: options.now))."
            return item(f, why)
        }.sorted { $0.size > $1.size }
    }

    // MARK: Largest

    static func largest(_ files: [FileInfo], options: CleanupOptions) -> [CleanupItem] {
        let fmt = ByteCountFormatter()
        return files.filter { $0.size >= options.largestMinBytes }.sorted { $0.size > $1.size }.prefix(options.largestCount)
            .map { item($0, "\(fmt.string(fromByteCount: Int64($0.size))).", include: false) }
    }

    // MARK: Near-identical photos

    static func similarPhotos(_ files: [FileInfo]) -> [CleanupItem] {
        let photos = files.filter { f in
            ["jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "webp"].contains(f.url.pathExtension.lowercased()) && !isScreenshot(f)
        }
        guard photos.count > 1 else { return [] }
        let byPath = Dictionary(photos.map { ($0.url.standardizedFileURL.path, $0) }, uniquingKeysWith: { a, _ in a })
        var out: [CleanupItem] = []
        for set in Duplicates.sets(photos.map(\.url)) {
            let urls = set.members.map(\.url)
            let pick = BestShot.pick(urls)
            let best = urls[pick.index]
            for u in urls where u != best {
                guard let f = byPath[u.standardizedFileURL.path] else { continue }
                let why = set.kind == .identical
                    ? "Same picture as \(best.lastPathComponent)."
                    : "Near-identical to \(best.lastPathComponent), which Sift keeps: \(pick.reason)."
                out.append(item(f, why, keep: best))
            }
        }
        return out
    }

    // MARK: Apply

    public struct ApplyResult: Codable, Sendable {
        public var batch: AgentBatch?
        public var moved: Int
        public var skipped: [String]
    }

    /// Trash the chosen files, or hold them in a `Cleanup/` folder beside each one. One undoable batch.
    public static func apply(_ urls: [URL], action: CleanupAction, library: Library = .shared) async -> ApplyResult {
        let fm = FileManager.default
        let present = urls.filter { fm.fileExists(atPath: $0.path) }
        let gone = urls.filter { !fm.fileExists(atPath: $0.path) }.map(\.path)
        switch action {
        case .trash:
            let b = await library.trash(present, origin: .cleanup)
            let done = Set(b?.moves.map(\.from.path) ?? [])
            return ApplyResult(batch: b.map(AgentBatch.init), moved: done.count, skipped: gone + present.map(\.path).filter { !done.contains($0) })
        case .hold:
            let ops = present.map { u in
                FileOp(kind: .move, from: u, to: u.deletingLastPathComponent().appendingPathComponent(holdFolder, isDirectory: true).appendingPathComponent(u.lastPathComponent), category: holdFolder)
            }
            let (b, failures) = await library.perform(ops, origin: .cleanup)
            return ApplyResult(batch: b.map(AgentBatch.init), moved: b?.moves.count ?? 0, skipped: gone + failures.map(\.0.from.path))
        }
    }
}
