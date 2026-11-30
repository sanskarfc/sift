import Foundation
import NaturalLanguage
import Accelerate

public struct IndexedFile: Codable, Hashable, Identifiable, Sendable {
    public var id: String { path }
    public var path: String
    public var originalName: String
    public var analysis: Analysis
    /// The first 4000 characters of the file's text (the full text lives in the index's passages).
    public var text: String
    public var vector: [Float]?
    public var added = Date()
    /// "sorted" (Sift filed it) or "seen" (Sift read it in a scan or crawl). Nil in old indexes means sorted.
    public var state: String?
    public var url: URL { URL(fileURLWithPath: path) }
    /// True when Sift filed this file; false when it was only read.
    public var isSorted: Bool { state != IndexState.seen.rawValue }
}

enum IndexState: String { case sorted, seen }

public struct SearchHit: Identifiable, Sendable {
    public var id: String { file.path }
    public var file: IndexedFile
    public var score: Double
    public var snippet: String
    /// Share of query words found in the file (0–1).
    public var keywordScore: Double = 0
    /// Meaning similarity (0–1).
    public var semanticScore: Double = 0
    /// The passage that matched best (page and line boxes), when the match is in the text.
    public var passage: Passage?
    /// True when the match is by meaning only (no query word appears): show under "Related".
    public var isRelated: Bool { keywordScore == 0 }
}

/// What the index holds, for Settings → Privacy and `sift index`.
public struct IndexStatus: Codable, Sendable {
    public var files: Int
    public var sorted: Int
    public var seen: Int
    public var passages: Int
    public var bytes: Int
    public var path: String
    /// Folder → number of files indexed directly inside it.
    public var folders: [String: Int]
    public var excluded: [String]
}

