import Foundation

/// A rule written as a sentence: "When [From] [is] [Lumen Studio] file under [Work/Clients/Lumen]".
public struct Rule: Codable, Hashable, Identifiable, Sendable {
    public enum Section: String, Codable, CaseIterable, Sendable { case names, routes, ignore }

    public enum Subject: String, Codable, CaseIterable, Sendable {
        case from, kind, category, nameContains, textContains, amountOver, amountUnder, olderThanDays, inFolder
        public var label: String {
            switch self {
            case .from: "From"
            case .kind: "Kind"
            case .category: "Category"
            case .nameContains: "Name contains"
            case .textContains: "Text contains"
            case .amountOver: "Amount over"
            case .amountUnder: "Amount under"
            case .olderThanDays: "Older than (days)"
            case .inFolder: "In folder"
            }
        }
    }

    public enum Action: Codable, Hashable, Sendable {
        /// Names: replace the matched sender with this text.
        case callAs(String)
        /// Routes: file under this folder (may be nested, "Work/Clients/Lumen").
        case fileUnder(String)
        /// Routes: use this template instead of the default.
        case nameWith(String)
        case moveToTrash
        /// Ignore: don't rename or move.
        case leaveAlone
        /// Ignore: sort but keep the name.
        case neverRename
    }

    /// One more thing a file must match ("and over $500").
    public struct Condition: Codable, Hashable, Sendable {
        public var subject: Subject
        public var value: String
        public init(_ subject: Subject, _ value: String) { self.subject = subject; self.value = value }
    }

    public var id = UUID()
    public var section: Section
    public var subject: Subject
    public var value: String
    public var action: Action
    public var enabled = true
    /// AND conditions: every one must match too.
    public var also: [Condition] = []

    public init(section: Section, subject: Subject, value: String, action: Action, enabled: Bool = true, also: [Condition] = []) {
        self.section = section; self.subject = subject; self.value = value; self.action = action; self.enabled = enabled; self.also = also
    }

    enum CodingKeys: String, CodingKey { case id, section, subject, value, action, enabled, also }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        section = try c.decode(Section.self, forKey: .section)
        subject = try c.decode(Subject.self, forKey: .subject)
        value = try c.decode(String.self, forKey: .value)
        action = try c.decode(Action.self, forKey: .action)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        enabled = (try? c.decodeIfPresent(Bool.self, forKey: .enabled)) ?? true
        also = (try? c.decodeIfPresent([Condition].self, forKey: .also)) ?? []
    }

    /// The rule as a sentence ("When from is “Lumen” and amount over “500”, file under Work/Big invoices.").
    public var sentence: String {
        func cond(_ s: Subject, _ v: String) -> String {
            switch s {
            case .amountOver, .amountUnder, .olderThanDays: "\(s.label.lowercased()) \(v)"
            default: "\(s.label.lowercased()) is \u{201C}\(v)\u{201D}"
            }
        }
        let when = ([cond(subject, value)] + also.map { cond($0.subject, $0.value) }).joined(separator: " and ")
        let what: String
        switch action {
        case .callAs(let n): what = "call it \u{201C}\(n)\u{201D}"
        case .fileUnder(let f): what = "file under \(f)"
        case .nameWith(let t): what = "name it \(t)"
        case .moveToTrash: what = "move to the Trash"
        case .leaveAlone: what = "leave it alone"
        case .neverRename: what = "keep its name"
        }
        return "When \(when), \(what)."
    }

    public static func alias(_ from: String, to: String) -> Rule { Rule(section: .names, subject: .from, value: from, action: .callAs(to)) }
    public static func route(_ subject: Subject, _ value: String, to folder: String) -> Rule { Rule(section: .routes, subject: subject, value: value, action: .fileUnder(folder)) }
    public static func ignore(_ subject: Subject, _ value: String, rename: Bool = false) -> Rule {
        Rule(section: .ignore, subject: subject, value: value, action: rename ? .neverRename : .leaveAlone)
    }

    /// Folder this rule files into, if any.
    public var folder: String { if case .fileUnder(let f) = action { return f }; return "" }

    public func matches(_ a: Analysis, url: URL, text: String) -> Bool {
        Self.matches(subject, value, a, url: url, text: text) && also.allSatisfy { Self.matches($0.subject, $0.value, a, url: url, text: text) }
    }

    static func matches(_ subject: Subject, _ value: String, _ a: Analysis, url: URL, text: String) -> Bool {
        let v = value.trimmingCharacters(in: .whitespaces)
        guard !v.isEmpty || subject == .olderThanDays else { return false }
        switch subject {
        case .from: return (a.who ?? "").localizedCaseInsensitiveContains(v)
        case .kind: return a.kind.rawValue.caseInsensitiveCompare(v) == .orderedSame || a.kind.label.caseInsensitiveCompare(v) == .orderedSame
        case .category: return a.category.caseInsensitiveCompare(v) == .orderedSame
        case .nameContains: return url.lastPathComponent.localizedCaseInsensitiveContains(v)
        case .textContains: return text.localizedCaseInsensitiveContains(v)
        case .amountOver, .amountUnder:
            guard let amt = a.amount, let n = Parse.amount(in: amt)?.number, let limit = Double(v.filter { $0.isNumber || $0 == "." }) else { return false }
            return subject == .amountOver ? n > limit : n < limit
        case .olderThanDays:
            guard let days = Double(v), let d = (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate else { return false }
            return Date().timeIntervalSince(d) > days * 86400
        case .inFolder:
            let folder = URL(fileURLWithPath: (v as NSString).expandingTildeInPath).standardizedFileURL.path
            return url.standardizedFileURL.path.hasPrefix(folder + "/")
        }
    }
}

