import Foundation

/// Whether Sift is reading files right now (a scan). Better search prepares only when it is not, so it never
/// competes with reading.
public enum Reading {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var count = 0
    static func begin() { lock.lock(); count += 1; lock.unlock() }
    static func end() { lock.lock(); count -= 1; lock.unlock() }
    public static var isBusy: Bool { lock.lock(); defer { lock.unlock() }; return count > 0 }
}
