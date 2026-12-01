import AppleArchive
import CryptoKit
import Foundation
import System

/// Downloadable models, kept in `<data dir>/Models/<name>` (never in the app or the repo).
///
/// Each model is one release asset whose URL, byte count and SHA-256 are compiled into Sift: a new model arrives only
/// with a new app version, and Sift never checks for updates. The download resumes (HTTP Range into a `.part` file),
/// is verified before anything is unpacked, and the unpacked folder is used only once a `.verified` marker exists.
public enum ModelStore {
    public enum Model: String, CaseIterable, Sendable { case gemma2 = "embeddinggemma2-v1" }

    public struct Asset: Sendable, Equatable {
        public var url: URL
        public var bytes: Int64
        public var sha256: String
        /// Size once unpacked.
        public var unpackedBytes: Int64
    }

    /// Pinned. Built by `scripts/make-model-asset`; published as a release asset under the tag `model-embeddinggemma2-v1`.
    public static let pinned: [Model: Asset] = [
        .gemma2: Asset(url: URL(string: "https://github.com/sanskarfc/sift/releases/download/model-embeddinggemma2-v1/embeddinggemma2-v1.aar")!,
                       bytes: 425_327_934, sha256: "d40fbdd082b5a4f69e238b2ac7474b6df726a4d4bfaf6b3de89160ecedf21268",
                       unpackedBytes: 584_839_168),
    ]

    /// The asset to fetch. `SIFT_MODEL_URL` replaces the URL only (tests and offline installs from a local copy); the
    /// byte count and fingerprint stay pinned, so it cannot change what gets installed.
    public static func asset(_ m: Model) -> Asset {
        var a = pinned[m]!
        if let s = ProcessInfo.processInfo.environment["SIFT_MODEL_URL"], let u = URL(string: s) { a.url = u }
        return a
    }

    public static var root: URL { Settings.directory.appendingPathComponent("Models", isDirectory: true) }
    public static func directory(_ m: Model) -> URL { root.appendingPathComponent(m.rawValue, isDirectory: true) }
    static func partial(_ m: Model) -> URL { root.appendingPathComponent(m.rawValue + ".aar.part") }
    static func marker(_ m: Model) -> URL { directory(m).appendingPathComponent(".verified") }

    /// Downloaded, checked and unpacked. The marker holds the fingerprint it was checked against.
    public static func isInstalled(_ m: Model) -> Bool {
        FileManager.default.fileExists(atPath: marker(m).path) && GemmaCoreML.isComplete(directory(m))
    }

