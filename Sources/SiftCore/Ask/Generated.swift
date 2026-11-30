import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// A model that writes prose from passages Sift retrieved. Its output is always checked by `Verifier` before use.
public protocol AnswerWriter: Sendable {
    /// Shown as "Written by <label>".
    var label: String { get }
    func answer(question: String, passages: [String]) async -> String?
    func summarize(_ text: String, sentences: Int) async -> String?
}

enum WriterPrompts {
    static let answer = """
        Answer the question using only the numbered passages from the user's own files. \
        Copy names, numbers and dates exactly as written in the passages. \
        If the passages do not answer the question, reply exactly: NOT FOUND. Reply in one or two short sentences.
        """
    static let summary = """
        Summarise the document in plain sentences, using only facts written in it. \
        Copy names, numbers and dates exactly as written. No bullet points, no preamble.
        """
    static func user(_ question: String, _ passages: [String]) -> String {
        passages.enumerated().map { "[\($0.offset + 1)] \($0.element)" }.joined(separator: "\n\n") + "\n\nQuestion: \(question)"
    }
}

#if canImport(FoundationModels)
/// Apple's on-device model (macOS 26+).
@available(macOS 26, *)
public struct AppleIntelligenceWriter: AnswerWriter {
    public init() {}
    public var label: String { "Apple Intelligence" }

    public func answer(question: String, passages: [String]) async -> String? {
        let s = LanguageModelSession(instructions: WriterPrompts.answer)
        return try? await s.respond(to: WriterPrompts.user(question, passages.map { String($0.prefix(1200)) })).content
    }

    public func summarize(_ text: String, sentences: Int) async -> String? {
        let s = LanguageModelSession(instructions: WriterPrompts.summary)
        return try? await s.respond(to: "In at most \(sentences) sentences:\n\n" + String(text.prefix(6000))).content
    }
}
#endif

/// The Sift Model (or any OpenAI-compatible local server) on 127.0.0.1.
public struct LocalModelWriter: AnswerWriter {
    public var endpoint: URL
    public var model: String
    public init(endpoint: URL, model: String = "local") { self.endpoint = endpoint; self.model = model }
    public var label: String { "Sift Model" }

    func chat(_ system: String, _ user: String) async -> String? {
        let body: [String: Any] = ["model": model, "temperature": 0, "max_tokens": 300,
                                   "messages": [["role": "system", "content": system], ["role": "user", "content": user]]]
        var req = URLRequest(url: endpoint.appendingPathComponent("chat/completions"))
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let content = ((obj["choices"] as? [[String: Any]])?.first?["message"] as? [String: Any])?["content"] as? String else { return nil }
        return content.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public func answer(question: String, passages: [String]) async -> String? {
        await chat(WriterPrompts.answer, WriterPrompts.user(question, passages.map { String($0.prefix(1200)) }))
    }

    public func summarize(_ text: String, sentences: Int) async -> String? {
        await chat(WriterPrompts.summary, "In at most \(sentences) sentences:\n\n" + String(text.prefix(6000)))
    }
}

public enum Writers {
    /// The writer the settings ask for, if it can run now: Apple Intelligence (engine "apple") or the Sift Model (engine "local").
    /// Nil with the built-in engine or when generation is switched off; Ask and Summarise then stay extractive.
    public static func available(settings: Settings) async -> AnswerWriter? {
        guard settings.intelligence.generateAnswers else { return nil }
        #if canImport(FoundationModels)
        if settings.engine == "apple", #available(macOS 26, *), AppleIntelligenceRefiner.isAvailable { return AppleIntelligenceWriter() }
        #endif
        if settings.engine == "local", let u = URL(string: settings.localModelEndpoint) {
            if await LocalModelRefiner(endpoint: u).isReachable() { return LocalModelWriter(endpoint: u) }
        }
        return nil
    }
}

/// Checks generated text against its sources: every number, date and proper name must be written in them.
public enum Verifier {
    static let numberRegex = try! NSRegularExpression(pattern: #"\d[\d,]*(?:\.\d+)?"#)
    static let common: Set<String> = [
        "i", "the", "your", "you", "on", "in", "at", "it", "this", "that", "there", "from", "to", "for", "total", "yes", "no", "a", "an",
        "and", "but", "not", "found", "according", "based", "passage", "passages", "document", "file", "summary", "he", "she", "they",
        "we", "his", "her", "their", "its", "my", "our", "if", "as", "by", "with", "of", "is", "was", "are", "were", "be",
        "what", "when", "where", "which", "who", "how", "here", "these", "those", "please", "sure", "sorry", "unfortunately", "however", "also",
        "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december",
        "jan", "feb", "mar", "apr", "jun", "jul", "aug", "sep", "sept", "oct", "nov", "dec",
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "mon", "tue", "wed", "thu", "fri", "sat", "sun",
    ]

    static func numbers(_ s: String) -> Set<String> {
        let ns = s as NSString
        return Set(numberRegex.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { normalize(ns.substring(with: $0.range)) })
    }

    static func normalize(_ n: String) -> String {
        var t = n.replacingOccurrences(of: ",", with: "")
        if t.contains(".") { while t.hasSuffix("0") { t.removeLast() }; if t.hasSuffix(".") { t.removeLast() } }
        while t.count > 1 && t.hasPrefix("0") && !t.hasPrefix("0.") { t.removeFirst() }
        return t
    }

    static func day(_ d: Date) -> String { Format.date(d) }

    /// Facts in `text` that no source supports (empty means it checks out).
    public static func unsupported(_ text: String, sources: [String], question: String = "") -> [String] {
        let all = sources.joined(separator: "\n")
        let lowerAll = (all + "\n" + question).lowercased()
        var problems: [String] = []
        // Dates first, then strip them so "2026-11-16" isn't read as three numbers.
        var rest = text
        let sourceDays = Set(Parse.dates(in: all).map { day($0.0) })
        for (d, s) in Parse.dates(in: text) {
            if !sourceDays.contains(day(d)) { problems.append("date \(s)") }
            rest = rest.replacingOccurrences(of: s, with: " ")
        }
        let known = numbers(all).union(numbers(question))
        for n in numbers(rest) where !known.contains(n) { problems.append("number \(n)") }
        // Proper names: capitalised words that aren't sentence starts.
        for sentence in Sentences.split(rest) {
            let words = sentence.split { !$0.isLetter && !$0.isNumber && $0 != "'" && $0 != "-" }.map(String.init)
            for w in words where w.count >= 3 && w.first?.isUppercase == true {
                let l = w.lowercased()
                if common.contains(l) || lowerAll.contains(l) { continue }
                problems.append("name \(w)")
            }
        }
        return problems
    }
}