/// On-device search over everything Sift has read: SQLite + FTS5 for words, sentence vectors for meaning.
/// Stored in `index.sqlite` (mode 0600) in the data directory; `index.json` from 0.1 is migrated on first open.
public actor SearchIndex {
    /// One instance per data directory (follows SIFT_DATA_DIR).
    public static var shared: SearchIndex { PerDirectory.instance(of: SearchIndex.self) { SearchIndex(directory: safeDirectory($0)) } }

    /// Tests that forget SIFT_DATA_DIR must never write the user's real index: use a throwaway folder instead.
    static func safeDirectory(_ d: URL) -> URL {
        guard ProcessInfo.processInfo.environment["SIFT_DATA_DIR"] == nil, NSClassFromString("XCTestCase") != nil else { return d }
        let t = FileManager.default.temporaryDirectory.appendingPathComponent("sift-test-index-\(getpid())", isDirectory: true)
        try? FileManager.default.createDirectory(at: t, withIntermediateDirectories: true)
        return t
    }

    public let fileURL: URL
    let directory: URL
    private var db: SQLiteDB?
    private var cache = VectorCache()
    private var cacheVersion: Int64 = -1
    private var excludedCache: [String]?

    public init(directory: URL = Settings.directory) {
        self.directory = directory
        fileURL = directory.appendingPathComponent("index.sqlite")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        db = Self.open(fileURL)
        if let db { Self.migrateJSON(into: db, directory: directory) }
    }

    /// The path a file is stored under. `standardizedFileURL` drops a leading /private only while the file
    /// exists, so the same file got two spellings (/private/var/… once it was moved away, /var/… before) and
    /// undo could not find the row it had to move back. Stripping the firmlinked prefixes doesn't depend on the disk.
    static func storedPath(_ url: URL) -> String {
        let p = url.standardizedFileURL.path
        for prefix in ["/private/var/", "/private/tmp/", "/private/etc/"] where p.hasPrefix(prefix) { return String(p.dropFirst(8)) }
        return p
    }

    // MARK: Schema

    static let schemaVersion: Int64 = 1

    static func open(_ url: URL) -> SQLiteDB? {
        let path = url.path
        // Create the file private before SQLite touches it; the WAL and shared-memory files inherit its mode.
        let fd = Darwin.open(path, O_CREAT | O_RDWR, 0o600)
        if fd >= 0 { close(fd) }
        chmod(path, 0o600)
        guard let db = try? SQLiteDB(path: path) else { return nil }
        do {
            try db.exec("PRAGMA journal_mode=WAL; PRAGMA foreign_keys=ON; PRAGMA secure_delete=ON; PRAGMA synchronous=NORMAL")
            if try db.scalar("PRAGMA user_version") < schemaVersion {
                try db.exec("""
                CREATE TABLE IF NOT EXISTS files(
                  id INTEGER PRIMARY KEY, path TEXT NOT NULL UNIQUE, folder TEXT NOT NULL, original_name TEXT NOT NULL,
                  size INTEGER NOT NULL DEFAULT 0, mtime REAL NOT NULL DEFAULT 0, state TEXT NOT NULL DEFAULT 'seen',
                  added REAL NOT NULL, kind TEXT, category TEXT, who TEXT, amount TEXT, date REAL,
                  labels TEXT NOT NULL DEFAULT '', text TEXT NOT NULL DEFAULT '', analysis BLOB NOT NULL, vector BLOB, feature BLOB);
                CREATE INDEX IF NOT EXISTS files_folder ON files(folder);
                CREATE INDEX IF NOT EXISTS files_kind ON files(kind);
                CREATE TABLE IF NOT EXISTS chunks(
                  id INTEGER PRIMARY KEY, file_id INTEGER NOT NULL REFERENCES files(id) ON DELETE CASCADE,
                  ord INTEGER NOT NULL, page INTEGER NOT NULL, t0 REAL, t1 REAL, text TEXT NOT NULL, lines BLOB, vector BLOB);
                CREATE INDEX IF NOT EXISTS chunks_file ON chunks(file_id, ord);
                CREATE VIRTUAL TABLE IF NOT EXISTS chunks_fts USING fts5(text, tokenize='porter unicode61 remove_diacritics 2');
                CREATE TRIGGER IF NOT EXISTS chunks_ai AFTER INSERT ON chunks BEGIN INSERT INTO chunks_fts(rowid, text) VALUES (new.id, new.text); END;
                CREATE TRIGGER IF NOT EXISTS chunks_ad AFTER DELETE ON chunks BEGIN DELETE FROM chunks_fts WHERE rowid = old.id; END;
                CREATE TABLE IF NOT EXISTS excluded(folder TEXT PRIMARY KEY);
                CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT);
                PRAGMA user_version = \(schemaVersion);
                """)
            }
        } catch { return nil }
        for suffix in ["-wal", "-shm"] { chmod(path + suffix, 0o600) }
        return db
    }

    /// 0.1 kept the index in `index.json`. Import it once, then keep the old file as `index.json.migrated`
    /// (removed by Erase) so a downgrade still finds something.
    static func migrateJSON(into db: SQLiteDB, directory: URL) {
        let json = directory.appendingPathComponent("index.json")
        guard FileManager.default.fileExists(atPath: json.path),
              (try? db.scalar("SELECT COUNT(*) FROM meta WHERE key = 'migrated_json'")) == 0 else { return }
        let old = (try? JSONDecoder().decode([String: IndexedFile].self, from: Data(contentsOf: json))) ?? [:]
        try? db.transaction {
            for f in old.values {
                let lines = Chunker.textLines(f.text)
                let header = Chunker.header(f.analysis, url: f.url, originalName: f.originalName, labels: f.analysis.sceneLabels)
                try write(db, Row(path: f.path, originalName: f.originalName, analysis: f.analysis, state: .sorted, text: f.text,
                                   labels: f.analysis.sceneLabels, vector: f.vector, feature: nil, size: 0, mtime: 0, added: f.added),
                          passages: Chunker.chunks(lines, path: f.path), header: header, chunkVectors: false)
            }
            try db.run("INSERT OR REPLACE INTO meta(key, value) VALUES ('migrated_json', ?)", [.text(ISO8601DateFormatter().string(from: Date()))])
        }
        let backup = directory.appendingPathComponent("index.json.migrated")
        try? FileManager.default.removeItem(at: backup)
        try? FileManager.default.moveItem(at: json, to: backup)
        chmod(backup.path, 0o600)
    }

    // MARK: Writing

    struct Row {
        var path: String
        var originalName: String
        var analysis: Analysis
        var state: IndexState
        var text: String
        var labels: [String]
        var vector: [Float]?
        var feature: Data?
        var size: Int64
        var mtime: Double
        var added = Date()
    }

    static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .deferredToDate; return e }()

    /// Insert or replace one file. `passages` nil keeps the stored passages (only the header is rewritten).
    @discardableResult
    static func write(_ db: SQLiteDB, _ r: Row, passages: [Passage]?, header: String, chunkVectors: Bool) throws -> Int64 {
        let a = r.analysis
        let folder = (r.path as NSString).deletingLastPathComponent
        let analysisJSON = try encoder.encode(a)
        var id: Int64?
        try db.each("SELECT id FROM files WHERE path = ?", [.text(r.path)]) { id = $0.int(0) }
        let values: [SQLiteDB.Value] = [
            .text(folder), .text(r.originalName), .int(r.size), .double(r.mtime), .text(r.state.rawValue),
            .text(a.kind.rawValue), .text(a.category), .string(a.who), .string(a.amount), .real(a.date?.timeIntervalSinceReferenceDate),
            .text(r.labels.joined(separator: "\n")), .text(String(r.text.prefix(4000))), .blob(analysisJSON),
            .data(VectorCodec.encode(r.vector)), .data(r.feature),
        ]
        if let id {
            try db.run("""
                UPDATE files SET folder=?, original_name=?, size=?, mtime=?, state=?, kind=?, category=?, who=?, amount=?, date=?,
                labels=?, text=?, analysis=?, vector=?, feature=COALESCE(?, feature) WHERE id=?
                """, values + [.int(id)])
        } else {
            try db.run("""
                INSERT INTO files(folder, original_name, size, mtime, state, kind, category, who, amount, date, labels, text, analysis, vector, feature, path, added)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
                """, values + [.text(r.path), .double(r.added.timeIntervalSinceReferenceDate)])
            id = db.lastInsertRowID
        }
        let fileID = id!
        if let passages {
            try db.run("DELETE FROM chunks WHERE file_id = ?", [.int(fileID)])
            for (i, p) in passages.enumerated() {
                let v = chunkVectors && i < 24 ? VectorCodec.encode(Perf.measure("index.embedChunks") { Embedder.vector(p.text) }) : nil
                try db.run("INSERT INTO chunks(file_id, ord, page, t0, t1, text, lines, vector) VALUES (?,?,?,?,?,?,?,?)",
                           [.int(fileID), .int(Int64(i + 1)), .int(Int64(p.page)), .real(p.t0), .real(p.t1), .text(p.text),
                            .data(try? JSONEncoder().encode(p.lines)), .data(v)])
            }
        }
        try db.run("DELETE FROM chunks WHERE file_id = ? AND ord = 0", [.int(fileID)])
        try db.run("INSERT INTO chunks(file_id, ord, page, text) VALUES (?, 0, -1, ?)", [.int(fileID), .text(header)])
        return fileID
    }

    private func store(_ r: Row, passages: [Passage]?, header: String, chunkVectors: Bool = true) {
        guard let db, !isExcluded(r.path) else { return }
        if let id = try? db.transaction({ try Self.write(db, r, passages: passages, header: header, chunkVectors: chunkVectors) }) {
            cache.set(id, Embedder.normalized(r.vector))
            cacheVersion = (try? db.scalar("PRAGMA data_version")) ?? cacheVersion
        }
    }

    /// Store many files in one transaction (crawls, migration, tests). Each item: row, passages, header text.
    func storeBatch(_ items: [(Row, [Passage], String)], chunkVectors: Bool = false) {
        guard let db else { return }
        try? db.transaction {
            for (r, p, h) in items where !isExcluded(r.path) { try Self.write(db, r, passages: p, header: h, chunkVectors: chunkVectors) }
        }
        invalidate()
    }

    /// Row count of an internal table (tests and diagnostics).
    func rowCount(_ table: String) -> Int {
        guard ["files", "chunks", "chunks_fts", "excluded"].contains(table) else { return 0 }
        return Int((try? db?.scalar("SELECT COUNT(*) FROM \(table)")) ?? 0)
    }

    static func stat(_ url: URL) -> (size: Int64, mtime: Double) {
        let v = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return (Int64(v?.fileSize ?? 0), v?.contentModificationDate?.timeIntervalSince1970 ?? 0)
    }

    public var count: Int { Int((try? db?.scalar("SELECT COUNT(*) FROM files")) ?? 0) }

    /// Called for every file Sift reads (scans, auto-sort, Finder service, agent, crawl), sorted or not.
    /// Stores the full text (up to 200k characters) as passages; skipped for excluded folders.
    public func observe(_ x: Extraction, _ a: Analysis, at url: URL) {
        let path = Self.storedPath(url)
        guard db != nil, !isExcluded(path) else { return }
        let lines = Perf.measure("index.fullText") { Chunker.fullLines(x) }
        let text = lines.map(\.text).joined(separator: "\n")
        let labels = Array(Set(x.imageLabels + a.sceneLabels)).sorted()
        var a = a
        if a.sceneLabels.isEmpty { a.sceneLabels = labels }
        let name = url.deletingPathExtension().lastPathComponent
        let st = Self.stat(url)
        var existingState = IndexState.seen
        var added = Date()
        try? db?.each("SELECT state, added FROM files WHERE path = ?", [.text(path)]) {
            existingState = IndexState(rawValue: $0.text(0)) ?? .seen
            added = Date(timeIntervalSinceReferenceDate: $0.double(1))
        }
        let feature = x.type?.conforms(to: .image) == true ? Perf.measure("index.featurePrint") { Visual.featurePrint(url) } : nil
        let vector = Perf.measure("index.embed") { Embedder.vector(Self.describe(a, name: name, text: text, isImage: x.type?.conforms(to: .image) == true)) }
        let row = Row(path: path, originalName: url.lastPathComponent, analysis: a, state: existingState, text: text, labels: labels,
                      vector: vector, feature: feature, size: st.size, mtime: st.mtime, added: added)
        let passages = Perf.measure("index.chunk") { Chunker.chunks(lines, path: path) }
        Perf.measure("index.store") { store(row, passages: passages, header: Chunker.header(a, url: url, originalName: url.lastPathComponent, labels: labels)) }
    }

    /// A file Sift filed. Keeps the full text read earlier when the scan observed it under its old name.
    public func record(_ a: Analysis, text: String, at url: URL, originalName: String) {
        guard let db else { return }
        let path = Self.storedPath(url)
        let st = Self.stat(url)
        var existing: (id: Int64, original: String)?
        try? db.each("SELECT id, original_name FROM files WHERE path = ?", [.text(path)]) { existing = ($0.int(0), $0.text(1)) }
        if existing == nil {
            // The scan indexed it at its old path: same original name, size and modification time, old path gone.
            try? db.each("SELECT id, path FROM files WHERE original_name = ? AND size = ? AND abs(mtime - ?) < 1 AND state = 'seen'",
                         [.text(originalName), .int(st.size), .double(st.mtime)]) { r in
                if existing == nil, !FileManager.default.fileExists(atPath: r.text(1)) { existing = (r.int(0), originalName) }
            }
            if let e = existing { try? db.run("UPDATE files SET path = ? WHERE id = ?", [.text(path), .int(e.id)]) }
        }
        var hasText = false
        if let e = existing { hasText = ((try? db.scalar("SELECT COUNT(*) FROM chunks WHERE file_id = ? AND page >= 0", [.int(e.id)])) ?? 0) > 0 }
        var stored = text
        if hasText, let e = existing { try? db.each("SELECT text FROM files WHERE id = ?", [.int(e.id)]) { stored = $0.text(0).isEmpty ? text : $0.text(0) } }
        let doc = Self.describe(a, name: url.deletingPathExtension().lastPathComponent, text: stored)
        let row = Row(path: path, originalName: originalName, analysis: a, state: .sorted, text: stored, labels: a.sceneLabels,
                      vector: Embedder.vector(doc), feature: nil, size: st.size, mtime: st.mtime)
        store(row, passages: hasText ? nil : Chunker.chunks(Chunker.textLines(text), path: path),
              header: Chunker.header(a, url: url, originalName: originalName, labels: a.sceneLabels))
    }

    public func moved(from: URL, to: URL) {
        guard let db else { return }
        let old = Self.storedPath(from), new = Self.storedPath(to)
        try? db.transaction {
            try db.run("DELETE FROM files WHERE path = ? AND path != ?", [.text(new), .text(old)])
            try db.run("UPDATE files SET path = ?, folder = ? WHERE path = ?", [.text(new), .text((new as NSString).deletingLastPathComponent), .text(old)])
        }
        if let e = entry(for: to), let id = fileID(new) {
            try? db.run("UPDATE chunks SET text = ? WHERE file_id = ? AND ord = 0",
                        [.text(Chunker.header(e.analysis, url: to, originalName: e.originalName, labels: e.analysis.sceneLabels)), .int(id)])
        }
        invalidate()
    }

    /// A whole folder moved (Tidy): every file indexed inside it follows.
    public func moved(folder from: URL, to: URL) {
        let old = Self.storedPath(from), new = Self.storedPath(to)
        let paths = (try? db?.rows("SELECT path FROM files WHERE path LIKE ? ESCAPE '\\'", [.text(Self.likePrefix(old))]) { $0.text(0) }) ?? []
        for p in paths { moved(from: URL(fileURLWithPath: p), to: URL(fileURLWithPath: new + p.dropFirst(old.count))) }
    }

    /// Writes go straight to SQLite; kept so 0.1 callers still compile.
    public func flush() {}

    // MARK: Reading

    private func fileID(_ path: String) -> Int64? {
        var id: Int64?
        try? db?.each("SELECT id FROM files WHERE path = ?", [.text(path)]) { id = $0.int(0) }
        return id
    }

    static let fileColumns = "id, path, original_name, analysis, text, vector, added, state"

    static func indexedFile(_ r: SQLiteDB.Row) -> IndexedFile? {
        guard let data = r.blob(3), let a = try? JSONDecoder().decode(Analysis.self, from: data) else { return nil }
        return IndexedFile(path: r.text(1), originalName: r.text(2), analysis: a, text: r.text(4), vector: VectorCodec.decode(r.blob(5)),
                           added: Date(timeIntervalSinceReferenceDate: r.double(6)), state: r.text(7))
    }

    public func entry(for url: URL) -> IndexedFile? {
        var f: IndexedFile?
        try? db?.each("SELECT \(Self.fileColumns) FROM files WHERE path = ?", [.text(Self.storedPath(url))]) { f = Self.indexedFile($0) }
        return f
    }

    private func entry(id: Int64) -> IndexedFile? {
        var f: IndexedFile?
        try? db?.each("SELECT \(Self.fileColumns) FROM files WHERE id = ?", [.int(id)]) { f = Self.indexedFile($0) }
        return f
    }

    public func recent(limit: Int = 30) -> [IndexedFile] {
        let fm = FileManager.default
        let rows = (try? db?.rows("SELECT \(Self.fileColumns) FROM files ORDER BY added DESC LIMIT ?", [.int(Int64(limit * 2 + 20))], Self.indexedFile)) ?? []
        return Array(rows.compactMap { $0 }.filter { fm.fileExists(atPath: $0.path) }.prefix(limit))
    }

    /// Files whose analysis matches the filters (all when nil). Used by Ask's computed answers.
    public func entries(kinds: Set<DocKind>? = nil, from: Date? = nil, to: Date? = nil) -> [IndexedFile] {
        var sql = "SELECT \(Self.fileColumns) FROM files WHERE 1"
        var args: [SQLiteDB.Value] = []
        if let kinds, !kinds.isEmpty {
            sql += " AND kind IN (\(kinds.map { _ in "?" }.joined(separator: ",")))"
            args += kinds.map { .text($0.rawValue) }
        }
        if let from { sql += " AND date >= ?"; args.append(.double(from.timeIntervalSinceReferenceDate)) }
        if let to { sql += " AND date < ?"; args.append(.double(to.timeIntervalSinceReferenceDate)) }
        let fm = FileManager.default
        return ((try? db?.rows(sql, args, Self.indexedFile)) ?? []).compactMap { $0 }.filter { fm.fileExists(atPath: $0.path) }
    }

    /// Distinct senders/issuers Sift has read, for matching names in questions.
    public func senders() -> [String] {
        (try? db?.rows("SELECT DISTINCT who FROM files WHERE who IS NOT NULL AND who != ''") { $0.text(0) }) ?? []
    }

    /// Every stored passage of a file, in reading order (header excluded).
    public func passages(for url: URL) -> [Passage] {
        let path = Self.storedPath(url)
        guard let id = fileID(path) else { return [] }
        return (try? db?.rows("SELECT page, t0, t1, text, lines FROM chunks WHERE file_id = ? AND page >= 0 ORDER BY ord", [.int(id)]) { r in
            Self.passage(r, path: path, offset: 0)
        }) ?? []
    }

    static func passage(_ r: SQLiteDB.Row, path: String, offset: Int32) -> Passage {
        let lines = r.blob(offset + 4).flatMap { try? JSONDecoder().decode([PassageLine].self, from: $0) } ?? []
        return Passage(path: path, page: Int(r.int(offset)), t0: r.isNull(offset + 1) ? nil : r.double(offset + 1),
                       t1: r.isNull(offset + 2) ? nil : r.double(offset + 2), text: r.text(offset + 3), lines: lines)
    }

    /// Passages that contain any of the words (BM25 ranked), optionally limited to some files.
    public func passages(matching words: [String], in paths: Set<String>? = nil, limit: Int = 60) -> [Passage] {
        let q = words.compactMap(Self.ftsTerm).joined(separator: " OR ")
        guard !q.isEmpty, let db else { return [] }
        var out: [Passage] = []
        let fm = FileManager.default
        try? db.each("""
            SELECT c.page, c.t0, c.t1, c.text, c.lines, f.path, bm25(chunks_fts) AS r FROM chunks_fts
            JOIN chunks c ON c.id = chunks_fts.rowid JOIN files f ON f.id = c.file_id
            WHERE chunks_fts MATCH ? AND c.page >= 0 ORDER BY r LIMIT ?
            """, [.text(q), .int(Int64(paths == nil ? limit : limit * 10))]) { r in
            let path = r.text(5)
            guard paths?.contains(path) ?? true, out.count < limit else { return }
            var p = Self.passage(r, path: path, offset: 0)
            p.rank = -r.double(6)
            out.append(p)
        }
        return out.filter { fm.fileExists(atPath: $0.path) }
    }

    // MARK: Search

    public enum Scope: String, Sendable, CaseIterable { case all, sorted, notSorted }

    public func search(_ query: String, limit: Int = 40) -> [SearchHit] { search(query, limit: limit, scope: .all) }

    public func search(_ query: String, limit: Int = 40, scope: Scope) -> [SearchHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, db != nil else { return [] }
        refreshCache()
        let terms = Self.terms(q)
        // Keyword: share of query words found (synonyms and picture-label neighbours count a little less).
        var keyword: [Int64: Double] = [:]
        for t in terms {
            var best: [Int64: Double] = [:]
            for id in fileIDs(matching: t) { best[id] = 1 }
            for (syn, w) in Self.expansions(t) {
                for id in fileIDs(matching: syn) where (best[id] ?? 0) < w { best[id] = w }
            }
            for (id, w) in best { keyword[id, default: 0] += w }
        }
        if !terms.isEmpty { for k in keyword.keys { keyword[k]! /= Double(terms.count) } }
        let semantic = cache.similarities(to: Embedder.normalized(Embedder.vector(q)))
        var scored: [(id: Int64, score: Double, keyword: Double, semantic: Double)] = []
        for (row, id) in cache.ids.enumerated() where id >= 0 {
            let kw = keyword[id] ?? 0
            let sem = semantic.isEmpty ? 0 : Double(semantic[row])
            // A file that has every word of a multi-word query outranks one that is only close in meaning.
            let complete = terms.count > 1 && kw >= 0.999 ? 0.25 : 0
            let score = kw * 0.65 + complete + max(0, sem - 0.2) * 0.9
            if score > 0.25 { scored.append((id, score, kw, max(0, sem))) }
        }
        scored.sort { $0.score > $1.score }
        var hits: [SearchHit] = []
        let fm = FileManager.default
        for s in scored {
            guard hits.count < limit else { break }
            guard let f = entry(id: s.id), fm.fileExists(atPath: f.path) else { continue }
            if scope == .sorted && !f.isSorted || scope == .notSorted && f.isSorted { continue }
            let passage = bestPassage(fileID: s.id, terms: terms)
            let snippet = Self.snippet(passage?.text ?? f.text, terms: terms)
            hits.append(SearchHit(file: f, score: s.score, snippet: snippet.isEmpty ? Self.snippet(f.text, terms: terms) : snippet,
                                  keywordScore: s.keyword, semanticScore: s.semantic, passage: passage))
        }
        return hits
    }

    /// For each file path, how strongly each word is found in it (1 = the word, 0.8 = a synonym, 0 = absent).
    /// Only files that contain at least one of the words are returned.
    public func termWeights(_ words: [String]) -> [String: [Double]] {
        var byID: [Int64: [Double]] = [:]
        for (i, t) in words.enumerated() {
            var best: [Int64: Double] = [:]
            for id in fileIDs(matching: t) { best[id] = 1 }
            for s in Self.synonyms[t] ?? [] { for id in fileIDs(matching: s) where (best[id] ?? 0) < 0.8 { best[id] = 0.8 } }
            for (id, w) in best { byID[id, default: [Double](repeating: 0, count: words.count)][i] = w }
        }
        guard !byID.isEmpty, let db else { return [:] }
        var out: [String: [Double]] = [:]
        let ids = Array(byID.keys)
        for start in stride(from: 0, to: ids.count, by: 500) {
            let part = Array(ids[start..<min(start + 500, ids.count)])
            try? db.each("SELECT id, path FROM files WHERE id IN (\(part.map { _ in "?" }.joined(separator: ",")))", part.map { .int($0) }) {
                out[$0.text(1)] = byID[$0.int(0)]
            }
        }
        return out
    }

    private func fileIDs(matching term: String) -> [Int64] {
        guard let q = Self.ftsTerm(term) else { return [] }
        return (try? db?.rows("SELECT DISTINCT c.file_id FROM chunks_fts JOIN chunks c ON c.id = chunks_fts.rowid WHERE chunks_fts MATCH ?", [.text(q)]) { $0.int(0) }) ?? []
    }

    private func bestPassage(fileID: Int64, terms: [String]) -> Passage? {
        let q = (terms + terms.flatMap { Self.synonyms[$0] ?? [] }).compactMap(Self.ftsTerm).joined(separator: " OR ")
        guard !q.isEmpty, let db else { return nil }
        var p: Passage?
        try? db.each("""
            SELECT c.page, c.t0, c.t1, c.text, c.lines, f.path FROM chunks_fts JOIN chunks c ON c.id = chunks_fts.rowid
            JOIN files f ON f.id = c.file_id WHERE chunks_fts MATCH ? AND c.file_id = ? AND c.page >= 0 ORDER BY bm25(chunks_fts) LIMIT 1
            """, [.text(q), .int(fileID)]) { p = Self.passage($0, path: $0.text(5), offset: 0) }
        return p
    }

    /// FTS5 query for one word or phrase: a quoted prefix match.
    static func ftsTerm(_ s: String) -> String? {
        let words = s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard !words.isEmpty else { return nil }
        return "\"" + words.joined(separator: " ") + "\"*"
    }

    /// Other words that count for a query word: text synonyms (0.8) and picture labels (0.5–0.8).
    static func expansions(_ t: String) -> [(String, Double)] {
        var out: [String: Double] = [:]
        for s in synonyms[t] ?? [] { out[s] = 0.8 }
        for (l, w) in Visual.labels(for: t) where l != t { out[l] = max(out[l] ?? 0, w * 0.8) }
        return out.map { ($0.key, $0.value) }
    }

    /// Images that look like this one (Vision feature prints), closest first.
    public func similar(to url: URL, limit: Int = 20) -> [SearchHit] {
        let path = Self.storedPath(url)
        var target: Data?
        try? db?.each("SELECT feature FROM files WHERE path = ?", [.text(path)]) { target = $0.blob(0) }
        guard let probe = (target ?? Visual.featurePrint(url)).flatMap(Visual.unarchive) else { return [] }
        var scored: [(Int64, Float)] = []
        try? db?.each("SELECT id, feature, path FROM files WHERE feature IS NOT NULL AND path != ?", [.text(path)]) { r in
            if let fp = r.blob(1).flatMap(Visual.unarchive), let d = Visual.distance(probe, fp) { scored.append((r.int(0), d)) }
        }
        let fm = FileManager.default
        return scored.sorted { $0.1 < $1.1 }.compactMap { id, d -> SearchHit? in
            guard let f = entry(id: id), fm.fileExists(atPath: f.path) else { return nil }
            let score = 1 / (1 + Double(d))
            return SearchHit(file: f, score: score, snippet: f.analysis.sceneLabels.joined(separator: ", "), keywordScore: 0, semanticScore: score)
        }.prefix(limit).map { $0 }
    }

    // MARK: Vector cache

    private func invalidate() { cacheVersion = -1 }

    /// Reload vectors when another process (app, CLI, agent) changed the index.
    private func refreshCache() {
        guard let db else { return }
        let v = (try? db.scalar("PRAGMA data_version")) ?? 0
        guard v != cacheVersion || cacheVersion < 0 else { return }
        var c = VectorCache()
        try? db.each("SELECT id, vector FROM files") { c.set($0.int(0), Embedder.normalized(VectorCodec.decode($0.blob(1)))) }
        cache = c
        cacheVersion = v
    }

    // MARK: Privacy: forget, erase, exclude

    /// Remove one file's rows, passages and vectors.
    public func forget(_ url: URL) {
        try? db?.run("DELETE FROM files WHERE path = ?", [.text(Self.storedPath(url))])
        invalidate()
    }

    /// Remove everything indexed inside a folder.
    public func forget(folder: URL) {
        let p = Self.storedPath(folder)
        try? db?.run("DELETE FROM files WHERE path LIKE ? ESCAPE '\\' OR folder = ?", [.text(Self.likePrefix(p)), .text(p)])
        invalidate()
    }

    /// Delete the whole index (and the 0.1 backup), leaving an empty one.
    public func erase() {
        try? db?.exec("DELETE FROM chunks; DELETE FROM files; DELETE FROM chunks_fts; VACUUM")
        try? FileManager.default.removeItem(at: directory.appendingPathComponent("index.json.migrated"))
        invalidate()
    }

    /// Never index this folder again, and forget what was indexed there.
    public func exclude(folder: URL) {
        let p = Self.storedPath(folder)
        try? db?.run("INSERT OR IGNORE INTO excluded(folder) VALUES (?)", [.text(p)])
        excludedCache = nil
        forget(folder: folder)
    }

    public func include(folder: URL) {
        try? db?.run("DELETE FROM excluded WHERE folder = ?", [.text(Self.storedPath(folder))])
        excludedCache = nil
    }

    public func exclusions() -> [String] {
        if let e = excludedCache { return e }
        let e = (try? db?.rows("SELECT folder FROM excluded ORDER BY folder") { $0.text(0) }) ?? []
        excludedCache = e
        return e
    }

    public func isExcluded(_ path: String) -> Bool {
        let path = path.hasPrefix("/private/") ? Self.storedPath(URL(fileURLWithPath: path)) : path
        return exclusions().contains { path == $0 || path.hasPrefix($0.hasSuffix("/") ? $0 : $0 + "/") }
    }

    static func likePrefix(_ p: String) -> String {
        let escaped = p.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "%", with: "\\%").replacingOccurrences(of: "_", with: "\\_")
        return (escaped.hasSuffix("/") ? escaped : escaped + "/") + "%"
    }

    /// True when the file isn't indexed or changed since it was.
    public func needsIndexing(_ url: URL) -> Bool {
        let st = Self.stat(url)
        var same = false
        try? db?.each("SELECT size, mtime FROM files WHERE path = ?", [.text(Self.storedPath(url))]) {
            same = $0.int(0) == st.size && abs($0.double(1) - st.mtime) < 1
        }
        return !same
    }

    /// Files indexed inside a folder (at any depth) and their size on disk, for Settings → Privacy.
    public func stats(under folder: URL) -> (files: Int, bytes: Int64) {
        var out: (files: Int, bytes: Int64) = (0, 0)
        try? db?.each("SELECT COUNT(*), COALESCE(SUM(size), 0) FROM files WHERE path LIKE ? ESCAPE '\\'", [.text(Self.likePrefix(Self.storedPath(folder)))]) {
            out = (Int($0.int(0)), Int64($0.int(1)))
        }
        return out
    }

    public func status() -> IndexStatus {
        let s = { (sql: String) in Int((try? self.db?.scalar(sql)) ?? 0) }
        var folders: [String: Int] = [:]
        try? db?.each("SELECT folder, COUNT(*) FROM files GROUP BY folder") { folders[$0.text(0)] = Int($0.int(1)) }
        let bytes = ["", "-wal"].reduce(0) { $0 + (((try? FileManager.default.attributesOfItem(atPath: fileURL.path + $1))?[.size] as? Int) ?? 0) }
        return IndexStatus(files: s("SELECT COUNT(*) FROM files"), sorted: s("SELECT COUNT(*) FROM files WHERE state = 'sorted'"),
                           seen: s("SELECT COUNT(*) FROM files WHERE state = 'seen'"), passages: s("SELECT COUNT(*) FROM chunks WHERE page >= 0"),
                           bytes: bytes, path: fileURL.path, folders: folders, excluded: exclusions())
    }

    // MARK: Text helpers

    static let stop: Set<String> = ["the", "a", "an", "to", "of", "for", "my", "from", "in", "on", "with", "and", "that", "this", "file", "files", "find", "show", "me", "where", "is", "was", "last", "about"]

    static let synonyms: [String: [String]] = [
        "flight": ["boarding", "airline", "airways", "departure", "pnr", "gate"], "plane": ["boarding", "airline", "flight"],
        "tokyo": ["nrt", "hnd", "narita", "haneda", "japan"], "delhi": ["del"], "mumbai": ["bom", "bombay"], "london": ["lhr", "lgw"], "new york": ["jfk", "nyc", "ewr"],
        "bill": ["invoice", "due", "statement"], "invoice": ["bill", "amount due"], "receipt": ["paid", "total", "order"],
        "salary": ["payslip", "net pay"], "hotel": ["booking", "check-in", "stay"], "concert": ["ticket", "live", "venue"],
        "taxes": ["tax", "itr", "form 16", "w-2"], "rent": ["lease", "landlord"], "groceries": ["grocery", "basket", "mart", "supermarket"],
        "train": ["rail", "pnr", "coach", "berth"], "phone": ["mobile", "telecom"], "internet": ["broadband", "fiber", "wifi"],
    ]

    static func terms(_ q: String) -> [String] {
        q.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !stop.contains($0) && $0.count > 1 }
    }

    static func describe(_ a: Analysis, name: String, text: String, isImage: Bool = false) -> String {
        let picture = isImage && a.kind != .screenshot ? "Photo of " + (a.sceneLabels.isEmpty ? "a document" : a.sceneLabels.prefix(5).joined(separator: ", ")) : nil
        return [a.kind.label, picture, a.who, a.what, a.place, a.category, name, String(text.prefix(300))].compactMap { $0 }.joined(separator: ". ")
    }

    static func snippet(_ text: String, terms: [String]) -> String {
        let flat = text.replacingOccurrences(of: "\n", with: " · ")
        for t in terms {
            if let r = flat.range(of: t, options: .caseInsensitive) {
                let start = flat.index(r.lowerBound, offsetBy: -40, limitedBy: flat.startIndex) ?? flat.startIndex
                let end = flat.index(r.upperBound, offsetBy: 80, limitedBy: flat.endIndex) ?? flat.endIndex
                return (start == flat.startIndex ? "" : "…") + flat[start..<end] + (end == flat.endIndex ? "" : "…")
            }
        }
        return String(flat.prefix(120))
    }
}

