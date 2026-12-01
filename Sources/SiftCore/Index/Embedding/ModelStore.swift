import Foundation

/// Downloadable models, kept in `<data dir>/Models/<name>` (never in the app or the repo).
public enum ModelStore {
    public enum Model: String, CaseIterable, Sendable { case gemma2 = "embeddinggemma2-v1" }

    public static var root: URL { Settings.directory.appendingPathComponent("Models", isDirectory: true) }
    public static func directory(_ m: Model) -> URL { root.appendingPathComponent(m.rawValue, isDirectory: true) }

    /// Downloaded and checked (the `verified` marker is written only after every file matched its fingerprint).
    public static func isInstalled(_ m: Model) -> Bool {
        let d = directory(m)
        return FileManager.default.fileExists(atPath: d.appendingPathComponent(".verified").path) && GemmaCoreML.isComplete(d)
    }
}