public enum RuleEngine {
    /// Apply enabled rules to a fresh proposal. First match wins within each section.
    public static func apply(_ rules: [Rule], to p: inout Proposal, text: String, settings: Settings) {
        let active = rules.filter(\.enabled)
        if let r = active.first(where: { $0.section == .ignore && $0.matches(p.analysis, url: p.source, text: text) }) {
            switch r.action {
            case .neverRename: p.newName = p.originalName
            default: p.newName = p.originalName; p.category = ""; p.included = false; p.analysis.reasons.append("A rule says to leave this file alone.")
            }
            p.leftAloneReason = .ignoredByRule
            p.analysis.reasons.append("Rule: never touch files \(r.subject.label.lowercased()) \u{201C}\(r.value)\u{201D}.")
            if case .leaveAlone = r.action { return }
        }
        if let r = active.first(where: { $0.section == .names && $0.matches(p.analysis, url: p.source, text: text) }), case .callAs(let name) = r.action {
            p.analysis.who = name
            p.analysis.reasons.append("Rule: call \u{201C}\(r.value)\u{201D} \u{201C}\(name)\u{201D}.")
            if p.newName != p.originalName { p.newName = Namer.name(for: p.analysis, original: p.source, settings: settings) }
        }
        for r in active where r.section == .routes && r.matches(p.analysis, url: p.source, text: text) {
            switch r.action {
            case .fileUnder(let f): p.category = f; p.analysis.category = f
            case .nameWith(let t):
                var s = settings; s.template = t
                p.newName = Namer.name(for: p.analysis, original: p.source, settings: s)
            case .moveToTrash: p.category = Proposal.trash
            default: continue
            }
            p.analysis.reasons.append("Rule: when \(r.subject.label.lowercased()) is \u{201C}\(r.value)\u{201D}" + r.also.map { " and \($0.subject.label.lowercased()) is \u{201C}\($0.value)\u{201D}" }.joined() + ".")
            break
        }
    }

    /// How many indexed files a rule would match ("Matches 14 files Sift has read.").
    public static func matchCount(_ rule: Rule, in files: [IndexedFile]) -> Int {
        files.filter { rule.matches($0.analysis, url: $0.url, text: $0.text) }.count
    }
}

