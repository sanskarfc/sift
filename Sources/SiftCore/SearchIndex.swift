import Foundation
import NaturalLanguage
import Accelerate
import UniformTypeIdentifiers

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
    /// Vectors of the active Better-search model (zero rows for files it has not reached yet), and the
    /// model they belong to. Apple's set stays in `cache`.
    private var altCache = VectorCache()
    private var altModel: String?
    private var altVersion: Int64 = -1
    /// Set by tests and `sift bench --search`: use this model for meaning, whatever the index says.
    private var overrideModel: TextEmbedder?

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
            // Extraction cache (not part of the versioned schema: safe to drop at any time).
            try db.exec("""
            CREATE TABLE IF NOT EXISTS extractions(path TEXT PRIMARY KEY, size INTEGER NOT NULL, mtime REAL NOT NULL, ctime REAL NOT NULL,
              inode INTEGER NOT NULL, version TEXT NOT NULL, data BLOB NOT NULL);
            CREATE INDEX IF NOT EXISTS files_original ON files(original_name);
            CREATE TABLE IF NOT EXISTS vectors(file_id INTEGER NOT NULL REFERENCES files(id) ON DELETE CASCADE, model TEXT NOT NULL,
              doc_key INTEGER NOT NULL, vector BLOB NOT NULL, PRIMARY KEY(model, file_id)) WITHOUT ROWID;
            CREATE INDEX IF NOT EXISTS vectors_file ON vectors(file_id);
            """)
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

    struct Row: Sendable {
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
    /// `encoded` carries the analysis and passage-line JSON when it was prepared off the actor.
    /// Passage vectors are not computed: nothing reads them (a reader can embed passages on demand).
    @discardableResult
    static func write(_ db: SQLiteDB, _ r: Row, passages: [Passage]?, header: String, chunkVectors: Bool = false,
                      encoded: Encoded? = nil) throws -> Int64 {
        let a = r.analysis
        let folder = (r.path as NSString).deletingLastPathComponent
        let analysisJSON = try encoded?.analysis ?? encoder.encode(a)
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
        // Another model's vector of this file stays only while the text it was made from is the same.
        try db.run("DELETE FROM vectors WHERE file_id = ? AND doc_key != ?", [.int(fileID), .int(docKey(r.analysis, path: r.path, text: String(r.text.prefix(4000))))])
        if let passages {
            try db.run("DELETE FROM chunks WHERE file_id = ?", [.int(fileID)])
            let lines = encoded?.lines ?? passages.map { try? JSONEncoder().encode($0.lines) }
            for (i, p) in passages.enumerated() {
                try db.run("INSERT INTO chunks(file_id, ord, page, t0, t1, text, lines, vector) VALUES (?,?,?,?,?,?,?,?)",
                           [.int(fileID), .int(Int64(i + 1)), .int(Int64(p.page)), .real(p.t0), .real(p.t1), .text(p.text),
                            .data(i < lines.count ? lines[i] : nil), .null])
            }
        }
        try db.run("DELETE FROM chunks WHERE file_id = ? AND ord = 0", [.int(fileID)])
        try db.run("INSERT INTO chunks(file_id, ord, page, text) VALUES (?, 0, -1, ?)", [.int(fileID), .text(header)])
        return fileID
    }

    /// JSON made before entering the actor.
    struct Encoded: Sendable {
        var analysis: Data
        var lines: [Data?]
    }

    private func store(_ r: Row, passages: [Passage]?, header: String, encoded: Encoded? = nil) {
        guard let db, !isExcluded(r.path) else { return }
        if let id = try? db.transaction({ try Self.write(db, r, passages: passages, header: header, encoded: encoded) }) {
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
        guard ["files", "chunks", "chunks_fts", "excluded", "vectors"].contains(table) else { return 0 }
        return Int((try? db?.scalar("SELECT COUNT(*) FROM \(table)")) ?? 0)
    }

    static func stat(_ url: URL) -> (size: Int64, mtime: Double) {
        let v = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        return (Int64(v?.fileSize ?? 0), v?.contentModificationDate?.timeIntervalSince1970 ?? 0)
    }

    public var count: Int { Int((try? db?.scalar("SELECT COUNT(*) FROM files")) ?? 0) }

    /// Called for every file Sift reads (scans, auto-sort, Finder service, agent, crawl), sorted or not.
    /// Stores the full text (up to 200k characters) as passages; skipped for excluded folders.
    /// The heavy part (full text, feature print, embedding, JSON) runs off the actor on `Work.prepare`, so
    /// concurrent scans only queue for the SQLite write.
    public nonisolated func observe(_ x: Extraction, _ a: Analysis, at url: URL) async {
        await observe(x, a, at: url, key: nil, cached: false)
    }

    /// `key` set: also keep the extraction in the cache. `cached`: `x` came from the cache under `key`, so when the
    /// stored row has the same file and the same analysis there is nothing to rewrite.
    nonisolated func observe(_ x: Extraction, _ a: Analysis, at url: URL, key: FileKey?, cached: Bool) async {
        let path = Self.storedPath(url)
        guard await accepts(path) else { return }
        if cached, let key, await Perf.measure("index.check", { await unchanged(path, key: key, analysis: a, labels: x.imageLabels) }) { return }
        var p = await Work.run(on: Work.prepare) { Self.prepare(x, a, url: url, path: path) }
        if let key, !cached { p.cache = StoredExtraction.encode(x).map { (key, $0) } }
        await Perf.measure("index.store") { await commit(p) }
    }

    /// Read the cached extraction of a file whose bytes have not changed since it was cached.
    public nonisolated func extract(_ url: URL) async -> (x: Extraction, key: FileKey?, cached: Bool) {
        let key = FileKey(url)
        if let key, let d = await cachedExtraction(Self.storedPath(url), key: key),
           let x = await Work.run(on: Work.prepare, { StoredExtraction.decode(d, url: url) }) {
            return (x, key, true)
        }
        return (await Extractor.extract(url), key, false)
    }

    private func cachedExtraction(_ path: String, key: FileKey) -> Data? {
        guard let db, !isExcluded(path) else { return nil }
        var out: Data?
        try? db.each("SELECT data FROM extractions WHERE path = ? AND size = ? AND mtime = ? AND ctime = ? AND inode = ? AND version = ?",
                     [.text(path), .int(key.size), .double(key.mtime), .double(key.ctime), .int(Int64(bitPattern: key.inode)), .text(StoredExtraction.version)]) {
            out = $0.blob(0)
        }
        return out
    }

    /// True when the stored row is this file as it is now, with this analysis.
    private func unchanged(_ path: String, key: FileKey, analysis: Analysis, labels: [String]) -> Bool {
        var same = false
        try? db?.each("SELECT size, mtime, analysis, labels FROM files WHERE path = ?", [.text(path)]) { r in
            guard r.int(0) == key.size, abs(r.double(1) - key.mtime) < 1, let blob = r.blob(2),
                  var stored = try? JSONDecoder().decode(Analysis.self, from: blob) else { return }
            // `prepare` fills empty scene labels from the extraction's; compare like with like.
            let all = Array(Set(labels + analysis.sceneLabels)).sorted()
            var a = analysis
            if a.sceneLabels.isEmpty { a.sceneLabels = all }
            if stored.sceneLabels.isEmpty { stored.sceneLabels = all }
            same = stored == a && r.text(3) == all.joined(separator: "\n")
        }
        return same
    }

    /// What `observe` writes, made without touching the database.
    struct Prepared: Sendable {
        var row: Row
        var passages: [Passage]
        var header: String
        var encoded: Encoded?
        var cache: (FileKey, Data)?
    }

    private func accepts(_ path: String) -> Bool { db != nil && !isExcluded(path) }

    static func prepare(_ x: Extraction, _ a: Analysis, url: URL, path: String) -> Prepared {
        let lines = Perf.measure("index.fullText") { Chunker.fullLines(x) }
        let text = lines.map(\.text).joined(separator: "\n")
        let labels = Array(Set(x.imageLabels + a.sceneLabels)).sorted()
        var a = a
        if a.sceneLabels.isEmpty { a.sceneLabels = labels }
        let name = url.deletingPathExtension().lastPathComponent
        let st = stat(url)
        let isImage = x.type?.conforms(to: .image) == true
        let feature = isImage ? Perf.measure("index.featurePrint") { Visual.featurePrint(url) } : nil
        let vector = Perf.measure("index.embed") { Embedder.vector(describe(a, name: name, text: text, isImage: isImage)) }
        let row = Row(path: path, originalName: url.lastPathComponent, analysis: a, state: .seen, text: text, labels: labels,
                      vector: vector, feature: feature, size: st.size, mtime: st.mtime)
        let passages = Perf.measure("index.chunk") { Chunker.chunks(lines, path: path) }
        let encoded = (try? encoder.encode(a)).map { Encoded(analysis: $0, lines: passages.map { try? JSONEncoder().encode($0.lines) }) }
        return Prepared(row: row, passages: passages, header: Chunker.header(a, url: url, originalName: url.lastPathComponent, labels: labels), encoded: encoded)
    }

    private func commit(_ p: Prepared) {
        guard db != nil, !isExcluded(p.row.path) else { return }
        var row = p.row
        try? db?.each("SELECT state, added FROM files WHERE path = ?", [.text(row.path)]) {
            row.state = IndexState(rawValue: $0.text(0)) ?? .seen
            row.added = Date(timeIntervalSinceReferenceDate: $0.double(1))
        }
        store(row, passages: p.passages, header: p.header, encoded: p.encoded)
        if let (k, d) = p.cache {
            try? db?.run("INSERT OR REPLACE INTO extractions(path, size, mtime, ctime, inode, version, data) VALUES (?,?,?,?,?,?,?)",
                         [.text(row.path), .int(k.size), .double(k.mtime), .double(k.ctime), .int(Int64(bitPattern: k.inode)), .text(StoredExtraction.version), .blob(d)])
        }
    }

    /// A file Sift filed. Keeps the full text read earlier when the scan observed it under its old name.
    public func record(_ a: Analysis, text: String, at url: URL, originalName: String) {
        guard var p = plan(a, text: text, at: url, originalName: originalName) else { return }
        p.row.vector = Embedder.vector(p.doc)
        store(p.row, passages: p.passages, header: p.header)
    }

    /// Every file a batch filed (`record` for each move), with the embeddings made in parallel off the actor
    /// and the rows written in one transaction.
    public nonisolated func record(moves: [Move]) async {
        let todo = moves.filter { !$0.toTrash }
        guard !todo.isEmpty else { return }
        let plans = await plan(todo)
        let vectors = await withTaskGroup(of: (Int, [Float]?).self) { g in
            for (i, p) in plans.enumerated() { g.addTask { (i, await Work.run(on: Work.prepare) { Embedder.vector(p.doc) }) } }
            var out = [[Float]?](repeating: nil, count: plans.count)
            for await (i, v) in g { out[i] = v }
            return out
        }
        await finish(zip(plans, vectors).map { p, v in var p = p; p.row.vector = v; return p })
    }

    struct RecordPlan: Sendable {
        var row: Row
        var doc: String
        var passages: [Passage]?
        var header: String
    }

    private func plan(_ moves: [Move]) -> [RecordPlan] {
        moves.compactMap { m in plan(m.analysis, text: m.analysis.excerpt, at: m.to, originalName: m.from.lastPathComponent) }
    }

    private func finish(_ plans: [RecordPlan]) {
        guard let db else { return }
        try? db.transaction {
            for p in plans where !isExcluded(p.row.path) { try Self.write(db, p.row, passages: p.passages, header: p.header) }
        }
        invalidate()
    }

    /// The row `record` writes, minus its embedding. Adopts the row a scan made at the file's old path.
    private func plan(_ a: Analysis, text: String, at url: URL, originalName: String) -> RecordPlan? {
        guard let db else { return nil }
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
                      vector: nil, feature: nil, size: st.size, mtime: st.mtime)
        return RecordPlan(row: row, doc: doc, passages: hasText ? nil : Chunker.chunks(Chunker.textLines(text), path: path),
                          header: Chunker.header(a, url: url, originalName: originalName, labels: a.sceneLabels))
    }

    public func moved(from: URL, to: URL) {
        guard let db else { return }
        let old = Self.storedPath(from), new = Self.storedPath(to)
        try? db.transaction {
            try db.run("DELETE FROM files WHERE path = ? AND path != ?", [.text(new), .text(old)])
            try db.run("UPDATE files SET path = ?, folder = ? WHERE path = ?", [.text(new), .text((new as NSString).deletingLastPathComponent), .text(old)])
            try db.run("DELETE FROM extractions WHERE path = ? OR path = ?", [.text(old), .text(new)])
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
        Perf.measure("search.cache") { refreshCache() }
        let terms = Self.terms(q)
        // Keyword: share of query words found (synonyms and picture-label neighbours count a little less).
        var keyword: [Int64: Double] = [:]
        Perf.measure("search.keyword") {
        for t in terms {
            var best: [Int64: Double] = [:]
            for id in fileIDs(matching: t) { best[id] = 1 }
            for (syn, w) in Self.expansions(t) {
                for id in fileIDs(matching: syn) where (best[id] ?? 0) < w { best[id] = w }
            }
            for (id, w) in best { keyword[id, default: 0] += w }
        }
        }
        if !terms.isEmpty { for k in keyword.keys { keyword[k]! /= Double(terms.count) } }
        let model = semanticModel()
        let cal = model.calibration
        let matrix = model.id == AppleEmbedder.modelID ? cache : altCache
        let semantic = Perf.measure("search.semantic") { matrix.similarities(to: model.vectors([q], query: true).first ?? nil) }
        var scored: [(id: Int64, score: Double, keyword: Double, semantic: Double)] = []
        for (row, id) in matrix.ids.enumerated() where id >= 0 {
            let kw = keyword[id] ?? 0
            let sem = semantic.isEmpty ? 0 : Double(semantic[row])
            // A file that has every word of a multi-word query outranks one that is only close in meaning.
            let complete = terms.count > 1 && kw >= 0.999 ? 0.25 : 0
            let score = kw * 0.65 + complete + max(0, sem - cal.floor) * cal.weight
            if score > 0.25 { scored.append((id, score, kw, max(0, sem))) }
        }
        scored.sort { $0.score > $1.score }
        var hits: [SearchHit] = []
        let fm = FileManager.default
        Perf.measure("search.hits") {
        // Rows and best passages for a page of candidates at a time: two queries per page instead of two per hit.
        var start = 0
        while hits.count < limit, start < scored.count {
            let page = Array(scored[start..<min(start + max(limit, 16), scored.count)])
            start += page.count
            let files = entries(ids: page.map(\.id))
            var kept: [(s: (id: Int64, score: Double, keyword: Double, semantic: Double), f: IndexedFile)] = []
            for s in page {
                guard hits.count + kept.count < limit else { break }
                guard let f = files[s.id], fm.fileExists(atPath: f.path) else { continue }
                if scope == .sorted && !f.isSorted || scope == .notSorted && f.isSorted { continue }
                kept.append((s, f))
            }
            let passages = bestPassages(fileIDs: kept.map(\.s.id), terms: terms)
            for (s, f) in kept {
                let passage = passages[s.id]
                let snippet = Self.snippet(passage?.text ?? f.text, terms: terms)
                hits.append(SearchHit(file: f, score: s.score, snippet: snippet.isEmpty ? Self.snippet(f.text, terms: terms) : snippet,
                                      keywordScore: s.keyword, semanticScore: s.semantic, passage: passage))
            }
        }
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

    private func entries(ids: [Int64]) -> [Int64: IndexedFile] {
        guard let db, !ids.isEmpty else { return [:] }
        var out: [Int64: IndexedFile] = [:]
        try? db.each("SELECT \(Self.fileColumns) FROM files WHERE id IN (\(ids.map { _ in "?" }.joined(separator: ",")))", ids.map { .int($0) }) {
            if let f = Self.indexedFile($0) { out[$0.int(0)] = f }
        }
        return out
    }

    /// `bestPassage` for several files in one full-text query.
    private func bestPassages(fileIDs: [Int64], terms: [String]) -> [Int64: Passage] {
        let q = (terms + terms.flatMap { Self.synonyms[$0] ?? [] }).compactMap(Self.ftsTerm).joined(separator: " OR ")
        guard !q.isEmpty, !fileIDs.isEmpty, let db else { return [:] }
        var out: [Int64: Passage] = [:]
        try? db.each("""
            SELECT c.page, c.t0, c.t1, c.text, c.lines, f.path, c.file_id FROM chunks_fts JOIN chunks c ON c.id = chunks_fts.rowid
            JOIN files f ON f.id = c.file_id WHERE chunks_fts MATCH ? AND c.file_id IN (\(fileIDs.map { _ in "?" }.joined(separator: ","))) AND c.page >= 0
            ORDER BY bm25(chunks_fts)
            """, [.text(q)] + fileIDs.map { .int($0) }) { r in
            let id = r.int(6)
            if out[id] == nil { out[id] = Self.passage(r, path: r.text(5), offset: 0) }
        }
        return out
    }

    /// FTS5 query for one word or phrase: a quoted prefix match.
    static func ftsTerm(_ s: String) -> String? {
        let words = s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        guard !words.isEmpty else { return nil }
        return "\"" + words.joined(separator: " ") + "\"*"
    }

    /// Other words that count for a query word: text synonyms (0.8) and picture labels (0.5–0.8).
    static func expansions(_ t: String) -> [(String, Double)] {
        // Typing asks for the same words again and again; the word-embedding lookup is the slow part.
        expansionLock.lock()
        if let hit = expansionMemo[t] { expansionLock.unlock(); return hit }
        expansionLock.unlock()
        let out = computeExpansions(t)
        expansionLock.lock()
        if expansionMemo.count > 4096 { expansionMemo.removeAll() }
        expansionMemo[t] = out
        expansionLock.unlock()
        return out
    }

    nonisolated(unsafe) private static var expansionMemo: [String: [(String, Double)]] = [:]
    private static let expansionLock = NSLock()

    static func computeExpansions(_ t: String) -> [(String, Double)] {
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

    private func invalidate() { cacheVersion = -1; altVersion = -1 }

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

    // MARK: Meaning models (two vector sets, one switch)

    /// The model queries use: the override, else the one this index switched to (`meta.semantic_model`) when it is
    /// loadable, else Apple's. A missing or unloadable model falls back to Apple's set at once, with no rebuild.
    func semanticModel() -> TextEmbedder {
        if let overrideModel { return overrideModel }
        guard let id = activeModelID(), id != AppleEmbedder.modelID, let e = SemanticModels.embedder(id) else { return AppleEmbedder.shared }
        refreshAlt(e.id)
        return e
    }

    /// Use `model` for meaning (nil: back to what the index says). For tests and the search eval.
    func useSemanticModel(_ model: TextEmbedder?) {
        overrideModel = model
        if let model, model.id != AppleEmbedder.modelID { altVersion = -1; refreshAlt(model.id) }
    }

    /// Files close in meaning to `text` by the Better-search model in use, above its Ask floor, closest first.
    /// Empty with Apple's set: Ask stays keyword-only there, as it always was.
    public func meaningMatches(_ text: String, limit: Int = 20) -> [(file: IndexedFile, cosine: Double)] {
        refreshCache()
        let m = semanticModel()
        guard m.id != AppleEmbedder.modelID, let floor = m.calibration.askFloor else { return [] }
        let sims = altCache.similarities(to: m.vectors([text], query: true).first ?? nil)
        let top = zip(altCache.ids, sims).filter { Double($0.1) >= floor }.sorted { $0.1 > $1.1 }.prefix(limit)
        let files = entries(ids: top.map(\.0))
        let fm = FileManager.default
        return top.compactMap { id, c in files[id].flatMap { fm.fileExists(atPath: $0.path) ? ($0, Double(c)) : nil } }
    }

    /// Stored paths of the files closest in meaning to `query` by the model in use (diagnostics and the eval).
    func nearest(_ query: String, model: TextEmbedder, limit: Int) -> [String] {
        refreshCache()
        let m = semanticModel()
        guard m.id == model.id else { return [] }
        let matrix = m.id == AppleEmbedder.modelID ? cache : altCache
        let sims = matrix.similarities(to: m.vectors([query], query: true).first ?? nil)
        let top = zip(matrix.ids, sims).sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
        let files = entries(ids: Array(top))
        return top.compactMap { files[$0]?.path }
    }

    /// Every file's cosine to `query` by the model in use, by stored path (calibration in the eval).
    func similarities(_ query: String) -> [String: Float] {
        refreshCache()
        let m = semanticModel()
        let matrix = m.id == AppleEmbedder.modelID ? cache : altCache
        let sims = matrix.similarities(to: m.vectors([query], query: true).first ?? nil)
        guard !sims.isEmpty else { return [:] }
        let files = entries(ids: matrix.ids)
        var out: [String: Float] = [:]
        for (id, s) in zip(matrix.ids, sims) { if let f = files[id] { out[f.path] = s } }
        return out
    }

    /// The model id this index has switched to, nil for Apple's.
    public func activeModelID() -> String? {
        var v: String?
        try? db?.each("SELECT value FROM meta WHERE key = 'semantic_model'") { v = $0.text(0) }
        return v
    }

    /// The atomic switch: from the next query on, Search and Ask use `model`'s vectors (nil: Apple's).
    public func activate(model: String?) {
        if let model { try? db?.run("INSERT OR REPLACE INTO meta(key, value) VALUES ('semantic_model', ?)", [.text(model)]) }
        else { try? db?.run("DELETE FROM meta WHERE key = 'semantic_model'") }
        altVersion = -1
    }

    private func refreshAlt(_ model: String) {
        guard let db else { return }
        let v = (try? db.scalar("PRAGMA data_version")) ?? 0
        guard model != altModel || v != altVersion || altVersion < 0 else { return }
        var c = VectorCache()
        try? db.each("SELECT f.id, v.vector FROM files f LEFT JOIN vectors v ON v.file_id = f.id AND v.model = ?", [.text(model)]) {
            c.set($0.int(0), VectorCodec.decode($0.blob(1)))
        }
        altCache = c
        altModel = model
        altVersion = v
    }

    /// Files with a vector from `model`, out of all files.
    public func coverage(model: String) -> (have: Int, total: Int) {
        let total = Int((try? db?.scalar("SELECT COUNT(*) FROM files")) ?? 0)
        var have = 0
        try? db?.each("SELECT COUNT(*) FROM vectors v JOIN files f ON f.id = v.file_id WHERE v.model = ?", [.text(model)]) { have = Int($0.int(0)) }
        return (have, total)
    }

    /// Up to `limit` files without a vector from `model`, most recently handled first, with the text to embed.
    /// Works from the text already in the index: files are not read again.
    func missingVectors(model: String, chars: Int, limit: Int) -> [(id: Int64, key: Int64, doc: String)] {
        var out: [(Int64, Int64, String)] = []
        try? db?.each("""
            SELECT f.id, f.path, f.analysis, f.text FROM files f WHERE NOT EXISTS (SELECT 1 FROM vectors v WHERE v.model = ? AND v.file_id = f.id)
            ORDER BY f.added DESC, f.id DESC LIMIT ?
            """, [.text(model), .int(Int64(limit))]) { r in
            guard let blob = r.blob(2), let a = try? JSONDecoder().decode(Analysis.self, from: blob) else { return }
            let path = r.text(1), text = r.text(3)
            out.append((r.int(0), Self.docKey(a, path: path, text: text), Self.semanticDoc(a, path: path, text: text, chars: chars)))
        }
        return out
    }

    /// Store vectors made by `model` (nil vectors are skipped; the file stays keyword-only for this model).
    func storeVectors(model: String, _ items: [(id: Int64, key: Int64, vector: [Float]?)]) {
        guard let db else { return }
        try? db.transaction {
            for it in items {
                guard let v = it.vector else { continue }
                // The file may have changed or gone while it was embedded: keep the vector only if its text is the same.
                try db.run("""
                    INSERT OR REPLACE INTO vectors(file_id, model, doc_key, vector) SELECT id, ?, ?, ? FROM files WHERE id = ?
                    """, [.text(model), .int(it.key), .data(VectorCodec.encode(v)), .int(it.id)])
            }
        }
        if model == altModel { altVersion = -1 }
    }

    /// Mark files whose vector `model` could not make, so preparing does not retry them forever.
    func markUnembeddable(model: String, _ items: [(id: Int64, key: Int64)]) {
        guard let db else { return }
        try? db.transaction {
            for it in items { try db.run("INSERT OR REPLACE INTO vectors(file_id, model, doc_key, vector) SELECT id, ?, ?, x'' FROM files WHERE id = ?", [.text(model), .int(it.key), .int(it.id)]) }
        }
    }

    /// Remove every vector of `model` (and switch back to Apple's set if it was in use). Bytes freed in the index.
    @discardableResult
    public func removeVectors(model: String) -> Int64 {
        var bytes: Int64 = 0
        try? db?.each("SELECT COALESCE(SUM(LENGTH(vector)), 0) FROM vectors WHERE model = ?", [.text(model)]) { bytes = $0.int(0) }
        if activeModelID() == model { activate(model: nil) }
        try? db?.run("DELETE FROM vectors WHERE model = ?", [.text(model)])
        altCache = VectorCache(); altModel = nil; altVersion = -1
        return bytes
    }

    /// Bytes the vectors of `model` take in the index.
    public func vectorBytes(model: String) -> Int64 {
        var bytes: Int64 = 0
        try? db?.each("SELECT COALESCE(SUM(LENGTH(vector)), 0) FROM vectors WHERE model = ?", [.text(model)]) { bytes = $0.int(0) }
        return bytes
    }

    /// The text a file's meaning vector is made from (models other than Apple's: more of the text).
    static func semanticDoc(_ a: Analysis, path: String, text: String, chars: Int) -> String {
        let url = URL(fileURLWithPath: path)
        let isImage = UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true
        let picture = isImage && a.kind != .screenshot ? "Photo of " + (a.sceneLabels.isEmpty ? "a document" : a.sceneLabels.prefix(5).joined(separator: ", ")) : nil
        return [a.kind.label, picture, a.who, a.what, a.place, a.category, url.deletingPathExtension().lastPathComponent, String(text.prefix(chars))]
            .compactMap { $0 }.joined(separator: ". ")
    }

    // MARK: Privacy: forget, erase, exclude

    /// Remove one file's rows, passages and vectors.
    public func forget(_ url: URL) {
        try? db?.run("DELETE FROM files WHERE path = ?", [.text(Self.storedPath(url))])
        try? db?.run("DELETE FROM extractions WHERE path = ?", [.text(Self.storedPath(url))])
        invalidate()
    }

    /// Remove everything indexed inside a folder.
    public func forget(folder: URL) {
        let p = Self.storedPath(folder)
        try? db?.run("DELETE FROM files WHERE path LIKE ? ESCAPE '\\' OR folder = ?", [.text(Self.likePrefix(p)), .text(p)])
        try? db?.run("DELETE FROM extractions WHERE path LIKE ? ESCAPE '\\'", [.text(Self.likePrefix(p))])
        invalidate()
    }

    /// Delete the whole index (and the 0.1 backup), leaving an empty one.
    public func erase() {
        try? db?.exec("DELETE FROM vectors; DELETE FROM chunks; DELETE FROM files; DELETE FROM chunks_fts; DELETE FROM extractions; VACUUM")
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

    /// Fingerprint of what a file's meaning vectors were made from (path, analysis, stored text).
    static func docKey(_ a: Analysis, path: String, text: String) -> Int64 {
        var h: UInt64 = 0xcbf29ce484222325
        for s in [semanticDoc(a, path: path, text: text, chars: 4000)] { for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 } }
        return Int64(bitPattern: h)
    }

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
    /// NLEmbedding is not documented as thread-safe, and files are now embedded in parallel:
    /// each call borrows its own instance from a small pool (one per concurrent caller, made on first need).
    nonisolated(unsafe) private static var pool: [NLEmbedding] = []
    private static let lock = NSLock()
    nonisolated(unsafe) private static var unavailable = false

    static func vector(_ s: String) -> [Float]? {
        lock.lock()
        if unavailable { lock.unlock(); return nil }
        var m = pool.popLast()
        lock.unlock()
        if m == nil { m = NLEmbedding.sentenceEmbedding(for: .english) }
        guard let m else { lock.lock(); unavailable = true; lock.unlock(); return nil }
        defer { lock.lock(); pool.append(m); lock.unlock() }
        guard let v = m.vector(for: String(s.prefix(1000))) else { return nil }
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
