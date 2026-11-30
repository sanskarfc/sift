import Foundation

/// Downloads and runs a small local language model (llama.cpp + Qwen2.5 1.5B) entirely on this Mac.
/// Nothing is sent anywhere: the server listens on 127.0.0.1 only.
@MainActor
public final class LocalEngine: ObservableObject {
    public static let shared = LocalEngine()

    public enum State: Equatable {
        case notInstalled
        /// Not enough disk space: bytes needed, bytes free.
        case noSpace(needed: Int64, free: Int64)
        case downloading(Double)
        case paused(Double)
        case verifying
        case installed
        case starting
        case running
        case failed(String)
    }

    @Published public private(set) var state: State = .notInstalled
    @Published public private(set) var bytesDone: Int64 = 0
    @Published public private(set) var bytesTotal: Int64 = LocalEngine.downloadSize
    /// Seconds left at the current rate, when known.
    @Published public private(set) var eta: TimeInterval?

    public static let port = 8765
    public static let release = "b12858"
    static var runtimeURL: URL { URL(string: "https://github.com/ggml-org/llama.cpp/releases/download/\(release)/llama-\(release)-bin-macos-arm64.tar.gz")! }
    static let modelURL = URL(string: "https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf")!
    static let modelBytes: Int64 = 1_117_320_736
    public static let downloadSize: Int64 = modelBytes + 30_000_000

    var dir: URL { Settings.directory.appendingPathComponent("Engine", isDirectory: true) }
    var modelFile: URL { dir.appendingPathComponent("model.gguf") }
    var partialModel: URL { dir.appendingPathComponent("model.gguf.part") }
    var serverBinary: URL? {
        guard let e = FileManager.default.enumerator(at: dir.appendingPathComponent("runtime"), includingPropertiesForKeys: nil) else { return nil }
        for case let u as URL in e where u.lastPathComponent == "llama-server" { return u }
        return nil
    }

    private var process: Process?
    private var task: Task<Void, Never>?
    private var pauseRequested = false

    public var endpoint: URL { URL(string: "http://127.0.0.1:\(Self.port)/v1")! }

    init() { refresh() }

    func refresh() {
        let fm = FileManager.default
        if fm.fileExists(atPath: modelFile.path), serverBinary != nil { state = .installed; return }
        if let size = (try? fm.attributesOfItem(atPath: partialModel.path))?[.size] as? Int64, size > 0 {
            bytesDone = size; state = .paused(Double(size) / Double(Self.modelBytes)); return
        }
        state = .notInstalled
    }

    /// Free space on the volume holding Application Support.
    public var freeSpace: Int64 {
        let v = try? Settings.directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return v?.volumeAvailableCapacityForImportantUsage ?? .max
    }

    public func install() { start(resuming: false) }
    public func resume() { start(resuming: true) }

    public func pause() {
        guard case .downloading = state else { return }
        pauseRequested = true
    }

    public func cancel() {
        task?.cancel(); task = nil
        try? FileManager.default.removeItem(at: partialModel)
        bytesDone = 0; eta = nil
        state = .notInstalled
    }

    private func start(resuming: Bool) {
        let needed = Self.downloadSize - bytesDone
        if freeSpace < needed + 200_000_000 { state = .noSpace(needed: needed, free: freeSpace); return }
        pauseRequested = false
        task = Task { await self.run() }
    }

    private func run() async {
        do {
            let fm = FileManager.default
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            state = .downloading(Double(bytesDone) / Double(Self.modelBytes))
            if serverBinary == nil {
                let tar = dir.appendingPathComponent("runtime.tar.gz")
                let (tmp, _) = try await URLSession.shared.download(from: Self.runtimeURL)
                try? fm.removeItem(at: tar); try fm.moveItem(at: tmp, to: tar)
                let rt = dir.appendingPathComponent("runtime", isDirectory: true)
                try? fm.removeItem(at: rt)
                try fm.createDirectory(at: rt, withIntermediateDirectories: true)
                try Self.run("/usr/bin/tar", ["-xzf", tar.path, "-C", rt.path])
                try? Self.run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", rt.path])
                try? fm.removeItem(at: tar)
            }
            guard try await downloadModel() else { return }   // paused
            state = .verifying
            guard Self.isGGUF(partialModel), ((try? fm.attributesOfItem(atPath: partialModel.path))?[.size] as? Int64) == Self.modelBytes else {
                try? fm.removeItem(at: partialModel); bytesDone = 0
                state = .failed("The download did not finish."); return
            }
            try? fm.removeItem(at: modelFile)
            try fm.moveItem(at: partialModel, to: modelFile)
            eta = nil
            state = serverBinary == nil ? .failed("The runtime archive had no llama-server.") : .installed
        } catch is CancellationError {
        } catch {
            state = .failed("The download did not finish.")
        }
    }