/// Remembers corrections and suggests a rule after the same one is made three times.
public actor Learning {
    /// One instance per data directory (follows SIFT_DATA_DIR).
    public static var shared: Learning { PerDirectory.instance(of: Learning.self) { Learning(directory: $0) } }

    public struct Suggestion: Codable, Hashable, Identifiable, Sendable {
        public var id: String { "\(field.rawValue)|\(from)|\(to)" }
        public var field: Field
        public var from: String
        public var to: String
        public var count: Int
        public var rule: Rule {
            field == .who ? .alias(from, to: to) : .route(.kind, from, to: to)
        }
        public var sentence: String {
            field == .who ? "You changed \u{201C}\(from)\u{201D} to \u{201C}\(to)\u{201D} \(count) times." : "You moved \(from) files to \(to) \(count) times."
        }
    }

    struct State: Codable { var counts: [String: Suggestion] = [:]; var dismissed: Set<String> = [] }
    private var state: State
    private let file: URL

    public init(directory: URL = Settings.directory) {
        file = directory.appendingPathComponent("learning.json")
        state = (try? JSONDecoder().decode(State.self, from: Data(contentsOf: file))) ?? State()
    }

    /// Record that the user changed `field` from Sift's value to their own.
    public func corrected(_ field: Field, from: String, to: String) {
        guard !from.isEmpty, !to.isEmpty, from != to else { return }
        var s = Suggestion(field: field, from: from, to: to, count: 0)
        s.count = (state.counts[s.id]?.count ?? 0) + 1
        state.counts[s.id] = s
        save()
    }

    public func suggestions() -> [Suggestion] {
        state.counts.values.filter { $0.count >= 3 && !state.dismissed.contains($0.id) }.sorted { $0.count > $1.count }
    }

    public func dismiss(_ s: Suggestion) { state.dismissed.insert(s.id); save() }

    private func save() { try? JSONEncoder().encode(state).write(to: file, options: .atomic) }
}


/// What Sift understood from a sentence, always shown to the person before the rule is saved.
public struct RuleParse: Codable, Sendable {
    public var understood: Bool
    /// The rule, when understood.
    public var rule: Rule?
    /// Closest rule Sift could build when it didn't fully understand (placeholders where pieces are missing).
    public var nearest: Rule?
    /// "When from is “Lumen” and amount over 500, file under Work/Big invoices." or what was missing.
    public var message: String
}

