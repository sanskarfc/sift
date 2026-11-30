import Foundation

/// A short summary whose every sentence links to the passage it came from.
public struct Summary: Codable, Sendable {
    public struct Sentence: Codable, Sendable {
        public var text: String
        /// The passage the sentence is taken from (extractive) or checked against (written).
        public var source: Citation
    }

    public var path: String
    public var name: String
    /// "extractive" (top sentences, verbatim) or "generated" (written by a model, each sentence verified).
    public var route: String
    /// "Key sentences", "Written by Apple Intelligence", "Written by Sift Model".
    public var routeLabel: String
    public var sentences: [Sentence]
    /// Why written sentences were set aside, when they were.
    public var notes: [String]

    public var text: String { sentences.map(\.text).joined(separator: " ") }

    enum CodingKeys: String, CodingKey {
        case path, name, route, sentences, notes
        case routeLabel = "route_label"
    }
}

public enum Summarizer {
    /// Summarise a file Sift has read (or reads now). Works with the built-in engine: without a writer, or when the
    /// writer's sentences can't be traced to the document, it picks the document's most central sentences.
    public static func summarize(_ url: URL, sentences n: Int = 3, index: SearchIndex = .shared, writer: AnswerWriter? = nil) async -> Summary {
        let url = url.standardizedFileURL
        var passages = await index.passages(for: url)
        if passages.isEmpty {
            let x = await Extractor.extract(url)
            var a = Analyzer.analyze(x)
            a.sceneLabels = x.imageLabels
            await index.observe(x, a, at: url)
            passages = await index.passages(for: url)
            if passages.isEmpty { passages = Chunker.chunks(Chunker.fullLines(x), path: url.path) }
        }
        let units = self.units(passages)
        var summary = Summary(path: url.path, name: url.lastPathComponent, route: "extractive", routeLabel: "Key sentences", sentences: [], notes: [])
        guard !units.isEmpty else { return summary }

        if let writer, let draft = await writer.summarize(passages.map(\.text).joined(separator: "\n"), sentences: n) {
            var kept: [Summary.Sentence] = []
            var dropped: [String] = []
            for s in Sentences.split(draft).prefix(n) {
                guard let (u, overlap) = units.map({ ($0, similarity(s, $0.text)) }).max(by: { $0.1 < $1.1 }), overlap >= 0.3 else {
                    dropped.append("“\(s)” has no matching passage"); continue
                }
                let problems = Verifier.unsupported(s, sources: [u.text, passages.map(\.text).joined(separator: "\n")])
                if problems.isEmpty { kept.append(.init(text: s, source: u.citation)) } else { dropped.append("“\(s)”: \(problems.joined(separator: ", "))") }
            }
            if !kept.isEmpty {
                summary.route = "generated"; summary.routeLabel = "Written by \(writer.label)"
                summary.sentences = kept; summary.notes = dropped
                return summary
            }
            summary.notes = dropped
        }
        summary.sentences = extract(units, n: n).map { .init(text: $0.text, source: $0.citation) }
        return summary
    }

    /// A sentence of the document with the lines it spans.
    struct Unit {
        var text: String
        var citation: Citation
        var order: Int
    }

    /// Sentences, rebuilt across wrapped lines and mapped back to their page and line boxes.
    static func units(_ passages: [Passage]) -> [Unit] {
        var out: [Unit] = []
        for p in passages {
            // Join a line into the previous one when it continues a sentence (no end punctuation, lowercase start).
            var paragraphs: [(text: String, lines: [PassageLine])] = []
            for l in p.lines {
                let t = l.text.trimmingCharacters(in: .whitespaces)
                if var last = paragraphs.last, let end = last.text.last, !".!?:".contains(end), t.first?.isLowercase == true {
                    last.text += " " + t; last.lines.append(l)
                    paragraphs[paragraphs.count - 1] = last
                } else {
                    paragraphs.append((t, [l]))
                }
            }
            for para in paragraphs {
                for s in Sentences.split(para.text) {
                    let spanned = para.lines.filter { line in s.localizedCaseInsensitiveContains(line.text) || line.text.localizedCaseInsensitiveContains(s) || overlapsWords(s, line.text) }
                    let rects = (spanned.isEmpty ? para.lines : spanned).compactMap(\.rect)
                    let union = rects.dropFirst().reduce(rects.first) { $0?.union($1) }
                    out.append(Unit(text: s, citation: Citation(path: p.path, page: p.page, quote: s, box: union.map(Ask.box)), order: out.count))
                }
            }
        }
        return out
    }

    static func overlapsWords(_ a: String, _ b: String) -> Bool {
        let wb = words(b)
        return !wb.isEmpty && Double(wb.intersection(words(a)).count) / Double(wb.count) > 0.6
    }

    static let stop: Set<String> = QuestionParser.filler.union(["will", "be", "has", "not", "but", "if", "as", "into", "than", "then", "they", "he", "she", "his", "her", "their", "them"])

    static func words(_ s: String) -> Set<String> {
        Set(s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 && !stop.contains($0) })
    }

    static func similarity(_ a: String, _ b: String) -> Double {
        let wa = words(a), wb = words(b)
        guard !wa.isEmpty, !wb.isEmpty else { return 0 }
        return Double(wa.intersection(wb).count) / Double(min(wa.count, wb.count))
    }

    /// The most central sentences (word frequency, favouring full sentences and early position), in document order.
    static func extract(_ units: [Unit], n: Int) -> [Unit] {
        var freq: [String: Double] = [:]
        for u in units { for w in words(u.text) { freq[w, default: 0] += 1 } }
        let top = freq.values.max() ?? 1
        var seen = Set<String>()
        let scored = units.compactMap { u -> (Unit, Double)? in
            let ws = words(u.text)
            guard ws.count >= 2, seen.insert(u.text.lowercased()).inserted else { return nil }
            let centrality = ws.reduce(0) { $0 + (freq[$1] ?? 0) / top } / Double(ws.count).squareRoot()
            let wordCount = u.text.split(separator: " ").count
            let shape = (u.text.last.map { ".!?".contains($0) } ?? false ? 1.3 : 1) * (wordCount >= 5 && wordCount <= 45 ? 1.2 : 0.8)
            let position = 1 + 0.3 / Double(1 + u.order)
            return (u, centrality * shape * position)
        }
        return scored.sorted { $0.1 > $1.1 }.prefix(n).map(\.0).sorted { $0.order < $1.order }
    }
}
