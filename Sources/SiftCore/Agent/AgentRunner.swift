import Foundation

/// What was in each watched folder the last time a sorter looked. launchd starts the agent *after* a file lands,
/// so "new" means "not in the last snapshot". The app writes it when it quits; the agent when it exits.
public enum AgentSeen {
    static func file(_ directory: URL) -> URL { directory.appendingPathComponent("agent-seen.json") }

    public static func load(directory: URL = Settings.directory) -> [String: Set<String>] {
        guard let d = try? Data(contentsOf: file(directory)), let m = try? JSONDecoder().decode([String: [String]].self, from: d) else { return [:] }
        return m.mapValues(Set.init)
    }

    static func save(_ m: [String: Set<String>], directory: URL) {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        try? enc.encode(m.mapValues { $0.sorted() }).write(to: file(directory), options: .atomic)
    }

    /// Record everything now in these folders as seen.
    public static func snapshot(folders: [URL], settings: Settings, directory: URL = Settings.directory) {
        var m = load(directory: directory)
        for f in folders { m[f.standardizedFileURL.path] = current(f, settings) }
        save(m, directory: directory)
    }

    static func current(_ folder: URL, _ settings: Settings) -> Set<String> {
        Set(Scanner.candidates(in: folder, settings: settings).map(\.standardizedFileURL.path))
    }
}

/// The headless sorter behind `Sift --agent`. UI-free so it can be tested; the app supplies `report` for toasts.
public final class AgentRunner: @unchecked Sendable {
    public enum Outcome: String, Sendable { case finished, busy, nothingToWatch, yielded }

    public let directory: URL
    /// Seconds without arrivals before the agent exits.
    public var idle: TimeInterval
    /// Seconds a file must keep the same size before it counts as arrived.
    public var settle: TimeInterval = 1.5
    private let report: @Sendable (AutoSortResult) async -> Void

    public init(directory: URL = Settings.directory, idle: TimeInterval? = nil, report: @escaping @Sendable (AutoSortResult) async -> Void = { _ in }) {
        self.directory = directory
        self.idle = idle ?? ProcessInfo.processInfo.environment["SIFT_AGENT_IDLE"].flatMap(Double.init) ?? 30
        self.report = report
    }

    private func log(_ s: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) agent[\(getpid())] \(s)\n"
        FileHandle.standardError.write(Data(line.utf8))
    }

    private var yieldRequested: Bool { FileManager.default.fileExists(atPath: WatcherLock.yieldFile(in: directory).path) }

    public func run() async -> Outcome {
        guard let lock = WatcherLock.tryAcquire(in: directory, role: "agent") else {
            log("the app (or another agent) is sorting; exiting")
            return .busy
        }
        defer { lock.release() }
        var settings = Settings.load()
        let folders = LaunchAgent.folders(settings).map { URL(fileURLWithPath: $0) }
        guard !folders.isEmpty else { log("auto-sort is off; exiting"); return .nothingToWatch }

        // Anything that arrived since the last snapshot. A folder seen for the first time starts from now.
        var seen = AgentSeen.load(directory: directory)
        var fresh: [URL] = []
        for f in folders {
            let key = f.standardizedFileURL.path, now = AgentSeen.current(f, settings)
            if let before = seen[key] { fresh += now.subtracting(before).sorted().map { URL(fileURLWithPath: $0) } }
            seen[key] = now
        }
        var outcome = Outcome.finished
        var last = Date()
        // Launched with nothing new (often just our own moves touching the folder): don't linger.
        var quiet = min(idle, 8)
        if !fresh.isEmpty {
            quiet = idle
            log("\(fresh.count) new file(s)")
            await sort(await settled(fresh), settings: settings)
            last = Date()
        }

        // Keep listening for a quiet spell: downloads often come in bursts.
        let arrivals = Arrivals()
        let watcher = FolderWatcher { urls in arrivals.add(urls) }
        watcher.settle = settle
        watcher.watch(folders)
        while Date().timeIntervalSince(last) < quiet {
            if yieldRequested { outcome = .yielded; log("the app opened; handing over"); break }
            try? await Task.sleep(for: .milliseconds(400))
            let urls = arrivals.take()
            guard !urls.isEmpty, !yieldRequested else { continue }
            settings = Settings.load()
            await sort(urls, settings: settings)
            last = Date(); quiet = idle
        }
        watcher.stop()
        AgentSeen.snapshot(folders: folders, settings: Settings.load(), directory: directory)
        log("exiting (\(outcome.rawValue))")
        return outcome
    }

    private func sort(_ urls: [URL], settings: Settings) async {
        let files = urls.filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !files.isEmpty else { return }
        let result = await AutoSorter.handle(files, settings: settings, refiner: await Engines.refiner(settings: settings), origin: .agent)
        log("sorted \(result.batch?.moves.count ?? 0), held \(result.held.count), left alone \(result.leftAlone.count)")
        await report(result)
    }

    /// Waits until each file stops growing (a download still being written must not be read half-done).
    private func settled(_ urls: [URL]) async -> [URL] {
        var sizes = urls.map { FolderWatcher.size($0.path) }
        for _ in 0..<40 {
            try? await Task.sleep(for: .seconds(settle))
            let now = urls.map { FolderWatcher.size($0.path) }
            if now == sizes { break }
            sizes = now
        }
        return urls
    }
}

/// Thread-safe inbox between the FSEvents queue and the run loop.
final class Arrivals: @unchecked Sendable {
    private var urls: [URL] = []
    private let lock = NSLock()
    func add(_ u: [URL]) { lock.lock(); urls += u; lock.unlock() }
    func take() -> [URL] { lock.lock(); defer { urls = []; lock.unlock() }; return urls }
}