    /// The fingerprint of the installed copy, when installed.
    public static func installedSHA(_ m: Model) -> String? {
        guard isInstalled(m) else { return nil }
        return (try? String(contentsOf: marker(m), encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Installed, but from an older pinned asset than this build carries.
    public static func hasUpdate(_ m: Model) -> Bool {
        guard let sha = installedSHA(m) else { return false }
        return sha != pinned[m]!.sha256
    }

    /// Bytes of the `.part` file so far.
    public static func partialBytes(_ m: Model) -> Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: partial(m).path))?[.size] as? NSNumber)?.int64Value ?? 0
    }

    /// Bytes the installed model takes on disk.
    public static func installedBytes(_ m: Model) -> Int64 {
        guard let e = FileManager.default.enumerator(at: directory(m), includingPropertiesForKeys: [.totalFileAllocatedSizeKey]) else { return 0 }
        var n: Int64 = 0
        for case let u as URL in e { n += Int64((try? u.resourceValues(forKeys: [.totalFileAllocatedSizeKey]))?.totalFileAllocatedSize ?? 0) }
        return n
    }

    /// Space a download needs from here: the rest of the archive, the unpacked folder, and room for the vectors.
    public static func neededBytes(_ m: Model) -> Int64 {
        let a = asset(m)
        return (a.bytes - partialBytes(m)) + a.unpackedBytes + 200_000_000
    }

    public static var freeBytes: Int64 {
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let v = try? root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return v?.volumeAvailableCapacityForImportantUsage ?? .max
    }

    public enum Failure: Error, Equatable, Sendable {
        /// The connection dropped or there is none; the bytes so far are kept.
        case offline
        /// The download did not finish (server error, disk error); the bytes so far are kept.
        case incomplete(String)
        /// The finished download did not match the pinned fingerprint; it was deleted.
        case mismatch
        case noSpace(needed: Int64, free: Int64)
        case cancelled
    }

    /// The single network request Sift makes for a model: no cookies, no credentials, no cache, a plain User-Agent.
    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpCookieAcceptPolicy = .never
        c.httpShouldSetCookies = false
        c.urlCredentialStorage = nil
        c.urlCache = nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpAdditionalHeaders = ["User-Agent": "Sift/\(Sift.version)"]
        c.timeoutIntervalForRequest = 60
        return URLSession(configuration: c)
    }()

    /// Download (resuming), verify and unpack. `progress(done, total)` while downloading; `verifying()` once all
    /// bytes are in. Cancelling the task keeps the `.part` file (that is Pause). Throws `Failure`.
    public static func install(_ m: Model, asset override: Asset? = nil, progress: @escaping @Sendable (Int64, Int64) -> Void = { _, _ in },
                               verifying: @escaping @Sendable () -> Void = {}) async throws {
        let a = override ?? asset(m)
        let fm = FileManager.default
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let need = (a.bytes - partialBytes(m)) + a.unpackedBytes, free = freeBytes
        guard free >= need else { throw Failure.noSpace(needed: need, free: free) }
        let part = partial(m)
        if !fm.fileExists(atPath: part.path) { fm.createFile(atPath: part.path, contents: nil, attributes: [.posixPermissions: 0o600]) }
        var have = partialBytes(m)
        if have > a.bytes { try? fm.removeItem(at: part); fm.createFile(atPath: part.path, contents: nil); have = 0 }
        if have < a.bytes {
            var req = URLRequest(url: a.url)
            if have > 0 { req.setValue("bytes=\(have)-", forHTTPHeaderField: "Range") }
            let bytes: URLSession.AsyncBytes, response: URLResponse
            do { (bytes, response) = try await session.bytes(for: req) } catch { throw classify(error) }
            if let h = response as? HTTPURLResponse {
                if h.statusCode == 200 && have > 0 { have = 0; try? FileHandle(forWritingTo: part).truncate(atOffset: 0) }
                else if h.statusCode == 416 { have = a.bytes }
                else if !(200...299).contains(h.statusCode) { throw Failure.incomplete("HTTP \(h.statusCode)") }
            } else if have > 0 {
                // file:// (tests): no ranges; start over.
                have = 0; try? FileHandle(forWritingTo: part).truncate(atOffset: 0)
            }
            if have < a.bytes {
                guard let out = try? FileHandle(forWritingTo: part) else { throw Failure.incomplete("cannot write \(part.path)") }
                defer { try? out.close() }
                try out.seek(toOffset: UInt64(have))
                var buf = [UInt8](); buf.reserveCapacity(1 << 20)
                var last = Date.distantPast
                do {
                    for try await b in bytes {
                        buf.append(b)
                        if buf.count >= 1 << 20 {
                            try out.write(contentsOf: buf); have += Int64(buf.count); buf.removeAll(keepingCapacity: true)
                            if Task.isCancelled { throw Failure.cancelled }
                            if have > a.bytes { break }
                            if Date().timeIntervalSince(last) > 0.25 { progress(have, a.bytes); last = Date() }
                        }
                    }
                    if !buf.isEmpty { try out.write(contentsOf: buf); have += Int64(buf.count) }
                } catch let f as Failure { if !buf.isEmpty { try? out.write(contentsOf: buf) }; throw f }
                catch { if !buf.isEmpty { try? out.write(contentsOf: buf) }; throw classify(error) }
                progress(have, a.bytes)
            }
        }
        guard partialBytes(m) == a.bytes else {
            if partialBytes(m) > a.bytes { try? fm.removeItem(at: part); throw Failure.mismatch }
            throw Failure.incomplete("\(partialBytes(m)) of \(a.bytes) bytes")
        }
        verifying()
        guard try sha256(of: part) == a.sha256 else { try? fm.removeItem(at: part); throw Failure.mismatch }
        try unpack(m, archive: part, sha: a.sha256)
        try? fm.removeItem(at: part)
    }

    static func classify(_ e: Error) -> Failure {
        if let f = e as? Failure { return f }
        if e is CancellationError { return .cancelled }
        if let u = e as? URLError {
            switch u.code {
            case .cancelled: return .cancelled
            case .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
                 .dataNotAllowed, .internationalRoamingOff: return .offline
            default: return .incomplete(u.localizedDescription)
            }
        }
        return .incomplete("\(e)")
    }

    static func sha256(of url: URL) throws -> String {
        let h = try FileHandle(forReadingFrom: url)
        defer { try? h.close() }
        var hasher = SHA256()
        while let d = try h.read(upToCount: 4 << 20), !d.isEmpty { hasher.update(data: d) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Unpack a verified archive into a staging folder, check it, then move it into place and write the marker.
    static func unpack(_ m: Model, archive: URL, sha: String) throws {
        let fm = FileManager.default
        let staging = root.appendingPathComponent(".staging-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }
        try extractArchive(archive, to: staging)
        let unpacked = staging.appendingPathComponent(m.rawValue, isDirectory: true)
        guard GemmaCoreML.isComplete(unpacked) else { throw Failure.incomplete("the archive is missing files") }
        let dest = directory(m)
        try? fm.removeItem(at: dest)
        try fm.moveItem(at: unpacked, to: dest)
        try sha.write(to: marker(m), atomically: true, encoding: .utf8)
    }

    /// Unpack an Apple Archive. Every stream is closed before returning: the extractor writes on its own threads and
    /// files are complete only once it is closed.
    static func extractArchive(_ archive: URL, to dest: URL) throws {
        guard let file = ArchiveByteStream.fileStream(path: FilePath(archive.path), mode: .readOnly, options: [], permissions: FilePermissions(rawValue: 0o644)) else {
            throw Failure.incomplete("cannot open the archive")
        }
        defer { try? file.close() }
        guard let decompress = ArchiveByteStream.decompressionStream(readingFrom: file) else { throw Failure.incomplete("cannot decompress") }
        defer { try? decompress.close() }
        guard let decode = ArchiveStream.decodeStream(readingFrom: decompress) else { throw Failure.incomplete("cannot decode") }
        defer { try? decode.close() }
        guard let extract = ArchiveStream.extractStream(extractingTo: FilePath(dest.path), flags: [.ignoreOperationNotPermitted]) else {
            throw Failure.incomplete("cannot extract")
        }
        do {
            // The archive's fingerprint was checked first, so its contents are the pinned ones.
            _ = try ArchiveStream.process(readingFrom: decode, writingTo: extract)
            try extract.close()
        } catch { try? extract.close(); throw Failure.incomplete("cannot unpack: \(error)") }
    }

    /// Delete the model, any partial download and staging folders. Bytes freed on disk.
    @discardableResult
    public static func remove(_ m: Model) -> Int64 {
        let freed = installedBytes(m) + partialBytes(m)
        let fm = FileManager.default
        try? fm.removeItem(at: directory(m))
        try? fm.removeItem(at: partial(m))
        for u in (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [] where u.lastPathComponent.hasPrefix(".staging-") {
            try? fm.removeItem(at: u)
        }
        return freed
    }
}
