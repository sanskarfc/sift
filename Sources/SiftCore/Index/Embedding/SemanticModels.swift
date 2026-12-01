import Foundation

/// Loaded meaning models by id. Better search loads on first use and unloads after five minutes idle, so it costs no
/// memory while Sift sits in the menu bar. A model that is not installed or fails to load gives nil (callers fall
/// back to Apple's set).
enum SemanticModels {
    static let idleUnload: TimeInterval = 300
    private static let lock = NSLock()
    nonisolated(unsafe) private static var loaded: [String: TextEmbedder] = [:]
    nonisolated(unsafe) private static var lastUse: [String: Date] = [:]
    nonisolated(unsafe) private static var failed: Set<String> = []
    nonisolated(unsafe) private static var timer: DispatchSourceTimer?

    static func embedder(_ id: String) -> TextEmbedder? {
        if id == AppleEmbedder.modelID { return AppleEmbedder.shared }
        lock.lock()
        lastUse[id] = Date()
        if let e = loaded[id] { lock.unlock(); return e }
        if failed.contains(id) { lock.unlock(); return nil }
        lock.unlock()
        guard let e = load(id) else { lock.lock(); failed.insert(id); lock.unlock(); return nil }
        lock.lock()
        loaded[id] = e
        scheduleUnload()
        lock.unlock()
        return e
    }

    /// Forget loaded models and past failures (after a download, a removal, or in tests).
    static func reset() {
        lock.lock(); loaded = [:]; failed = []; lock.unlock()
    }

    private static func load(_ id: String) -> TextEmbedder? {
        guard id.hasPrefix(Gemma2Embedder.family + "-"), let dim = Int(id.dropFirst(Gemma2Embedder.family.count + 1)),
              ModelStore.isInstalled(.gemma2) else { return nil }
        guard let runner = try? GemmaCoreML(directory: ModelStore.directory(.gemma2)) else { return nil }
        return Gemma2Embedder(runner: runner, dimension: dim)
    }

    /// Called with the lock held.
    private static func scheduleUnload() {
        guard timer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
        t.schedule(deadline: .now() + 60, repeating: 60)
        t.setEventHandler {
            lock.lock(); defer { lock.unlock() }
            let now = Date()
            for (id, when) in lastUse where now.timeIntervalSince(when) > idleUnload { loaded[id] = nil }
            if loaded.isEmpty { timer?.cancel(); timer = nil }
        }
        timer = t
        t.resume()
    }
}
