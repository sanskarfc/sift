import Foundation

/// A JSON file shared by the app, the CLI and the MCP server. Reads reload when another process wrote it;
/// read-modify-write runs under an advisory lock so concurrent writers don't drop each other's changes.
final class SharedFile<T: Codable>: @unchecked Sendable {
    let url: URL
    private let lockURL: URL
    private var stamp: Date?
    private(set) var value: T
    private let empty: T

    init(_ url: URL, empty: T) {
        self.url = url
        self.lockURL = url.appendingPathExtension("lock")
        self.empty = empty
        self.value = empty
        reloadIfChanged(force: true)
    }

    private func modified() -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    /// Pick up another process's writes.
    func reloadIfChanged(force: Bool = false) {
        let m = modified()
        guard force || m != stamp else { return }
        value = (try? JSONDecoder().decode(T.self, from: Data(contentsOf: url))) ?? empty
        stamp = m
    }

    /// Reload, change, save — atomically with respect to other Sift processes.
    @discardableResult
    func update<R>(_ change: (inout T) throws -> R) rethrows -> R {
        let fd = open(lockURL.path, O_CREAT | O_RDWR, 0o644)
        if fd >= 0 { flock(fd, LOCK_EX) }
        defer { if fd >= 0 { flock(fd, LOCK_UN); close(fd) } }
        reloadIfChanged()
        let r = try change(&value)
        if let data = try? JSONEncoder().encode(value) {
            try? data.write(to: url, options: .atomic)
            stamp = modified()
        }
        return r
    }
}

/// Shared actors keyed by data directory, so tests and agents that set SIFT_DATA_DIR never touch the user's data.
enum PerDirectory {
    nonisolated(unsafe) private static var cache: [String: AnyObject] = [:]
    private static let lock = NSLock()

    static func instance<T: AnyObject>(of: T.Type, make: (URL) -> T) -> T {
        let dir = Settings.directory
        let key = "\(T.self)|\(dir.path)"
        lock.lock(); defer { lock.unlock() }
        if let o = cache[key] as? T { return o }
        let o = make(dir)
        cache[key] = o
        return o
    }
}
