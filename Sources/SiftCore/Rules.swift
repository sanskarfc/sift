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

    public var id = UUID()
    public var section: Section
    public var subject: Subject
    public var value: String
    public var action: Action
    public var enabled = true

    public init(section: Section, subject: Subject, value: String, action: Action, enabled: Bool = true) {
        self.section = section; self.subject = subject; self.value = value; self.action = action; self.enabled = enabled
    }

    public static func alias(_ from: String, to: String) -> Rule { Rule(section: .names, subject: .from, value: from, action: .callAs(to)) }
    public static func route(_ subject: Subject, _ value: String, to folder: String) -> Rule { Rule(section: .routes, subject: subject, value: value, action: .fileUnder(folder)) }
    public static func ignore(_ subject: Subject, _ value: String, rename: Bool = false) -> Rule {
        Rule(section: .ignore, subject: subject, value: value, action: rename ? .neverRename : .leaveAlone)
    }

    /// Folder this rule files into, if any.
    public var folder: String { if case .fileUnder(let f) = action { return f }; return "" }

    public func matches(_ a: Analysis, url: URL, text: String) -> Bool {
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
            p.analysis.reasons.append("Rule: when \(r.subject.label.lowercased()) is \u{201C}\(r.value)\u{201D}.")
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
