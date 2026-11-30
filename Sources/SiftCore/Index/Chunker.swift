import Foundation
import PDFKit
import UniformTypeIdentifiers

/// One line inside a stored passage, with where it sits on its page (normalized, origin top-left).
public struct PassageLine: Codable, Hashable, Sendable {
    public var text: String
    public var box: [Double]?

    public var rect: CGRect? { box.flatMap { $0.count == 4 ? CGRect(x: $0[0], y: $0[1], width: $0[2], height: $0[3]) : nil } }

    init(_ l: TextLine) {
        text = l.text
        let b = l.box
        box = [b.minX, b.minY, b.width, b.height].map { (Double($0) * 1000).rounded() / 1000 }
    }

    init(text: String, box: [Double]?) { self.text = text; self.box = box }
}

/// A passage of a file's text: the unit Sift retrieves and cites.
public struct Passage: Hashable, Sendable {
    public var path: String
    /// Page index (0-based). -1 is the file's header passage (name, kind, labels), never cited.
    public var page: Int
    /// Start and end in seconds for recordings (wave 3).
    public var t0: Double?
    public var t1: Double?
    public var text: String
    public var lines: [PassageLine]
    /// BM25-derived rank from the full-text index (higher is better), when retrieved by search.
    public var rank: Double = 0
}

/// Reads all of a file's text (not just what naming needed) and cuts it into passages.
enum Chunker {
    /// Full text is stored up to this many characters per file.
    static let maxCharacters = 200_000
    /// Target passage size.
    static let chunkCharacters = 700

    /// Every line of the file, reading past the naming limits (all PDF pages, the whole text file).
    static func fullLines(_ x: Extraction) -> [TextLine] {
        var lines = x.lines
        let ext = x.url.pathExtension.lowercased()
        if x.type?.conforms(to: .pdf) == true {
            let all = x.allPDFLines ?? pdfLines(x.url)
            if all.reduce(0, { $0 + $1.text.count }) > lines.reduce(0, { $0 + $1.text.count }) { lines = all }
        } else if x.type?.conforms(to: .plainText) == true || x.type?.conforms(to: .sourceCode) == true || x.type?.conforms(to: .commaSeparatedText) == true || x.type?.conforms(to: .json) == true {
            if let data = try? Data(contentsOf: x.url, options: .mappedIfSafe) {
                let s = String(decoding: data.prefix(maxCharacters * 2), as: UTF8.self)
                let all = textLines(s)
                if all.count > lines.count { lines = all }
            }
        } else if ["rtf", "doc", "docx", "odt", "html", "htm", "webarchive"].contains(ext), lines.reduce(0, { $0 + $1.text.count }) >= 6000 {
            if let a = try? NSAttributedString(url: x.url, options: [:], documentAttributes: nil) { lines = textLines(a.string) }
        }
        if let t = x.transcript, !t.isEmpty {
            // Transcripts have no geometry; one line per sentence keeps quotes short.
            let sentences = Sentences.split(t)
            lines += sentences.enumerated().map { i, s in
                TextLine(text: s, box: CGRect(x: 0, y: Double(i) / Double(max(sentences.count, 1)), width: 1, height: 1 / Double(max(sentences.count, 1))), page: 0)
            }
        }
        var total = 0
        var capped: [TextLine] = []
        for l in lines {
            total += l.text.count
            if total > maxCharacters { break }
            capped.append(l)
        }
        return capped
    }

    static func pdfLines(_ url: URL) -> [TextLine] {
        guard let doc = PDFDocument(url: url) else { return [] }
        var out: [TextLine] = []
        var total = 0
        for i in 0..<doc.pageCount {
            guard let page = doc.page(at: i) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            guard bounds.width > 0, bounds.height > 0, let sel = page.selection(for: bounds) else { continue }
            for line in sel.selectionsByLine() {
                guard let s = line.string?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { continue }
                let b = line.bounds(for: page)
                let r = CGRect(x: (b.minX - bounds.minX) / bounds.width, y: 1 - (b.maxY - bounds.minY) / bounds.height,
                               width: b.width / bounds.width, height: b.height / bounds.height)
                out.append(TextLine(text: s, box: r, page: i))
                total += s.count
            }
            if total > maxCharacters { break }
        }
        return out
    }

    static func textLines(_ s: String) -> [TextLine] {
        let parts = s.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let n = Double(max(parts.count, 1))
        return parts.enumerated().map { i, t in TextLine(text: t, box: CGRect(x: 0, y: Double(i) / n, width: 1, height: 1 / n), page: 0) }
    }

    /// Consecutive lines of one page, about `chunkCharacters` long.
    static func chunks(_ lines: [TextLine], path: String) -> [Passage] {
        var out: [Passage] = []
        var current: [TextLine] = []
        var size = 0
        func flush() {
            guard let first = current.first else { return }
            let ls = current.map(PassageLine.init)
            out.append(Passage(path: path, page: first.page, text: ls.map(\.text).joined(separator: "\n"), lines: ls))
            current.removeAll(); size = 0
        }
        for l in lines {
            if let last = current.last, last.page != l.page || size + l.text.count > chunkCharacters { flush() }
            current.append(l); size += l.text.count + 1
        }
        flush()
        return out
    }

    /// Words that describe the file itself, so "receipt photo" or "beach" match by name, kind and picture labels.
    static func header(_ a: Analysis, url: URL, originalName: String, labels: [String]) -> String {
        var media: [String] = []
        let type = UTType(filenameExtension: url.pathExtension.lowercased())
        if a.kind == .screenshot { media.append("screenshot") }
        else if type?.conforms(to: .image) == true { media += ["photo", "picture", "image"] }
        if type?.conforms(to: .pdf) == true { media.append("pdf") }
        if type?.conforms(to: .audio) == true { media += ["audio", "recording"] }
        if type?.conforms(to: .movie) == true { media.append("video") }
        let parts: [String?] = [url.deletingPathExtension().lastPathComponent, (originalName as NSString).deletingPathExtension,
                                a.kind.label, a.category, a.who, a.what, a.place, a.amount, labels.joined(separator: ", "), media.joined(separator: " ")]
        return parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// Sentence splitting shared by Ask and Summarise.
enum Sentences {
    static func split(_ s: String) -> [String] {
        var out: [String] = []
        s.enumerateSubstrings(in: s.startIndex..<s.endIndex, options: [.bySentences, .localized]) { sub, _, _, _ in
            if let t = sub?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty { out.append(t) }
        }
        return out
    }
}
