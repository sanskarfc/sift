import Foundation

/// The per-user LaunchAgent that sorts new arrivals while Sift is closed (docs/PLAN.md §2b).
/// launchd starts `Sift.app/Contents/MacOS/Sift --agent` when a watched folder changes; the agent drains new files
/// and exits after a quiet spell, so nothing idles in memory. A plain plist: inspectable and removable by hand.
public enum LaunchAgent {
    public static let label = "dev.sift.agent"

    public struct Status: Codable, Sendable {
        public var installed: Bool
        public var loaded: Bool
        public var plist: String
        public var executable: String?
        public var folders: [String]
        public var lockHolder: String?
        public var dataDirectory: String?
    }

    public enum Failure: Error, CustomStringConvertible {
        case noFolders, noExecutable(String), launchctl(String)
        public var description: String {
            switch self {
            case .noFolders: return "No folders have auto-sort on. Turn on auto-sort for a folder first."
            case .noExecutable(let p): return "Sift.app was not found at \(p). Pass --app /path/to/Sift.app."
            case .launchctl(let s): return "launchctl failed: \(s)"
            }
        }
    }

    /// `~/Library/LaunchAgents`. SIFT_LAUNCH_AGENTS_DIR overrides it for tests that only check the plist.
    public static var directory: URL {
        if let d = ProcessInfo.processInfo.environment["SIFT_LAUNCH_AGENTS_DIR"] { return URL(fileURLWithPath: d, isDirectory: true) }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
    }
    public static var plistURL: URL { directory.appendingPathComponent(label + ".plist") }
    static var drivesLaunchd: Bool { ProcessInfo.processInfo.environment["SIFT_LAUNCH_AGENTS_DIR"] == nil }

    /// The folders the agent watches: auto-sort is on and the folder isn't switched off.
    public static func folders(_ s: Settings) -> [String] {
        guard s.autoSort else { return [] }
        return s.watchedFolders.filter { s.autoSortFolders[$0] != false && s.autoSortFolders[URL(fileURLWithPath: $0).standardizedFileURL.path] != false }
    }

    /// The app executable to run. Accepts a Sift.app bundle or the executable itself.
    public static func executable(app: String?) -> String? {
        let fm = FileManager.default
        func resolve(_ p: String) -> String? {
            let path = URL(fileURLWithPath: (p as NSString).expandingTildeInPath).standardizedFileURL.path
            if path.hasSuffix(".app") { let e = path + "/Contents/MacOS/Sift"; return fm.isExecutableFile(atPath: e) ? e : nil }
            return fm.isExecutableFile(atPath: path) ? path : nil
        }
        if let app { return resolve(app) }
        // The CLI inside the bundle sits beside the app's executable.
        let here = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent().appendingPathComponent("Sift").path
        if let e = resolve(here) { return e }
        return resolve("/Applications/Sift.app")
    }

    public static func plist(executable: String, folders: [String], dataDirectory: String?) -> [String: Any] {
        var p: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executable, "--agent"],
            "WatchPaths": folders,
            "RunAtLoad": true,
            "LimitLoadToSessionType": "Aqua",
            "ProcessType": "Interactive",
            // launchd's default is 10 s between launches; files should be sorted within 15 s of landing.
            "ThrottleInterval": 3,
            "StandardErrorPath": Settings.directory.appendingPathComponent("agent.log").path,
        ]
        if let dataDirectory { p["EnvironmentVariables"] = ["SIFT_DATA_DIR": dataDirectory] }
        return p
    }

    /// Writes the plist for the current settings and (re)loads it. Safe to call again whenever folders change.
    @discardableResult
    public static func install(settings: Settings = .load(), app: String? = nil) throws -> Status {
        let folders = folders(settings)
        guard !folders.isEmpty else { throw Failure.noFolders }
        guard let exe = executable(app: app) else { throw Failure.noExecutable(app ?? "/Applications/Sift.app") }
        let data = ProcessInfo.processInfo.environment["SIFT_DATA_DIR"]
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Files already sitting in the folders are not "new": only later arrivals get sorted.
        AgentSeen.snapshot(folders: folders.map { URL(fileURLWithPath: $0) }, settings: settings)
        let bytes = try PropertyListSerialization.data(fromPropertyList: plist(executable: exe, folders: folders, dataDirectory: data), format: .xml, options: 0)
        if drivesLaunchd { unload() }
        try bytes.write(to: plistURL, options: .atomic)
        if drivesLaunchd {
            // bootout finishes asynchronously; bootstrap right after it can fail with EIO. Retry briefly.
            var r = launchctl(["bootstrap", domain, plistURL.path])
            for _ in 0..<10 where r.status != 0 {
                usleep(300_000)
                r = launchctl(["bootstrap", domain, plistURL.path])
            }
            if r.status != 0 { throw Failure.launchctl(r.output.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
        return status()
    }

    /// Unloads and removes the plist. Removing something that isn't there is fine.
    @discardableResult
    public static func uninstall() -> Status {
        if drivesLaunchd { unload() }
        try? FileManager.default.removeItem(at: plistURL)
        return status()
    }

    public static func status() -> Status {
        let dict = (try? Data(contentsOf: plistURL)).flatMap { try? PropertyListSerialization.propertyList(from: $0, format: nil) as? [String: Any] }
        let loaded = drivesLaunchd && launchctl(["print", domain + "/" + label]).status == 0
        let holder = WatcherLock.holder().map { "\($0.role) (pid \($0.pid))" }
        return Status(installed: dict != nil, loaded: loaded, plist: plistURL.path,
                      executable: (dict?["ProgramArguments"] as? [String])?.first,
                      folders: dict?["WatchPaths"] as? [String] ?? [],
                      lockHolder: holder,
                      dataDirectory: (dict?["EnvironmentVariables"] as? [String: String])?["SIFT_DATA_DIR"])
    }

    /// bootout, then wait until launchd has really let go.
    static func unload() {
        guard launchctl(["bootout", domain + "/" + label]).status == 0 else { return }
        for _ in 0..<20 where launchctl(["print", domain + "/" + label]).status == 0 { usleep(100_000) }
    }

    static var domain: String { "gui/\(getuid())" }

    @discardableResult
    static func launchctl(_ args: [String]) -> (status: Int32, output: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe; p.standardError = pipe
        do { try p.run() } catch { return (-1, "\(error)") }
        let out = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: out, as: UTF8.self))
    }
}