/// Normalized file vectors in one contiguous matrix, so meaning search is a single matrix-vector product.
struct VectorCache {
    private(set) var ids: [Int64] = []
    private var rowOf: [Int64: Int] = [:]
    private var matrix: [Float] = []
    private var dim = 0

    mutating func set(_ id: Int64, _ v: [Float]?) {
        if dim == 0, let v { dim = v.count; matrix = [Float](repeating: 0, count: ids.count * dim) }
        let row: Int
        if let r = rowOf[id] { row = r } else {
            row = ids.count; ids.append(id); rowOf[id] = row
            if dim > 0 { matrix.append(contentsOf: repeatElement(0, count: dim)) }
        }
        guard dim > 0 else { return }
        let vec = (v?.count == dim) ? v! : [Float](repeating: 0, count: dim)
        matrix.replaceSubrange(row * dim..<(row + 1) * dim, with: vec)
    }

    /// Cosine similarity of `q` (normalized) to every row, in `ids` order. Empty when there's nothing to compare.
    func similarities(to q: [Float]?) -> [Float] {
        guard let q, dim > 0, q.count == dim, !ids.isEmpty else { return [] }
        var out = [Float](repeating: 0, count: ids.count)
        matrix.withUnsafeBufferPointer { m in
            q.withUnsafeBufferPointer { qp in
                out.withUnsafeMutableBufferPointer { o in
                    vDSP_mmul(m.baseAddress!, 1, qp.baseAddress!, 1, o.baseAddress!, 1, vDSP_Length(ids.count), 1, vDSP_Length(dim))
                }
            }
        }
        return out
    }
}

enum Embedder {
    nonisolated(unsafe) static let model = NLEmbedding.sentenceEmbedding(for: .english)

    static func vector(_ s: String) -> [Float]? {
        guard let m = model, let v = m.vector(for: String(s.prefix(1000))) else { return nil }
        return v.map { Float($0) }
    }

    static func normalized(_ v: [Float]?) -> [Float]? {
        guard let v, !v.isEmpty else { return nil }
        var n: Float = 0
        vDSP_svesq(v, 1, &n, vDSP_Length(v.count))
        guard n > 0 else { return nil }
        let s = 1 / n.squareRoot()
        return v.map { $0 * s }
    }

    static func cosine(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count else { return 0 }
        var dot: Float = 0, na: Float = 0, nb: Float = 0
        for i in a.indices { dot += a[i] * b[i]; na += a[i] * a[i]; nb += b[i] * b[i] }
        return na == 0 || nb == 0 ? 0 : dot / (na.squareRoot() * nb.squareRoot())
    }
}
