import Foundation
import NaturalLanguage

public struct IndexedFile: Codable, Hashable, Identifiable, Sendable {
    public var id: String { path }
    public var path: String
    public var originalName: String
    public var analysis: Analysis
    public var text: String
    public var vector: [Float]?
    public var added = Date()
    public var url: URL { URL(fileURLWithPath: path) }
}

public struct SearchHit: Identifiable, Sendable {
    public var id: String { file.path }
    public var file: IndexedFile
    public var score: Double
    public var snippet: String
    /// Share of query words found in the file (0–1).
    public var keywordScore: Double = 0
    /// Meaning similarity (0–1).
    public var semanticScore: Double = 0
    /// True when the match is by meaning only (no query word appears): show under "Related".
    public var isRelated: Bool { keywordScore == 0 }
}

/// On-device meaning search over everything Sift has read.
public actor SearchIndex {
    /// One instance per data directory (follows SIFT_DATA_DIR).
    public static var shared: SearchIndex { PerDirectory.instance(of: SearchIndex.self) { SearchIndex(directory: $0) } }
    private let store: SharedFile<[String: IndexedFile]>
    /// Changes not yet flushed (nil value = removed).
    private var pending: [String: IndexedFile?] = [:]

    /// Disk state (refreshed when another Sift process wrote it) with unflushed changes on top.
    private var files: [String: IndexedFile] {
        store.reloadIfChanged()
        var f = store.value
        for (k, v) in pending { f[k] = v }
        return f
    }

    public init(directory: URL = Settings.directory) {
        store = SharedFile(directory.appendingPathComponent("index.json"), empty: [:])
    }

    public var count: Int { files.count }

    /// Called for every file Sift reads (scans included, not only sorted files). W1 fills this in.
    public func observe(_ x: Extraction, _ a: Analysis, at url: URL) {}

    public func record(_ a: Analysis, text: String, at url: URL, originalName: String) {
        let doc = Self.describe(a, name: url.deletingPathExtension().lastPathComponent, text: text)
        let entry = IndexedFile(path: url.standardizedFileURL.path, originalName: originalName, analysis: a,
                                text: String(text.prefix(4000)), vector: Embedder.vector(doc))
        pending[entry.path] = .some(entry)
    }

    public func moved(from: URL, to: URL) {
        guard var e = files[from.standardizedFileURL.path] else { return }
        pending[from.standardizedFileURL.path] = .some(nil)
        e.path = to.standardizedFileURL.path
        pending[e.path] = .some(e)
    }

    public func entry(for url: URL) -> IndexedFile? { files[url.standardizedFileURL.path] }

    public func flush() {
        guard !pending.isEmpty else { return }
        let changes = pending
        store.update { f in for (k, v) in changes { f[k] = v } }
        pending.removeAll()
    }

    public func search(_ query: String, limit: Int = 40) -> [SearchHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        let qv = Embedder.vector(q)
        let terms = Self.terms(q)
        var hits: [SearchHit] = []
        let fm = FileManager.default
        for f in files.values where fm.fileExists(atPath: f.path) {
            let hay = (f.url.lastPathComponent + " " + f.originalName + " " + f.analysis.category + " " + f.analysis.kind.label + " " + f.text).lowercased()
            var matched = 0.0
            for t in terms {
                if hay.contains(t) { matched += 1 }
                else if let syn = Self.synonyms[t], syn.contains(where: { hay.contains($0) }) { matched += 0.8 }
            }
            let keyword = terms.isEmpty ? 0 : matched / Double(terms.count)
            var semantic = 0.0
            if let qv, let v = f.vector { semantic = Double(Embedder.cosine(qv, v)) }
            let score = keyword * 0.65 + max(0, semantic - 0.2) * 0.9
            guard score > 0.25 else { continue }
            hits.append(SearchHit(file: f, score: score, snippet: Self.snippet(f.text, terms: terms), keywordScore: keyword, semanticScore: max(0, semantic)))
        }
        return Array(hits.sorted { $0.score > $1.score }.prefix(limit))
    }

    public func recent(limit: Int = 30) -> [IndexedFile] {
        let fm = FileManager.default
        return Array(files.values.filter { fm.fileExists(atPath: $0.path) }.sorted { $0.added > $1.added }.prefix(limit))
    }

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

    static func describe(_ a: Analysis, name: String, text: String) -> String {
        [a.kind.label, a.who, a.what, a.place, a.category, name, String(text.prefix(300))].compactMap { $0 }.joined(separator: ". ")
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

enum Embedder {
    nonisolated(unsafe) static let model = NLEmbedding.sentenceEmbedding(for: .english)

    static func vector(_ s: String) -> [Float]? {
        guard let m = model, let v = m.vector(for: String(s.prefix(1000))) else { return nil }
        return v.map { Float($0) }
    }

    static func cosine(_ a: [Float], _ b: [Float]) -> Float {
        guard a.count == b.count else { return 0 }
        var dot: Float = 0, na: Float = 0, nb: Float = 0
        for i in a.indices { dot += a[i] * b[i]; na += a[i] * a[i]; nb += b[i] * b[i] }
        return na == 0 || nb == 0 ? 0 : dot / (na.squareRoot() * nb.squareRoot())
    }
}
