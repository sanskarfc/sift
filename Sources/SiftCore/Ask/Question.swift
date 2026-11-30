import Foundation

/// A question read into filters and an intent, deterministically (no model).
public struct Question: Sendable {
    public enum Intent: String, Codable, Sendable {
        /// "how much did I spend…": sum amounts, grouped by currency.
        case total
        /// "how many receipts…"
        case count
        /// "when is my flight…": the document's date.
        case when
        /// "my latest invoice", "first payslip"
        case latest, earliest
        /// "list my bills", "which files…"
        case list
        /// Anything else: quote the passage that answers it.
        case find
    }

    public var text: String
    public var intent: Intent
    public var kinds: Set<DocKind> = []
    /// A sender/issuer Sift has seen, named in the question.
    public var who: String?
    public var from: Date?
    public var to: Date?
    /// "November 2026", for answers.
    public var period: String?
    /// True for "next", "upcoming" or "when is…" (future tense).
    public var upcoming = false
    /// Remaining content words; every one must be found in a file for it to count.
    public var terms: [String] = []
    /// The words naming what is asked for ("seat" in "which seat do I have on the Tokyo flight").
    public var focus: [String] = []
    /// True when the answer is a value (a number, code, date or amount) rather than a sentence.
    public var wantsValue = false
    /// "when is my phone bill due", "pay by": the due date rather than the document's own date.
    public var asksDue = false
}

public enum QuestionParser {
    static let kindWords: [String: DocKind] = [
        "receipt": .receipt, "receipts": .receipt, "bill": .bill, "bills": .bill, "invoice": .invoice, "invoices": .invoice,
        "statement": .statement, "statements": .statement, "payslip": .payslip, "payslips": .payslip, "contract": .contract,
        "contracts": .contract, "letter": .letter, "letters": .letter, "resume": .resume, "résumé": .resume, "screenshot": .screenshot,
        "screenshots": .screenshot, "photo": .photo, "photos": .photo, "itinerary": .itinerary,
    ]

    /// Question words that carry no content of their own.
    static let filler: Set<String> = [
        "the", "a", "an", "to", "of", "for", "my", "me", "i", "we", "our", "you", "your", "from", "in", "on", "at", "by", "with", "and", "or",
        "that", "this", "these", "those", "is", "are", "was", "were", "be", "been", "will", "do", "does", "did", "have", "has", "had",
        "what", "whats", "what's", "when", "where", "which", "who", "whom", "how", "much", "many", "any", "all", "there", "it", "its",
        "show", "find", "list", "tell", "give", "get", "got", "need", "know", "about", "file", "files", "document", "documents",
        "spend", "spent", "spending", "pay", "paid", "paying", "cost", "costs", "total", "sum", "number", "count", "amount", "date",
        "latest", "last", "recent", "newest", "first", "earliest", "oldest", "next", "upcoming", "so", "far", "altogether", "overall",
        "leave", "leaves", "depart", "departs", "start", "starts", "happen", "happening", "due", "owe", "name", "details", "info",
        "information", "please", "most", "least", "use", "used", "using", "can", "could", "would", "should", "day", "time", "s", "month", "year", "ago", "since", "between",
    ]

