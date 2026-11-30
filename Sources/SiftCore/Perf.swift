import Foundation
import os

/// Stage timing for `sift bench` and Instruments. Off by default: when disabled, `measure` costs one branch.
/// Every stage is also an os_signpost interval (subsystem "app.sift", category "pipeline") for Instruments.
public enum Perf {
    nonisolated(unsafe) public static var enabled = ProcessInfo.processInfo.environment["SIFT_PERF"] != nil
    static let signposter = OSSignposter(subsystem: "app.sift", category: "pipeline")

    /// Per-file stage times, attached to the task reading the file.
    public final class FileTimes: @unchecked Sendable {
        private let lock = NSLock()
        private var stages: [String: Double] = [:]
        public init() {}
        func add(_ stage: String, _ ms: Double) { lock.lock(); stages[stage, default: 0] += ms; lock.unlock() }
        public var snapshot: [String: Double] { lock.lock(); defer { lock.unlock() }; return stages }
    }

    @TaskLocal public static var file: FileTimes?

    /// Called with each file's stage times when `Scanner.propose` finishes (bench collector).
    nonisolated(unsafe) public static var onFile: (@Sendable (URL, [String: Double]) -> Void)?

    @inline(__always) static func now() -> UInt64 { DispatchTime.now().uptimeNanoseconds }

    @inline(__always)
    public static func measure<T>(_ stage: StaticString, _ body: () throws -> T) rethrows -> T {
        guard enabled else { return try body() }
        let id = signposter.makeSignpostID()
        let state = signposter.beginInterval(stage, id: id)
        let t0 = now()
        defer {
            file?.add("\(stage)", Double(now() - t0) / 1e6)
            signposter.endInterval(stage, state)
        }
        return try body()
    }

    public static func measure<T>(_ stage: StaticString, _ body: () async throws -> T) async rethrows -> T {
        guard enabled else { return try await body() }
        let id = signposter.makeSignpostID()
        let state = signposter.beginInterval(stage, id: id)
        let t0 = now()
        defer {
            file?.add("\(stage)", Double(now() - t0) / 1e6)
            signposter.endInterval(stage, state)
        }
        return try await body()
    }
}

extension Perf {
    /// Milliseconds since this process started (kernel start time), for launch measurements.
    public static func msSinceProcessStart() -> Double {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return 0 }
        let start = info.kp_proc.p_un.__p_starttime
        var now = timeval()
        gettimeofday(&now, nil)
        return Double(now.tv_sec - start.tv_sec) * 1000 + Double(now.tv_usec - start.tv_usec) / 1000
    }
}
