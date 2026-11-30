import Foundation
import CryptoKit
@testable import SiftCore

/// A throwaway folder with its own history and trash, so tests never touch real folders or the user's Trash.
final class Sandbox {
    let root: URL
    let data: URL
    let trash: URL
    let library: Library

    init(_ name: String = "w2") throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("sift-\(name)-\(UUID().uuidString)", isDirectory: true)
        data = root.appendingPathComponent(".data", isDirectory: true)
        trash = root.appendingPathComponent(".trash", isDirectory: true)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        library = Library(directory: data, trashDirectory: trash)
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    @discardableResult
    func file(_ path: String, _ text: String = "x", in base: URL? = nil) throws -> URL {
        let u = (base ?? root).appendingPathComponent(path)
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: u)
        return u
    }

    @discardableResult
    func folder(_ path: String, in base: URL? = nil) throws -> URL {
        let u = (base ?? root).appendingPathComponent(path, isDirectory: true)
        try FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path) }

    /// Visible top-level names (no .data/.trash).
    func names(_ path: String = "") -> Set<String> {
        let u = path.isEmpty ? root : root.appendingPathComponent(path)
        return Set(((try? FileManager.default.contentsOfDirectory(atPath: u.path)) ?? []).filter { !$0.hasPrefix(".") })
    }

    func setDates(_ u: URL, created: Date, modified: Date? = nil) throws {
        try FileManager.default.setAttributes([.creationDate: created, .modificationDate: modified ?? created], ofItemAtPath: u.path)
    }
}

/// Every file under a folder (hidden ones included): relative path → SHA-256 of its bytes, plus mode.
func treeDigest(_ folder: URL) -> [String: String] {
    var out: [String: String] = [:]
    let fm = FileManager.default
    guard let e = fm.enumerator(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: []) else { return out }
    let base = folder.standardizedFileURL.resolvingSymlinksInPath().path
    for case let u as URL in e {
        let rel = String(u.standardizedFileURL.resolvingSymlinksInPath().path.dropFirst(base.count))
        let attrs = (try? fm.attributesOfItem(atPath: u.path)) ?? [:]
        let mode = (attrs[.posixPermissions] as? Int).map { String($0, radix: 8) } ?? "?"
        if (try? u.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true { out[rel] = "dir \(mode)"; continue }
        let data = (try? Data(contentsOf: u)) ?? Data()
        out[rel] = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() + " \(mode)"
    }
    return out
}

let day: TimeInterval = 86_400
