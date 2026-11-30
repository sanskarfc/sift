import Foundation
import AppKit

public struct Move: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var from: URL
    public var to: URL
    public var category: String
    public var analysis: Analysis
    public var undone = false
    /// File identity, so a file the user moved since can still be found and put back.
    public var bookmark: Data?
    /// Set when the last restore hit a problem ("Missing", "In Trash").
    public var problem: String?
    public var toTrash = false
    /// What the change was. Nil means a move (older history).
    public var kind: MoveKind?
    /// When this move was put back; restored files are never auto-sorted again.
    public var undoneAt: Date?
}

public enum MoveKind: String, Codable, Sendable {
    /// Moved/renamed (files or folders).
    case move
    /// Copied: undo removes the copy.
    case copy
    /// Created by Sift (e.g. a receipt ZIP): undo moves it to the Trash.
    case create
}

public struct Batch: Codable, Hashable, Identifiable, Sendable {
    public enum Origin: String, Codable, Sendable { case manual, auto, finder, cli, duplicates, agent, shortcut, tidy, cleanup, bundle, cardImport }
    public var id = UUID()
    public var date = Date()
    public var origin: Origin
    public var moves: [Move]
    /// Folder the batch was sorted from ("Downloads"), for "Sorted 127 files from Downloads".
    public var sourceName: String { moves.first?.from.deletingLastPathComponent().lastPathComponent ?? "" }
    public var active: [Move] { moves.filter { !$0.undone } }
    public var isUndone: Bool { moves.allSatisfy(\.undone) }
    /// Category → count, for "Finance 82 · Travel 14".
    public var categoryCounts: [(String, Int)] {
        Dictionary(grouping: moves, by: \.category).map { ($0.key, $0.value.count) }.sorted { $0.1 > $1.1 }
    }
}

public enum SiftError: LocalizedError {
    case missing(URL), occupied(URL)
    public var errorDescription: String? {
        switch self {
        case .missing(let u): "\(u.lastPathComponent) is no longer where Sift left it."
        case .occupied(let u): "Something else is already at \(u.path)."
        }
    }
}