    static let months = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]
    static let monthShort = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
    static let genericNameWords: Set<String> = ["the", "cloud", "services", "service", "energy", "live", "ltd", "inc", "llp", "llc", "company", "group", "bank", "store"]

    /// Light suffix stripping so "offered" finds "offer" (the index itself uses Porter stemming).
    static func stem(_ w: String) -> String {
        guard w.count > 5, w.allSatisfy(\.isLetter) else { return w }
        for suffix in ["ing", "ed"] where w.hasSuffix(suffix) { return String(w.dropLast(suffix.count)) }
        return w
    }

    public static func parse(_ raw: String, senders: [String] = [], now: Date = Date(), calendar: Calendar = .init(identifier: .gregorian)) -> Question {
        let q = raw.lowercased().replacingOccurrences(of: "’", with: "'")
        let words = q.split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map { String($0).replacingOccurrences(of: "'s", with: "") }
        var consumed = Set<Int>()

        func has(_ phrase: String) -> Bool { (" " + words.joined(separator: " ") + " ").contains(" " + phrase + " ") }

        let intent: Question.Intent
        if has("how many") || has("number of") || words.first == "count" { intent = .count }
        else if has("how much") || ["spend", "spent", "total", "sum", "cost", "costs"].contains(where: { words.contains($0) }) { intent = .total }
        else if words.first == "when" || has("what date") || has("which day") || has("what day") { intent = .when }
        else if ["latest", "newest", "recent"].contains(where: { words.contains($0) }) || has("my last") || has("the last") { intent = .latest }
        else if ["earliest", "oldest"].contains(where: { words.contains($0) }) || has("my first") || has("the first") { intent = .earliest }
        else if words.first == "list" || has("show all") || has("all my") || words.first == "which" && words.contains(where: { $0.hasSuffix("s") && kindWords[$0] != nil }) { intent = .list }
        else { intent = .find }

        var question = Question(text: raw, intent: intent)
        question.upcoming = words.contains("next") || words.contains("upcoming") || (intent == .when && (words.contains("is") || words.contains("are") || words.contains("will")))

        // Kinds ("boarding pass" first, as two words).
        for (i, w) in words.enumerated() {
            if w == "boarding", i + 1 < words.count, words[i + 1] == "pass" || words[i + 1] == "passes" {
                question.kinds.insert(.boardingPass); consumed.formUnion([i, i + 1])
            } else if let k = kindWords[w] { question.kinds.insert(k); consumed.insert(i) }
        }

        // Sender: the longest known name whose distinctive word appears.
        var best: (name: String, tokens: Set<Int>, score: Int)?
        for s in senders {
            let toks = s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
            guard let key = toks.first(where: { $0.count >= 3 && !genericNameWords.contains($0) }) else { continue }
            guard let at = words.firstIndex(of: key) else { continue }
            var idx: Set<Int> = [at]
            for t in toks { if let j = words.firstIndex(of: t) { idx.insert(j) } }
            if idx.count > (best?.score ?? 0) { best = (s, idx, idx.count) }
        }
        if let b = best { question.who = b.name; consumed.formUnion(b.tokens) }

        // Dates.
        let year = calendar.component(.year, from: now), month = calendar.component(.month, from: now)
        func monthRange(_ m: Int, _ y: Int) -> (Date, Date)? {
            guard let a = calendar.date(from: DateComponents(year: y, month: m, day: 1)),
                  let b = calendar.date(byAdding: .month, value: 1, to: a) else { return nil }
            return (a, b)
        }
        func yearRange(_ y: Int) -> (Date, Date)? {
            guard let a = calendar.date(from: DateComponents(year: y, month: 1, day: 1)), let b = calendar.date(from: DateComponents(year: y + 1, month: 1, day: 1)) else { return nil }
            return (a, b)
        }
        let monthNames = DateFormatter().monthSymbols ?? []
        for (i, w) in words.enumerated() {
            var m = months.firstIndex(of: w).map { $0 + 1 }
            if m == nil, w != "may", let s = monthShort.firstIndex(of: w) { m = s + 1 }
            if let m {
                var y: Int
                if i + 1 < words.count, let explicit = Int(words[i + 1]), (1990...2100).contains(explicit) { y = explicit; consumed.insert(i + 1) }
                else { y = m <= month + 2 ? year : year - 1 }
                if let r = monthRange(m, y) {
                    question.from = r.0; question.to = r.1
                    question.period = "\(monthNames.indices.contains(m - 1) ? monthNames[m - 1] : months[m - 1].capitalized) \(y)"
                    consumed.insert(i)
                }
            } else if let y = Int(w), (1990...2100).contains(y), question.from == nil, let r = yearRange(y) {
                question.from = r.0; question.to = r.1; question.period = String(y); consumed.insert(i)
            }
        }
        if question.from == nil {
            if has("this month"), let r = monthRange(month, year) { question.from = r.0; question.to = r.1; question.period = "this month" }
            else if has("last month") {
                let (m, y) = month == 1 ? (12, year - 1) : (month - 1, year)
                if let r = monthRange(m, y) { question.from = r.0; question.to = r.1; question.period = "last month" }
            } else if has("this year"), let r = yearRange(year) { question.from = r.0; question.to = r.1; question.period = "this year" }
            else if has("last year"), let r = yearRange(year - 1) { question.from = r.0; question.to = r.1; question.period = "last year" }
        }

        // Whatever is left is what the files must mention.
        for (i, w) in words.enumerated() where !consumed.contains(i) && !filler.contains(w) && w.count > 1 && !months.contains(w) {
            if ["this", "last"].contains(i > 0 ? words[i - 1] : ""), ["month", "year", "week"].contains(w) { continue }
            question.terms.append(stem(w))
        }
        // Focus: the noun phrase right after the question word, up to the first verb or preposition.
        let skip: Set<String> = ["is", "was", "are", "were", "the", "a", "an", "my", "our", "s"]
        let stoppers: Set<String> = ["for", "on", "to", "in", "at", "of", "from", "does", "do", "did", "is", "was", "are", "were", "have", "has", "will", "my", "i"]
        if let qi = words.firstIndex(where: { ["what", "which", "who", "where"].contains($0) }) {
            var i = qi + 1
            while i < words.count, skip.contains(words[i]) { i += 1 }
            while i < words.count, !stoppers.contains(words[i]) {
                let t = stem(words[i])
                if question.terms.contains(t) { question.focus.append(t) }
                i += 1
            }
        }
        let valueWords: Set<String> = ["number", "no", "id", "code", "reference", "pnr", "seat", "gate", "time", "price", "amount", "account", "confirmation", "date", "budget"]
        question.wantsValue = words.contains { valueWords.contains($0) }
        question.asksDue = words.contains("due") || words.contains("deadline") || has("pay by") || has("to pay")
        return question
    }
}
