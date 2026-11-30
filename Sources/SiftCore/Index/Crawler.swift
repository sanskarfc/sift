import Foundation

/// Opt-in, low-priority reading of the folders the user added, so search and Ask cover files Sift never sorted.
/// Never enters git repositories, bundles, hidden files, excluded folders, ignore-rule matches or iCloud-only files.
public actor IndexCrawler {
    public static var shared: IndexCrawler { PerDirectory.instance(of: IndexCrawler.self) { _ in IndexCrawler() } }

    public enum State: String, Codable, Sendable { case idle, running, paused, finished, cancelled }

    public struct Progress: Codable, Sendable, Equatable {
        public var state: State = .idle
        /// Files looked at so far, out of `total` found.
        public var done = 0
        public var total = 0
        /// Files read and indexed (the rest were unchanged since last time).
        public var indexed = 0
        public var unchanged = 0
        public var current: String?
        public var fraction: Double { total == 0 ? 0 : Double(done) / Double(total) }
    }

    public private(set) var progress = Progress()
    private var task: Task<Void, Never>?
    private var resumers: [CheckedContinuation<Void, Never>] = []
    private var observers: [UUID: @Sendable (Progress) -> Void] = [:]
    /// Test hook: called after each file.
    var afterFile: (@Sendable (Int) async -> Void)?

    public init() {}

    /// Start (or restart) a crawl. Unchanged files are skipped quickly, so restarting resumes where it left off.
    public func start(folders: [URL], settings: Settings = Settings.load(), index: SearchIndex = .shared) {
        task?.cancel()
        progress = Progress(state: .running)
        publish()
        task = Task(priority: .background) { [weak self] in
            guard let self else { return }
            let files = await Self.files(in: folders, settings: settings, index: index)
            await self.setTotal(files.count)
            for (i, url) in files.enumerated() {
                if Task.isCancelled { break }
                await self.waitWhilePaused()
                if Task.isCancelled { break }
                await self.begin(url)
                if await index.needsIndexing(url) {
                    let x = await Extractor.extract(url)
                    var a = Analyzer.analyze(x, settings: settings)
                    a.sceneLabels = x.imageLabels
                    await index.observe(x, a, at: url)
                    await self.finish(indexed: true)
                } else {
                    await self.finish(indexed: false)
                }
                if let hook = await self.afterFile { await hook(i + 1) }
                await Task.yield()
            }
            await self.end()
        }
    }

    public func pause() {
        guard progress.state == .running else { return }
        progress.state = .paused
        publish()
    }

    public func resume() {
        guard progress.state == .paused else { return }
        progress.state = .running
        publish()
        resumers.forEach { $0.resume() }
        resumers.removeAll()
    }

    public func cancel() {
        task?.cancel()
        progress.state = .cancelled
        resumers.forEach { $0.resume() }
        resumers.removeAll()
        publish()
    }

    /// Wait for the current crawl to end (finished or cancelled).
    public func wait() async { await task?.value }

    /// Get every progress change. Returns a token for `stopObserving`.
    @discardableResult
    public func observe(_ f: @escaping @Sendable (Progress) -> Void) -> UUID {
        let id = UUID()
        observers[id] = f
        return id
    }

    public func stopObserving(_ id: UUID) { observers[id] = nil }

    func setAfterFile(_ f: (@Sendable (Int) async -> Void)?) { afterFile = f }

    private func publish() { let p = progress; observers.values.forEach { $0(p) } }
    private func setTotal(_ n: Int) { progress.total = n; publish() }
    private func begin(_ u: URL) { progress.current = u.path }
    private func finish(indexed: Bool) {
        progress.done += 1
        if indexed { progress.indexed += 1 } else { progress.unchanged += 1 }
        publish()
    }
    private func end() {
        if progress.state != .cancelled { progress.state = .finished }
        progress.current = nil
        publish()
    }

    private func waitWhilePaused() async {
        guard progress.state == .paused else { return }
        await withCheckedContinuation { resumers.append($0) }
    }

    // MARK: Scope

    static let skippedExtensions: Set<String> = ["download", "crdownload", "part", "partial", "tmp", "opdownload", "icloud", "dmg", "pkg", "iso", "zip"]
    static let bundleExtensions: Set<String> = ["app", "photoslibrary", "xcodeproj", "xcworkspace", "bundle", "framework", "musiclibrary", "tvlibrary"]

    /// Files a crawl may read, in a stable order.
    static func files(in folders: [URL], settings: Settings, index: SearchIndex) async -> [URL] {
        files(in: folders, settings: settings, excluded: await index.exclusions())
    }

    static func files(in folders: [URL], settings: Settings, excluded: [String]) -> [URL] {
        let ignore = settings.rules.filter { $0.enabled && $0.section == .ignore && [.nameContains, .inFolder].contains($0.subject) }
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isPackageKey, .isHiddenKey, .isSymbolicLinkKey, .fileSizeKey,
                                      .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey]
        var out: [URL] = []
        var seen = Set<String>()
        func isExcluded(_ p: String) -> Bool { excluded.contains { p == $0 || p.hasPrefix($0.hasSuffix("/") ? $0 : $0 + "/") } }
        for folder in folders {
            let root = folder.standardizedFileURL
            if isExcluded(root.path) || Scanner.isInsideRepository(root) { continue }
            guard let e = fm.enumerator(at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { continue }
            for case let url as URL in e {
                let path = url.standardizedFileURL.path
                guard let v = try? url.resourceValues(forKeys: Set(keys)) else { continue }
                if v.isHidden == true || v.isSymbolicLink == true { if v.isDirectory == true { e.skipDescendants() }; continue }
                if v.isDirectory == true && v.isPackage != true {
                    if isExcluded(path) || fm.fileExists(atPath: url.appendingPathComponent(".git").path) { e.skipDescendants() }
                    continue
                }
                if v.isPackage == true || bundleExtensions.contains(url.pathExtension.lowercased()) { continue }
                guard v.isRegularFile == true, (v.fileSize ?? 0) > 0, !skippedExtensions.contains(url.pathExtension.lowercased()) else { continue }
                // iCloud-only files: never trigger a download.
                if v.isUbiquitousItem == true, v.ubiquitousItemDownloadingStatus != .current { continue }
                if isExcluded(path) { continue }
                if ignore.contains(where: { $0.matches(Analysis(), url: url, text: "") }) { continue }
                if seen.insert(path).inserted { out.append(url.standardizedFileURL) }
            }
        }
        return out
    }
}