/// Applies proposals, remembers every move forever, and puts things back.
public actor Library {
    /// One instance per data directory (follows SIFT_DATA_DIR).
    public static var shared: Library { PerDirectory.instance(of: Library.self) { Library(directory: $0) } }

    private let store: SharedFile<[Batch]>
    /// Always current with what other Sift processes (app, CLI, MCP) wrote.
    private var batches: [Batch] {
        get { store.reloadIfChanged(); return store.value }
    }

    public init(directory: URL = Settings.directory) {
        store = SharedFile(directory.appendingPathComponent("history.json"), empty: [])
    }

    public func history() -> [Batch] { batches.sorted { $0.date > $1.date } }

    /// Run a change to history under the cross-process lock.
    private func mutate<R>(_ body: (inout [Batch]) -> R) -> R {
        store.update { b in body(&b) }
    }

    /// Move and rename the included proposals. Files that vanished since the scan are skipped.
    @discardableResult
    public func apply(_ proposals: [Proposal], settings: Settings, origin: Batch.Origin) -> (batch: Batch?, failures: [(Proposal, String)]) {
        let fm = FileManager.default
        var moves: [Move] = []
        var failures: [(Proposal, String)] = []
        var reserved = Set<String>()
        for p in proposals where p.included {
            guard fm.fileExists(atPath: p.source.path) else { failures.append((p, "File is gone")); continue }
            do {
                if p.goesToTrash {
                    var out: NSURL?
                    try fm.trashItem(at: p.source, resultingItemURL: &out)
                    if let t = out as URL? { moves.append(Move(from: p.source, to: t, category: "Trash", analysis: p.analysis, bookmark: Self.bookmark(t), toTrash: true)) }
                    continue
                }
                let folder = Scanner.destination(for: p, settings: settings)
                let name = Format.sanitize((p.newName as NSString).deletingPathExtension).isEmpty ? p.originalName : p.newName
                if folder.standardizedFileURL == p.source.deletingLastPathComponent().standardizedFileURL && name == p.originalName { continue }
                try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                let target = Namer.uniqueURL(for: name, in: folder, excluding: p.source, reserved: reserved)
                reserved.insert(target.path.lowercased())
                try fm.moveItem(at: p.source, to: target)
                if settings.addFinderTags, !p.category.isEmpty { Tags.add(p.category.components(separatedBy: "/").last!, to: target) }
                var a = p.analysis
                a.category = p.category   // where it was actually filed, after edits and rules
                moves.append(Move(from: p.source, to: target, category: p.category, analysis: a, bookmark: Self.bookmark(target)))
            } catch {
                failures.append((p, error.localizedDescription))
            }
        }
        guard !moves.isEmpty else { return (nil, failures) }
        let batch = Batch(origin: origin, moves: moves)
        mutate { $0.append(batch) }
        return (batch, failures)
    }

    /// Send extra copies to the Trash as one undoable batch.
    @discardableResult
    public func trash(_ urls: [URL]) -> Batch? {
        var moves: [Move] = []
        for u in urls {
            var out: NSURL?
            guard (try? FileManager.default.trashItem(at: u, resultingItemURL: &out)) != nil, let t = out as URL? else { continue }
            moves.append(Move(from: u, to: t, category: "Trash", analysis: Analysis(), bookmark: Self.bookmark(t), toTrash: true))
        }
        guard !moves.isEmpty else { return nil }
        let b = Batch(origin: .duplicates, moves: moves)
        mutate { $0.append(b) }
        return b
    }

    /// Put every file in a batch back under its old name. Returns problems, one per file that couldn't come back.
    @discardableResult
    public func undo(batch id: UUID) -> [String] {
        mutate { batches in
            guard let i = batches.firstIndex(where: { $0.id == id }) else { return [] }
            var errors: [String] = []
            for j in batches[i].moves.indices.reversed() where !batches[i].moves[j].undone {
                if let e = restore(&batches[i].moves[j]) { errors.append(e) }
            }
            return errors
        }
    }

    /// Put one file back.
    @discardableResult
    public func undo(move id: UUID) -> String? {
        mutate { batches in
            for i in batches.indices {
                if let j = batches[i].moves.firstIndex(where: { $0.id == id }) { return restore(&batches[i].moves[j]) }
            }
            return nil
        }
    }

    /// Re-apply an undone batch.
    @discardableResult
    public func redo(batch id: UUID) -> [String] {
        mutate { batches in redo(id, in: &batches) }
    }

    private func redo(_ id: UUID, in batches: inout [Batch]) -> [String] {
        guard let i = batches.firstIndex(where: { $0.id == id }) else { return [] }
        let fm = FileManager.default
        var errors: [String] = []
        for j in batches[i].moves.indices where batches[i].moves[j].undone {
            var m = batches[i].moves[j]
            guard fm.fileExists(atPath: m.from.path) else { errors.append(SiftError.missing(m.from).localizedDescription); continue }
            do {
                if m.toTrash {
                    var out: NSURL?
                    try fm.trashItem(at: m.from, resultingItemURL: &out)
                    if let t = out as URL? { m.to = t }
                } else {
                    try fm.createDirectory(at: m.to.deletingLastPathComponent(), withIntermediateDirectories: true)
                    let target = Namer.uniqueURL(for: m.to.lastPathComponent, in: m.to.deletingLastPathComponent(), excluding: m.from)
                    try fm.moveItem(at: m.from, to: target)
                    m.to = target
                    Tags.add(m.category.components(separatedBy: "/").last!, to: target)
                }
                m.bookmark = Self.bookmark(m.to)
                m.undone = false; m.problem = nil
                batches[i].moves[j] = m
            } catch { errors.append(error.localizedDescription) }
        }
        return errors
    }

    /// Paths the user put back. Auto-sort leaves these alone so Undo isn't immediately undone.
    public func restoredPaths() -> Set<String> {
        var out = Set<String>()
        for b in batches { for m in b.moves where m.undone { out.insert(m.from.standardizedFileURL.path) } }
        return out
    }

    public func lastBatch() -> Batch? { batches.last { !$0.isUndone } }
    public func lastUndone() -> Batch? { batches.last { $0.isUndone } }

    public func clear() { mutate { $0.removeAll() } }

    /// The move that produced a file at `url`, for "Why this name?".
    public func move(at url: URL) -> Move? {
        let path = url.standardizedFileURL.path
        for b in batches.reversed() {
            if let m = b.moves.last(where: { !$0.undone && $0.to.standardizedFileURL.path == path }) { return m }
        }
        return nil
    }

    private func restore(_ m: inout Move) -> String? {
        let fm = FileManager.default
        var current = m.to
        // The user may have moved or renamed it since: find it by identity.
        if !fm.fileExists(atPath: current.path), let bm = m.bookmark {
            var stale = false
            if let u = try? URL(resolvingBookmarkData: bm, options: [.withoutUI, .withoutMounting], relativeTo: nil, bookmarkDataIsStale: &stale), fm.fileExists(atPath: u.path) {
                current = u
            }
        }
        guard fm.fileExists(atPath: current.path) else {
            m.problem = "Missing"
            return SiftError.missing(m.to).localizedDescription
        }
        let folder = m.from.deletingLastPathComponent()
        var back = m.from
        if fm.fileExists(atPath: back.path) {
            let ext = m.from.pathExtension, stem = m.from.deletingPathExtension().lastPathComponent
            back = Namer.uniqueURL(for: ext.isEmpty ? "\(stem) (restored)" : "\(stem) (restored).\(ext)", in: folder)
        }
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            try fm.moveItem(at: current, to: back)
            if !m.toTrash { Tags.remove(m.category.components(separatedBy: "/").last!, from: back) }
            m.undone = true
            m.undoneAt = Date()
            m.problem = back == m.from ? nil : "Restored as \(back.lastPathComponent)"
            // Leave no empty folders Sift created behind.
            var dir = current.deletingLastPathComponent()
            while !m.toTrash, dir.standardizedFileURL.path.count > folder.standardizedFileURL.path.count,
                  (try? fm.contentsOfDirectory(atPath: dir.path).filter { $0 != ".DS_Store" }.isEmpty) == true {
                try? fm.removeItem(at: dir)
                dir.deleteLastPathComponent()
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    static func bookmark(_ u: URL) -> Data? { try? u.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) }


}

public enum Tags {
    public static func add(_ tag: String, to url: URL) {
        var tags = (try? url.resourceValues(forKeys: [.tagNamesKey]))?.tagNames ?? []
        guard !tags.contains(tag) else { return }
        tags.append(tag)
        try? (url as NSURL).setResourceValue(tags, forKey: .tagNamesKey)
    }

    public static func remove(_ tag: String, from url: URL) {
        var tags = (try? url.resourceValues(forKeys: [.tagNamesKey]))?.tagNames ?? []
        guard tags.contains(tag) else { return }
        tags.removeAll { $0 == tag }
        try? (url as NSURL).setResourceValue(tags, forKey: .tagNamesKey)
    }
}
