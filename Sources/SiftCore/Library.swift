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
    /// Where undo put a copy or a created file (in the Trash), so redo can bring it back.
    public var trashed: URL?

    public var effectiveKind: MoveKind { kind ?? .move }
}

/// One change Sift will make and remember: move or rename a file or folder, copy one, or record a file Sift created.
public struct FileOp: Sendable {
    public var kind: MoveKind
    public var from: URL
    /// Wanted destination; a free name is picked if it is taken (" 2", " 3"…).
    public var to: URL
    public var category: String
    public var analysis: Analysis

    public init(kind: MoveKind = .move, from: URL, to: URL, category: String = "", analysis: Analysis = Analysis()) {
        self.kind = kind; self.from = from; self.to = to; self.category = category; self.analysis = analysis
    }
    public static func move(_ from: URL, to: URL, category: String = "") -> FileOp { FileOp(kind: .move, from: from, to: to, category: category) }
    public static func copy(_ from: URL, to: URL, category: String = "") -> FileOp { FileOp(kind: .copy, from: from, to: to, category: category) }
}

extension Move {
    /// What happened, in a word, for history rows: "Created", "Copied", the folder it was filed in, or "Renamed".
    public var label: String {
        switch kind {
        case .create: "Created"
        case .copy: "Copied"
        default: category.isEmpty ? "Renamed" : category
        }
    }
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

    /// When set, "Trash" means this folder instead of the macOS Trash (tests and sandboxes).
    private let trashDirectory: URL?

    public init(directory: URL = Settings.directory, trashDirectory: URL? = nil) {
        store = SharedFile(directory.appendingPathComponent("history.json"), empty: [])
        self.trashDirectory = trashDirectory
    }

