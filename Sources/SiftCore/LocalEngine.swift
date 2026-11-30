import Foundation

/// Downloads and runs a small local language model (llama.cpp + Qwen2.5 1.5B) entirely on this Mac.
/// Nothing is sent anywhere: the server listens on 127.0.0.1 only.
@MainActor
public final class LocalEngine: ObservableObject {
    public static let shared = LocalEngine()

    public enum State: Equatable {
        case notInstalled
        case downloading(Double)
        case installed
        case starting
        case running
        case failed(String)
    }

    @Published public private(set) var state: State = .notInstalled

    public static let port = 8765
    public static let release = "b12858"
    static var runtimeURL: URL { URL(string: "https://github.com/ggml-org/llama.cpp/releases/download/\(release)/llama-\(release)-bin-macos-arm64.tar.gz")! }
    static let modelURL = URL(string: "https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf")!
    public static let downloadSize: Int64 = 1_117_320_736 + 30_000_000

    var dir: URL { Settings.directory.appendingPathComponent("Engine", isDirectory: true) }
    var modelFile: URL { dir.appendingPathComponent("model.gguf") }
    var serverBinary: URL? {
        let fm = FileManager.default
        guard let e = fm.enumerator(at: dir.appendingPathComponent("runtime"), includingPropertiesForKeys: nil) else { return nil }
        for case let u as URL in e where u.lastPathComponent == "llama-server" { return u }
        return nil
    }

    private var process: Process?

    public var endpoint: URL { URL(string: "http://127.0.0.1:\(Self.port)/v1")! }

    init() {
        if FileManager.default.fileExists(atPath: modelFile.path), serverBinary != nil { state = .installed }
    }

    public func install() async {
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            state = .downloading(0)
            let runtimeTar = try await download(Self.runtimeURL, weight: 0.03, offset: 0)
            let rt = dir.appendingPathComponent("runtime", isDirectory: true)
            try? FileManager.default.removeItem(at: rt)
            try FileManager.default.createDirectory(at: rt, withIntermediateDirectories: true)
            try run("/usr/bin/tar", ["-xzf", runtimeTar.path, "-C", rt.path])
            // Downloaded binaries carry quarantine; clear it so they can launch.
            try? run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", rt.path])
            let model = try await download(Self.modelURL, weight: 0.97, offset: 0.03)
            try? FileManager.default.removeItem(at: modelFile)
            try FileManager.default.moveItem(at: model, to: modelFile)
            state = serverBinary == nil ? .failed("Runtime archive had no llama-server") : .installed
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    public func start() async {
        guard process == nil, let bin = serverBinary else { return }
        state = .starting
        let p = Process()
        p.executableURL = bin
        p.arguments = ["-m", modelFile.path, "--host", "127.0.0.1", "--port", String(Self.port), "-c", "4096", "-ngl", "99", "--log-disable"]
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
        state = .failed("The local model didn't start")
    }

    public func stop() {
        process?.terminate()
        process = nil
        if case .running = state { state = .installed }
    }

    public func uninstall() {
        stop()
        try? FileManager.default.removeItem(at: dir)
        state = .notInstalled
    }

    private func download(_ url: URL, weight: Double, offset: Double) async throws -> URL {
        let (bytes, response) = try await URLSession.shared.bytes(from: url)
        let total = Double(response.expectedContentLength)
        let tmp = dir.appendingPathComponent(UUID().uuidString)
        FileManager.default.createFile(atPath: tmp.path, contents: nil)
        let h = try FileHandle(forWritingTo: tmp)
        defer { try? h.close() }
        var buf = Data(); buf.reserveCapacity(1 << 20)
        var written = 0.0
        var lastReport = Date.distantPast
        for try await b in bytes {
            buf.append(b)
            if buf.count >= 1 << 20 {
                try h.write(contentsOf: buf); written += Double(buf.count); buf.removeAll(keepingCapacity: true)
                if total > 0, Date().timeIntervalSince(lastReport) > 0.2 {
                    state = .downloading(offset + weight * written / total); lastReport = Date()
                }
            }
        }
        try h.write(contentsOf: buf)
        return tmp
    }

    private func run(_ path: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        try p.run(); p.waitUntilExit()
        if p.terminationStatus != 0 { throw NSError(domain: "Sift", code: Int(p.terminationStatus), userInfo: [NSLocalizedDescriptionKey: "\(path) failed"]) }
    }
}