/// Turns "anything from Lumen over $500 goes in Work/Big invoices" into a structured rule, deterministically.
/// No model is needed; an unclear sentence returns `understood: false` with the nearest rule and what's missing.
public enum RuleParser {
    static func re(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: "(?i)" + p) }

    // MARK: Entry

    public static func parse(_ input: String) -> RuleParse {
        var text = input.replacingOccurrences(of: "\u{201C}", with: "\"").replacingOccurrences(of: "\u{201D}", with: "\"")
            .replacingOccurrences(of: "\u{2018}", with: "'").replacingOccurrences(of: "\u{2019}", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".!")))
        while text.contains("  ") { text = text.replacingOccurrences(of: "  ", with: " ") }
        guard !text.isEmpty else { return fail("Write a rule, like \u{201C}invoices from Lumen go to Work/Lumen\u{201D}.", nearest: nil) }

        // Names: "call Nimbus Cloud Services as Nimbus".
        for p in [#"^(?:always\s+)?(?:call|treat|show)\s+(.+?)\s+as\s+(.+)$"#, #"^rename\s+(.+?)\s+(?:to|as)\s+([^{}]+)$"#, #"^(.+?)\s+should be (?:called|named)\s+(.+)$"#] {
            if let g = groups(re(p), text), let from = clean(g[0]), let to = clean(g[1]) {
                let r = Rule(section: .names, subject: .from, value: from, action: .callAs(to))
                return ok(r)
            }
        }

        // Actions, each leaving the part that says which files.
        var action: Rule.Action?
        var section = Rule.Section.routes
        var who = text
        var badFolder: String?
        let rules: [(String, (inout Rule.Action?, inout Rule.Section, [String]) -> String)] = [
            (#"^(?:name|rename|call)\s+(.+?)\s+(?:as|like|with|using)\s+(\{.*)$"#, { a, s, g in a = .nameWith(g[1].trimmingCharacters(in: .whitespaces)); s = .routes; return g[0] }),
            (#"^(?:don'?t|do not|never)\s+rename\s+(.+)$"#, { a, s, g in a = .neverRename; s = .ignore; return g[0] }),
            (#"^keep\s+(?:the\s+)?names?\s+(?:of\s+)?(.+)$"#, { a, s, g in a = .neverRename; s = .ignore; return g[0] }),
            (#"^(?:never\s+touch|don'?t\s+touch|do\s+not\s+touch|don'?t\s+(?:sort|move)|do\s+not\s+(?:sort|move)|never\s+(?:sort|move)|ignore|skip)\s+(.+)$"#, { a, s, g in a = .leaveAlone; s = .ignore; return g[0] }),
            (#"^leave\s+(.+?)\s+alone$"#, { a, s, g in a = .leaveAlone; s = .ignore; return g[0] }),
            (#"^(?:trash|delete|bin|throw away)\s+(.+)$"#, { a, s, g in a = .moveToTrash; s = .routes; return g[0] }),
            (#"^(?:move|send|put)\s+(.+?)\s+(?:to|in|into)\s+(?:the\s+)?(?:trash|bin)$"#, { a, s, g in a = .moveToTrash; s = .routes; return g[0] }),
            (#"^(.+?)\s+(?:should\s+)?(?:go|goes|move|moves|get\s+moved)\s+(?:to|in|into)\s+(?:the\s+)?(?:trash|bin)$"#, { a, s, g in a = .moveToTrash; s = .routes; return g[0] }),
            (#"^(?:put|move|file|sort|send|keep)\s+(.+?)\s+(?:in|into|to|under|inside)\s+(.+)$"#, { a, s, g in a = .fileUnder(g[1]); s = .routes; return g[0] }),
            (#"^(.+?)\s+(?:should\s+|must\s+|always\s+)?(?:go|goes|belong|belongs|move|moves|get\s+filed|are\s+filed|get\s+sorted|is\s+filed)\s+(?:in|into|to|under|inside)\s+(.+)$"#, { a, s, g in a = .fileUnder(g[1]); s = .routes; return g[0] }),
        ]
        for (p, apply) in rules {
            if let g = groups(re(p), text) { who = apply(&action, &section, g); break }
        }
        if case .fileUnder(let raw) = action {
            if let f = folder(raw) { action = .fileUnder(f) } else { badFolder = raw; action = nil }
        }

        let conditions = self.conditions(who)
        switch (conditions.isEmpty, action) {
        case (false, .some(let a)):
            var r = Rule(section: section, subject: conditions[0].subject, value: conditions[0].value, action: a)
            r.also = Array(conditions.dropFirst())
            return ok(r)
        case (false, nil):
            var r = Rule(section: .routes, subject: conditions[0].subject, value: conditions[0].value, action: .fileUnder("Folder"))
            r.also = Array(conditions.dropFirst())
            let why = badFolder.map { "\u{201C}\($0)\u{201D} isn't a folder inside the sorted folder (use a relative path like Work/Clients)." }
                ?? "Sift understood which files, but not what to do with them."
            return fail("Couldn't understand all of that. " + why + " Nearest: " + r.sentence, nearest: r)
        case (true, .some(let a)):
            let r = Rule(section: section, subject: .nameContains, value: "…", action: a)
            return fail("Couldn't understand which files you mean. Name a kind, sender, amount, age, word or folder. Nearest: " + r.sentence, nearest: r)
        case (true, nil):
            let r = nearestExample(text)
            return fail("Couldn't understand that. Nearest: " + r.sentence, nearest: r)
        }
    }

    static func ok(_ r: Rule) -> RuleParse { RuleParse(understood: true, rule: r, nearest: nil, message: r.sentence) }
    static func fail(_ m: String, nearest: Rule?) -> RuleParse { RuleParse(understood: false, rule: nil, nearest: nearest, message: m) }

    static func groups(_ r: NSRegularExpression, _ s: String) -> [String]? {
        let ns = s as NSString
        guard let m = r.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (1..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
    }

    /// Strip quotes, "the", trailing punctuation.
    static func clean(_ s: String) -> String? {
        var t = s.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".,;")))
        if t.count >= 2, let f = t.first, let l = t.last, (f == "\"" && l == "\"") || (f == "'" && l == "'") { t = String(t.dropFirst().dropLast()) }
        t = t.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? nil : t
    }

    /// A relative folder inside the sorted folder ("Work/Big invoices"), or nil.
    static func folder(_ raw: String) -> String? {
        guard var f = clean(raw) else { return nil }
        if f.lowercased().hasPrefix("the ") { f = String(f.dropFirst(4)) }
        if f.lowercased().hasSuffix(" folder") { f = String(f.dropLast(7)) }
        if f.lowercased().hasPrefix("folder ") { f = String(f.dropFirst(7)) }
        f = clean(f) ?? ""
        guard !f.isEmpty, !f.hasPrefix("/"), !f.hasPrefix("~"), !f.contains(".."), !f.contains("{") else { return nil }
        return f.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "/")
    }

    // MARK: Conditions

    static let stop = #"(?=\s+(?:over|under|above|below|more\s+than|less\s+than|greater\s+than|at\s+least|at\s+most|older\s+than|named|called|containing|mentioning|that|which|whose|with|in|from|and|or|sent|by)\b|$)"#
    static let amount = #"([$€£₹¥]?\s?\d[\d,]*(?:\.\d+)?\s?k?)"#
    static let quotedOrWords = #"("[^"]+"|'[^']+'|.+?)"#

    /// (subject, regex, value transform). Order matters: specific phrases before the general "from"/"in".
    static let patterns: [(Rule.Subject, NSRegularExpression, (String) -> String?)] = [
        (.amountOver, re(#"\b(?:over|above|more\s+than|greater\s+than|at\s+least|exceeding)\s+"# + amount), number),
        (.amountUnder, re(#"\b(?:under|below|less\s+than|at\s+most|cheaper\s+than)\s+"# + amount), number),
        (.olderThanDays, re(#"\bolder\s+than\s+(\d+\s*(?:days?|weeks?|months?|years?))\b"#), days),
        (.category, re(#"\b(?:in|from)\s+the\s+(\w+)\s+category\b"#), clean),
        (.inFolder, re(#"\b(?:in|inside|from)\s+(?:the\s+)?(?:folder\s+)?("[~/][^"]+"|[~/][^\s"]+)"#), clean),
        (.nameContains, re(#"\bwith\s+("[^"]+"|'[^']+'|\S+)\s+in\s+(?:the|their|its)\s+names?\b"#), clean),
        (.nameContains, re(#"\b(?:named|called|whose\s+names?\s+(?:contains?|includes?|has)|with\s+names?\s+containing|names?\s+contains?)\s+("[^"]+"|'[^']+'|\S+)"#), clean),
        (.textContains, re(#"\b(?:mentioning|containing|that\s+(?:mentions?|says?|contains?)|which\s+(?:mentions?|contains?)|with\s+the\s+words?|about)\s+"# + quotedOrWords + stop), clean),
        (.from, re(#"\b(?:from|sent\s+by|issued\s+by|by)\s+"# + quotedOrWords + stop), clean),
    ]

    /// Kind words, plural and singular, longest first.
    static let kindWords: [(String, DocKind)] = {
        var out: [(String, DocKind)] = []
        let extra: [DocKind: [String]] = [.boardingPass: ["boarding passes", "boarding pass"], .tax: ["tax documents", "tax forms", "tax document", "tax form", "taxes"],
                                          .resume: ["resumes", "résumés", "cvs", "resume", "cv"], .ebook: ["ebooks", "books", "ebook"], .audio: ["audio", "recordings", "voice memos"],
                                          .photo: ["photos", "pictures", "photo", "picture"], .video: ["videos", "movies", "video"], .image: ["images", "image"],
                                          .document: ["documents", "docs", "document"], .presentation: ["presentations", "slides", "decks", "presentation"],
                                          .spreadsheet: ["spreadsheets", "spreadsheet"], .installer: ["installers", "installer", "dmgs"], .archive: ["archives", "zips", "zip files", "archive"]]
        for k in DocKind.allCases where ![.other, .code].contains(k) {
            let word = k.label.lowercased()
            out += [(word + "s", k), (word, k)]
            out += (extra[k] ?? []).map { ($0, k) }
        }
        return out.sorted { $0.0.count > $1.0.count }
    }()

    static func number(_ s: String) -> String? {
        var t = s.lowercased().filter { $0.isNumber || $0 == "." || $0 == "k" }
        var mult = 1.0
        if t.hasSuffix("k") { mult = 1000; t.removeLast() }
        guard let v = Double(t.filter { $0 != "k" }) else { return nil }
        let n = v * mult
        return n.rounded() == n ? String(Int(n)) : String(n)
    }

    static func days(_ s: String) -> String? {
        let parts = s.lowercased().split(separator: " ", omittingEmptySubsequences: true)
        let digits = s.prefix { $0.isNumber }
        guard let n = Int(digits) else { return nil }
        let unit = parts.count > 1 ? String(parts[1]) : String(s.drop { $0.isNumber }).trimmingCharacters(in: .whitespaces)
        let per = unit.hasPrefix("week") ? 7 : unit.hasPrefix("month") ? 30 : unit.hasPrefix("year") ? 365 : 1
        return String(n * per)
    }

    /// Every condition in the "which files" part, in the order written.
    static func conditions(_ part: String) -> [Rule.Condition] {
        var rest = part
        var found: [(Int, Rule.Condition)] = []
        for (subject, regex, transform) in patterns {
            let ns = rest as NSString
            guard let m = regex.firstMatch(in: rest, range: NSRange(location: 0, length: ns.length)), let v = transform(ns.substring(with: m.range(at: 1))) else { continue }
            if found.contains(where: { $0.1.subject == subject }) { continue }
            found.append((m.range.location, Rule.Condition(subject, v)))
            rest = ns.replacingCharacters(in: m.range, with: String(repeating: " ", count: m.range.length))
        }
        // A kind word anywhere in what's left ("invoices", "boarding passes").
        let low = rest.lowercased()
        for (word, kind) in kindWords {
            guard let r = low.range(of: #"\b"# + NSRegularExpression.escapedPattern(for: word) + #"\b"#, options: .regularExpression) else { continue }
            found.append((low.distance(from: low.startIndex, to: r.lowerBound), Rule.Condition(.kind, kind.rawValue)))
            break
        }
        return found.sorted { $0.0 < $1.0 }.map(\.1)
    }

    // MARK: Nearest example

    static let examples = [
        "invoices from Lumen go to Work/Lumen", "anything from Lumen over $500 goes in Work/Big invoices", "screenshots older than 30 days go to the trash",
        "call Nimbus Cloud Services as Nimbus", "never touch files named budget", "don't rename photos", "receipts go to Finance/Receipts",
    ]

    static func nearestExample(_ text: String) -> Rule {
        let words = Set(text.lowercased().split { !$0.isLetter }.map(String.init))
        let best = examples.max { a, b in
            Set(a.lowercased().split { !$0.isLetter }.map(String.init)).intersection(words).count < Set(b.lowercased().split { !$0.isLetter }.map(String.init)).intersection(words).count
        } ?? examples[0]
        return parse(best).rule ?? Rule.route(.kind, "invoice", to: "Work")
    }
}