    /// Move to the Trash (or the test trash folder); returns where it went.
    private func trashItem(_ u: URL) throws -> URL? {
        if let dir = trashDirectory {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let t = Namer.uniqueURL(for: u.lastPathComponent, in: dir)
            try FileManager.default.moveItem(at: u, to: t)
            return t
        }
        var out: NSURL?
        try FileManager.default.trashItem(at: u, resultingItemURL: &out)
        return out as URL?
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
                    if let t = try trashItem(p.source) { moves.append(Move(from: p.source, to: t, category: "Trash", analysis: p.analysis, bookmark: Self.bookmark(t), toTrash: true)) }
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
    public func trash(_ urls: [URL], origin: Batch.Origin = .duplicates) -> Batch? {
        var moves: [Move] = []
        for u in urls {
            guard let t = (try? trashItem(u)) ?? nil else { continue }
            moves.append(Move(from: u, to: t, category: "Trash", analysis: Analysis(), bookmark: Self.bookmark(t), toTrash: true))
        }
        guard !moves.isEmpty else { return nil }
        let b = Batch(origin: origin, moves: moves)
        mutate { $0.append(b) }
        return b
    }

    /// Move (files or whole folders), copy, or record created files as one undoable batch.
    /// Folders move as a unit: their contents, names and dates are never touched.
    @discardableResult
    public func perform(_ ops: [FileOp], origin: Batch.Origin) -> (batch: Batch?, failures: [(FileOp, String)]) {
        let fm = FileManager.default
        var moves: [Move] = []
        var failures: [(FileOp, String)] = []
        var reserved = Set<String>()
        for op in ops {
            do {
                switch op.kind {
                case .move, .copy:
                    guard fm.fileExists(atPath: op.from.path) else { failures.append((op, "File is gone")); continue }
                    let folder = op.to.deletingLastPathComponent()
                    if op.kind == .move, op.to.standardizedFileURL == op.from.standardizedFileURL { continue }
                    // Never move a folder into itself.
                    if op.kind == .move, folder.standardizedFileURL.path.hasPrefix(op.from.standardizedFileURL.path + "/") {
                        failures.append((op, "Can't move a folder into itself")); continue
                    }
                    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                    let target = Namer.uniqueURL(for: op.to.lastPathComponent, in: folder, excluding: op.kind == .move ? op.from : nil, reserved: reserved)
                    reserved.insert(target.path.lowercased())
                    if op.kind == .move { try fm.moveItem(at: op.from, to: target) } else { try fm.copyItem(at: op.from, to: target) }
                    moves.append(Move(from: op.from, to: target, category: op.category, analysis: op.analysis, bookmark: Self.bookmark(target), kind: op.kind))
                case .create:
                    guard fm.fileExists(atPath: op.to.path) else { failures.append((op, "Nothing was created")); continue }
                    moves.append(Move(from: op.to, to: op.to, category: op.category, analysis: op.analysis, bookmark: Self.bookmark(op.to), kind: .create))
                }
            } catch {
                failures.append((op, error.localizedDescription))
            }
        }
        guard !moves.isEmpty else { return (nil, failures) }
        let batch = Batch(origin: origin, moves: moves)
        mutate { $0.append(batch) }
        return (batch, failures)
    }

    /// Write a new file (a receipt ZIP, a summary) at a free name in `folder` and remember it, so Undo trashes it.
    public func create(named name: String, in folder: URL, category: String = "", origin: Batch.Origin,
                       write: (URL) throws -> Void) throws -> (batch: Batch, url: URL) {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let target = Namer.uniqueURL(for: name, in: folder)
        do { try write(target) } catch { try? fm.removeItem(at: target); throw error }
        let (batch, failures) = perform([FileOp(kind: .create, from: target, to: target, category: category)], origin: origin)
        guard let batch else { throw AgentError("not_created", failures.first?.1 ?? "Sift couldn't create \(name).") }
        return (batch, batch.moves[0].to)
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
            if m.effectiveKind != .move {
                if let e = redoCopyOrCreate(&m) { errors.append(e) } else { batches[i].moves[j] = m }
                continue
            }
            guard fm.fileExists(atPath: m.from.path) else { errors.append(SiftError.missing(m.from).localizedDescription); continue }
            do {
                if m.toTrash {
                    if let t = try trashItem(m.from) { m.to = t }
                } else {
                    try fm.createDirectory(at: m.to.deletingLastPathComponent(), withIntermediateDirectories: true)
                    let target = Namer.uniqueURL(for: m.to.lastPathComponent, in: m.to.deletingLastPathComponent(), excluding: m.from)
                    try fm.moveItem(at: m.from, to: target)
                    m.to = target
                    if let tag = m.category.components(separatedBy: "/").last, !tag.isEmpty, !Self.isFolder(target) { Tags.add(tag, to: target) }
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
        for b in batches { for m in b.moves where m.undone && m.effectiveKind == .move { out.insert(m.from.standardizedFileURL.path) } }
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
        if m.effectiveKind != .move { return trashCopyOrCreate(&m) }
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
            if !m.toTrash, let tag = m.category.components(separatedBy: "/").last, !tag.isEmpty { Tags.remove(tag, from: back) }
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

    /// Undo a copy or a created file: it goes to the Trash (Sift never deletes).
    private func trashCopyOrCreate(_ m: inout Move) -> String? {
        let fm = FileManager.default
        var current = m.to
        if !fm.fileExists(atPath: current.path), let bm = m.bookmark {
            var stale = false
            if let u = try? URL(resolvingBookmarkData: bm, options: [.withoutUI, .withoutMounting], relativeTo: nil, bookmarkDataIsStale: &stale), fm.fileExists(atPath: u.path) { current = u }
        }
        guard fm.fileExists(atPath: current.path) else { m.problem = "Missing"; return SiftError.missing(m.to).localizedDescription }
        do {
            m.trashed = try trashItem(current)
            m.undone = true; m.undoneAt = Date(); m.problem = nil
            return nil
        } catch { return error.localizedDescription }
    }

    /// Redo a copy (bring it back from the Trash, or copy again) or a created file (back from the Trash).
    private func redoCopyOrCreate(_ m: inout Move) -> String? {
        let fm = FileManager.default
        let folder = m.to.deletingLastPathComponent()
        do {
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            let target = Namer.uniqueURL(for: m.to.lastPathComponent, in: folder)
            if let t = m.trashed, fm.fileExists(atPath: t.path) {
                try fm.moveItem(at: t, to: target)
            } else if m.effectiveKind == .copy, fm.fileExists(atPath: m.from.path) {
                try fm.copyItem(at: m.from, to: target)
            } else {
                return SiftError.missing(m.trashed ?? m.to).localizedDescription
            }
            if m.effectiveKind == .create { m.from = target }
            m.to = target; m.trashed = nil
            m.bookmark = Self.bookmark(target)
            m.undone = false; m.problem = nil
            return nil
        } catch { return error.localizedDescription }
    }

    static func isFolder(_ u: URL) -> Bool {
        var d: ObjCBool = false
        return FileManager.default.fileExists(atPath: u.path, isDirectory: &d) && d.boolValue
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
