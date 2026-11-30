import Foundation
import CoreServices
import CryptoKit

/// Notices files that land in watched folders and reports them once they stop changing.
public final class FolderWatcher: @unchecked Sendable {
    public typealias Handler = @Sendable ([URL]) -> Void

    private var stream: FSEventStreamRef?
    private let queue = DispatchQueue(label: "sift.watch")
    private var known: [String: Set<String>] = [:]
    private var pending: [String: (size: Int, seen: Date)] = [:]
    private var timer: DispatchSourceTimer?
    private let handler: Handler
    private var folders: [URL] = []
    /// Seconds a file must stay the same size before it counts as arrived.
    public var settle: TimeInterval = 1.5

    public init(handler: @escaping Handler) { self.handler = handler }

    deinit { stop() }

    public func watch(_ folders: [URL]) {
        queue.async { [self] in
            stopLocked()
            self.folders = folders
            let settings = Settings.load()
            for f in folders { known[f.path] = Self.paths(in: f, settings) }
            guard !folders.isEmpty else { return }
            var ctx = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
            let cb: FSEventStreamCallback = { _, info, _, _, _, _ in
                guard let info else { return }
                Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue().changed()
            }
            stream = FSEventStreamCreate(nil, cb, &ctx, folders.map(\.path) as CFArray,
                                         FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.5,
                                         FSEventStreamCreateFlags(kFSEventStreamCreateFlagNoDefer))
            if let s = stream { FSEventStreamSetDispatchQueue(s, queue); FSEventStreamStart(s) }
            let t = DispatchSource.makeTimerSource(queue: queue)
            t.schedule(deadline: .now() + 1, repeating: 0.75)
            t.setEventHandler { [weak self] in self?.tick() }
            t.resume()
            timer = t
        }
    }

    public func stop() { queue.sync { stopLocked() } }

    private func stopLocked() {
        if let s = stream { FSEventStreamStop(s); FSEventStreamInvalidate(s); FSEventStreamRelease(s) }
        stream = nil
        timer?.cancel(); timer = nil
        pending.removeAll()
    }

    /// Mark a path as already handled (e.g. Sift just moved something there).
    public func ignore(_ url: URL) {
        queue.async { [self] in
            for f in folders where url.path.hasPrefix(f.path + "/") { known[f.path, default: []].insert(url.path) }
        }
    }

    private func changed() {
        let settings = Settings.load()
        for f in folders {
            let now = Self.paths(in: f, settings)
            let before = known[f.path] ?? []
            for p in now.subtracting(before) where pending[p] == nil { pending[p] = (Self.size(p), Date()) }
            known[f.path] = before.intersection(now)
        }
    }

    static func paths(in folder: URL, _ settings: Settings) -> Set<String> {
        Set(Scanner.candidates(in: folder, settings: settings).map(\.path))
    }

    private func tick() {
        guard !pending.isEmpty else { return }
        var ready: [URL] = []
        for (p, v) in pending {
            let s = Self.size(p)
            if s < 0 { pending[p] = nil; continue }
            if s != v.size { pending[p] = (s, Date()); continue }
            if Date().timeIntervalSince(v.seen) >= settle {
                pending[p] = nil
                let u = URL(fileURLWithPath: p)
                for f in folders where p.hasPrefix(f.path + "/") { known[f.path, default: []].insert(p) }
                ready.append(u)
            }
        }
        let files = ready.filter { FileManager.default.fileExists(atPath: $0.path) }
        if !files.isEmpty { handler(files) }
    }

    static func names(in folder: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: folder.path))?.filter { !$0.hasPrefix(".") } ?? []
    }

    static func size(_ path: String) -> Int {
        guard let a = try? FileManager.default.attributesOfItem(atPath: path) else { return -1 }
        return (a[.size] as? Int) ?? 0
    }
}

/// Finds byte-identical files.
public enum Duplicates {
    public static func groups(_ urls: [URL]) -> [[URL]] {
        var bySize: [Int: [URL]] = [:]
        for u in urls {
            if let s = (try? u.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, s > 0 { bySize[s, default: []].append(u) }
        }
        var out: [[URL]] = []
        for (_, same) in bySize where same.count > 1 {
            var byHash: [String: [URL]] = [:]
            for u in same {
                guard let h = hash(u) else { continue }
                byHash[h, default: []].append(u)
            }
            out += byHash.values.filter { $0.count > 1 }.map { $0.sorted { $0.lastPathComponent.count < $1.lastPathComponent.count } }
        }
        return out
    }

    static func hash(_ u: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: u) else { return nil }
        defer { try? h.close() }
        var hasher = SHA256()
        while let chunk = try? h.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