    /// Streams the model into a .part file, resuming with a Range request. Returns false when paused.
    private func downloadModel() async throws -> Bool {
        let fm = FileManager.default
        if !fm.fileExists(atPath: partialModel.path) { fm.createFile(atPath: partialModel.path, contents: nil) }
        let existing = ((try? fm.attributesOfItem(atPath: partialModel.path))?[.size] as? Int64) ?? 0
        bytesDone = existing
        if existing >= Self.modelBytes { return true }
        var req = URLRequest(url: Self.modelURL)
        if existing > 0 { req.setValue("bytes=\(existing)-", forHTTPHeaderField: "Range") }
        let (bytes, response) = try await URLSession.shared.bytes(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let h = try FileHandle(forWritingTo: partialModel)
        defer { try? h.close() }
        if status == 206 { try h.seekToEnd() } else { try h.truncate(atOffset: 0); bytesDone = 0 }
        var buf = Data(); buf.reserveCapacity(1 << 20)
        var lastReport = Date(), lastBytes = bytesDone
        for try await b in bytes {
            buf.append(b)
            guard buf.count >= 1 << 20 else { continue }
            try h.write(contentsOf: buf); bytesDone += Int64(buf.count); buf.removeAll(keepingCapacity: true)
            let now = Date()
            if now.timeIntervalSince(lastReport) > 0.5 {
                let rate = Double(bytesDone - lastBytes) / now.timeIntervalSince(lastReport)
                eta = rate > 0 ? Double(Self.modelBytes - bytesDone) / rate : nil
                lastReport = now; lastBytes = bytesDone
                state = .downloading(Double(bytesDone) / Double(Self.modelBytes))
            }
            if pauseRequested || Task.isCancelled {
                state = .paused(Double(bytesDone) / Double(Self.modelBytes)); eta = nil
                return false
            }
        }
        try h.write(contentsOf: buf); bytesDone += Int64(buf.count)
        return true
    }

    static func isGGUF(_ u: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: u) else { return false }
        defer { try? h.close() }
        return (try? h.read(upToCount: 4)) == Data("GGUF".utf8)
    }

    public func start() async {
        guard process == nil, let bin = serverBinary else { return }
        state = .starting
        let p = Process()
        p.executableURL = bin
        p.arguments = ["-m", modelFile.path, "--host", "127.0.0.1", "--port", String(Self.port), "-c", "4096", "-ngl", "99"]
        p.currentDirectoryURL = bin.deletingLastPathComponent()
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { state = .failed(error.localizedDescription); return }
        process = p
        let refiner = LocalModelRefiner(endpoint: endpoint)
        for _ in 0..<60 {
            if await refiner.isReachable() { state = .running; return }
            try? await Task.sleep(for: .milliseconds(500))
        }
        state = .failed("The local model didn't start.")
    }

    public func stop() {
        process?.terminate()
        process = nil
        if case .running = state { state = .installed }
    }

    public func uninstall() {
        stop(); task?.cancel()
        try? FileManager.default.removeItem(at: dir)
        bytesDone = 0
        state = .notInstalled
    }

    static func run(_ path: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try p.run(); p.waitUntilExit()
        if p.terminationStatus != 0 { throw NSError(domain: "Sift", code: Int(p.terminationStatus), userInfo: [NSLocalizedDescriptionKey: "\(path) failed"]) }
    }
}
