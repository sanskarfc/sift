import Foundation

/// `watcher.lock` in the data directory: whoever holds it is the one process sorting new arrivals.
/// The app takes it while open; the background agent takes it while it runs and exits at once when it can't.
/// An flock dies with its process, so a crash never leaves a stale lock.
public final class WatcherLock: @unchecked Sendable {
    public let url: URL
    private let fd: Int32

    private init(url: URL, fd: Int32) { self.url = url; self.fd = fd }

    deinit { release() }

    public static func file(in directory: URL = Settings.directory) -> URL { directory.appendingPathComponent("watcher.lock") }

    /// Takes the lock without waiting, or returns nil when another process holds it.
    public static func tryAcquire(in directory: URL = Settings.directory, role: String) -> WatcherLock? {
        let url = file(in: directory)
        let fd = open(url.path, O_RDWR | O_CREAT, 0o600)
        guard fd >= 0 else { return nil }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else { close(fd); return nil }
        ftruncate(fd, 0)
        let line = "\(getpid()) \(role)\n"
        _ = line.withCString { write(fd, $0, strlen($0)) }
        return WatcherLock(url: url, fd: fd)
    }

    private var released = false
    public func release() {
        guard !released else { return }
        released = true
        flock(fd, LOCK_UN)
        close(fd)
    }

    /// Who holds the lock right now (pid and role), or nil when nobody does.
    public static func holder(in directory: URL = Settings.directory) -> (pid: Int32, role: String)? {
        let url = file(in: directory)
        let fd = open(url.path, O_RDONLY)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        if flock(fd, LOCK_SH | LOCK_NB) == 0 { flock(fd, LOCK_UN); return nil }
        let parts = ((try? String(contentsOf: url, encoding: .utf8)) ?? "").split(separator: " ")
        guard let first = parts.first, let pid = Int32(first.trimmingCharacters(in: .whitespacesAndNewlines)) else { return (0, "unknown") }
        return (pid, parts.dropFirst().joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// The app asks a running agent to step aside by creating this file; the agent stops taking new files,
    /// releases the lock and exits. The app removes it once it holds the lock.
    public static func yieldFile(in directory: URL = Settings.directory) -> URL { directory.appendingPathComponent("agent.yield") }
}
