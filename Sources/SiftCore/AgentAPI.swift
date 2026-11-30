import Foundation

// A stable, documented JSON surface for agents and scripts: used by `sift --json` and `sift mcp`.
// Keys are snake_case and versioned by `Plan.version`. Paths are absolute POSIX paths, never file:// URLs.

public struct AgentFile: Codable, Sendable {
    public var path: String
    public var original_name: String
    public var new_name: String
    /// Absolute folder the file would move to (same as its folder when it stays put).
    public var destination: String
    public var category: String
    public var kind: String
    /// "sure", "check" or "left_alone".
    public var band: String
    public var confidence: Double
    public var include: Bool
    public var renames: Bool
    public var moves: Bool
    public var who: String?
    public var what: String?
    public var date: String?
    public var amount: String?
    public var place: String?
    public var doubts: [String]
    public var reasons: [String]
    public var left_alone_reason: String?
    public var engine: String
    /// When a bill, invoice or statement is due (yyyy-MM-dd).
    public var due: String?
    /// "FY 2025-26" or "FY 2025".
    public var financial_year: String?

    public init(_ p: Proposal, settings: Settings) {
        let a = p.analysis
        let dest = p.goesToTrash ? "Trash" : Scanner.destination(for: p, settings: settings).path
        path = p.source.path
        original_name = p.originalName
        new_name = p.newName
        destination = dest
        category = p.category
        kind = a.kind.rawValue
        band = a.band == .leftAlone ? "left_alone" : a.band.rawValue
        confidence = (a.confidence * 100).rounded() / 100
        include = p.included
        renames = p.renames
        moves = dest != p.source.deletingLastPathComponent().path
        who = a.who; what = a.what; amount = a.amount; place = a.place
        date = a.date.map { Format.date($0) }
        doubts = a.doubts; reasons = a.reasons
        left_alone_reason = p.leftAloneReason?.rawValue
        engine = a.engine
        due = a.due.map { Format.date($0) }
        financial_year = a.financialYear
    }
}

/// A reviewable list of changes. Agents get one from `scan`, may edit `new_name`, `category` and `include`,
/// then hand it to `apply`. Files that changed since the scan are skipped, never guessed at.
public struct Plan: Codable, Sendable {
    public struct Item: Codable, Sendable {
        public var path: String
        public var new_name: String
        public var category: String
        public var include: Bool
        /// Size and modification time at scan time; apply refuses files that changed since.
        public var size: Int
        public var modified: Double
        /// Read-only context for the agent; ignored by apply.
        public var file: AgentFile?
    }
    public static let currentVersion = 1
    public var version = Plan.currentVersion
    public var id = UUID().uuidString
    public var created = ISO8601DateFormatter().string(from: Date())
    public var items: [Item]

    public init(_ proposals: [Proposal], settings: Settings) {
        items = proposals.map { p in
            let v = try? p.source.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            return Item(path: p.source.path, new_name: p.newName, category: p.category, include: p.included,
                        size: v?.fileSize ?? 0, modified: v?.contentModificationDate?.timeIntervalSince1970 ?? 0,
                        file: AgentFile(p, settings: settings))
        }
    }
}

public struct AgentBatch: Codable, Sendable {
    public struct Item: Codable, Sendable {
        public var id: String
        public var from: String
        public var to: String
        public var category: String
        public var undone: Bool
        public var problem: String?
    }
    public var id: String
    public var date: String
    public var origin: String
    public var undone: Bool
    public var items: [Item]

    public init(_ b: Batch) {
        id = b.id.uuidString
        date = ISO8601DateFormatter().string(from: b.date)
        origin = b.origin.rawValue
        undone = b.isUndone
        items = b.moves.map { Item(id: $0.id.uuidString, from: $0.from.path, to: $0.to.path, category: $0.category, undone: $0.undone, problem: $0.problem) }
    }
}

public struct AgentApplyResult: Codable, Sendable {
    public struct Skipped: Codable, Sendable { public var path: String; public var reason: String }
    public var batch: AgentBatch?
    public var skipped: [Skipped]
    public var moved: Int
    public init(batch: AgentBatch?, skipped: [Skipped]) { self.batch = batch; self.skipped = skipped; moved = batch?.items.count ?? 0 }
}

public struct AgentSearchHit: Codable, Sendable {
    public var path: String
    public var name: String
    public var original_name: String
    public var kind: String
    public var category: String
    public var who: String?
    public var amount: String?
    public var date: String?
    public var score: Double
    public var related_only: Bool
    public var snippet: String
    /// True when Sift filed the file; false when it only read it (scan or crawl).
    public var sorted: Bool?
}

public struct AgentWhy: Codable, Sendable {
    public struct Ev: Codable, Sendable { public var field: String; public var text: String; public var page: Int; public var box: [Double]? }
    public var path: String
    public var name: String
    public var original_name: String?
    public var kind: String
    public var category: String
    public var band: String
    public var who: String?
    public var what: String?
    public var date: String?
    public var amount: String?
    public var place: String?
    public var evidence: [Ev]
    public var reasons: [String]
    public var doubts: [String]
    public var engine: String
    /// True when the file was sorted by Sift (from history); false when read just now.
    public var sorted_by_sift: Bool

    init(path: URL, original: String?, a: Analysis, sorted: Bool) {
        self.path = path.path; name = path.lastPathComponent; original_name = original
        kind = a.kind.rawValue; category = a.category; band = a.band == .leftAlone ? "left_alone" : a.band.rawValue
        who = a.who; what = a.what; amount = a.amount; place = a.place; date = a.date.map { Format.date($0) }
        evidence = a.evidence.map { Ev(field: $0.field.rawValue, text: $0.text, page: $0.page, box: $0.box.map { b -> [Double] in [Double(b.minX), Double(b.minY), Double(b.width), Double(b.height)].map { (v: Double) -> Double in (v * 1000).rounded() / 1000 } }) }
        reasons = a.reasons; doubts = a.doubts; engine = a.engine; sorted_by_sift = sorted
    }
}

public struct AgentError: Error, Codable, Sendable {
    public var error: String
    public var code: String
    public init(_ code: String, _ message: String) { self.code = code; error = message }
}

/// The operations agents use. Every function is safe to call repeatedly and returns plain Codable values.
public enum AgentAPI {
    /// Expand paths (files or folders) into sortable files.
    public static func files(_ paths: [String], settings: Settings) throws -> [URL] {
        var out: [URL] = []
        for p in paths {
            let u = URL(fileURLWithPath: (p as NSString).expandingTildeInPath).standardizedFileURL
            var dir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: u.path, isDirectory: &dir) else { throw AgentError("not_found", "No such file or folder: \(p)") }
            out += dir.boolValue ? Scanner.candidates(in: u, settings: settings) : [u]
        }
        return out
    }

    /// Read files and propose names and folders. Never changes anything.
    public static func scan(_ paths: [String], settings: Settings, refiner: NameRefiner? = nil) async throws -> Plan {
        let urls = try files(paths, settings: settings)
        let ps = await Scanner.scan(files: urls, settings: settings, refiner: refiner)
        let plan = Plan(ps, settings: settings)
        PlanCache.save(plan.id, ps)
        return plan
    }

    /// Change a cached plan: `changes` override new_name, category or include per path.
    public static func plan(id: String, changes: [[String: Any]]) throws -> Plan {
        guard let ps = PlanCache.load(id) else { throw AgentError("unknown_plan", "No plan \(id). Scan again.") }
        let settings = Settings.load()
        var plan = Plan(ps, settings: settings)
        plan.id = id
        for c in changes {
            guard let path = c["path"] as? String else { throw AgentError("bad_change", "Each change needs a path.") }
            let full = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).resolvingSymlinksInPath().path
            guard let i = plan.items.firstIndex(where: {
                URL(fileURLWithPath: $0.path).resolvingSymlinksInPath().path == full || ($0.path as NSString).lastPathComponent == path
            }) else {
                throw AgentError("not_in_plan", "\(path) is not in plan \(id).")
            }
            if let n = c["new_name"] as? String { plan.items[i].new_name = n }
            if let cat = c["category"] as? String { plan.items[i].category = cat }
            if let inc = c["include"] as? Bool { plan.items[i].include = inc }
        }
        return plan
    }

    /// Apply a plan: rename and move every included item. Items whose file changed since the scan are skipped.
    public static func apply(_ plan: Plan, settings: Settings, origin: Batch.Origin = .cli) async throws -> AgentApplyResult {
        guard plan.version == Plan.currentVersion else { throw AgentError("bad_plan", "Plan version \(plan.version) is not supported; rescan.") }
        var skipped: [AgentApplyResult.Skipped] = []
        var proposals: [Proposal] = []
        let cached = Dictionary((PlanCache.load(plan.id) ?? []).map { ($0.source.path, $0.analysis) }, uniquingKeysWith: { a, _ in a })
        for item in plan.items where item.include {
            let u = URL(fileURLWithPath: item.path)
            guard let v = try? u.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else {
                skipped.append(.init(path: item.path, reason: "File is gone")); continue
            }
            let modified = v.contentModificationDate?.timeIntervalSince1970 ?? 0
            guard v.fileSize == item.size, abs(modified - item.modified) < 1 else {
                skipped.append(.init(path: item.path, reason: "File changed since the scan")); continue
            }
            let name = item.new_name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !name.contains("/"), !name.contains(":"), !name.hasPrefix(".") else {
                skipped.append(.init(path: item.path, reason: "Invalid new_name")); continue
            }
            guard !item.category.contains(".."), !item.category.hasPrefix("/") else {
                skipped.append(.init(path: item.path, reason: "Invalid category")); continue
            }
            // Keep the original extension even if an agent dropped it.
            var finalName = name
            let ext = u.pathExtension
            if !ext.isEmpty, (name as NSString).pathExtension.lowercased() != ext.lowercased() { finalName += "." + ext }
            var a = cached[item.path] ?? item.file.map { f -> Analysis in
                var a = Analysis(kind: DocKind(rawValue: f.kind) ?? .other, who: f.who, what: f.what, amount: f.amount,
                                 date: f.date.flatMap { Parse.dates(in: $0).first?.0 }, place: f.place, category: item.category,
                                 confidence: f.confidence, reasons: f.reasons, engine: f.engine)
                a.doubts = f.doubts
                a.due = f.due.flatMap { Parse.dates(in: $0).first?.0 }
                a.financialYear = f.financial_year
                return a
            } ?? Analysis(category: item.category)
            a.category = item.category
            proposals.append(Proposal(source: u, newName: finalName, category: item.category, analysis: a, included: true))
        }
        let (batch, failures) = await Library.shared.apply(proposals, settings: settings, origin: origin)
        skipped += failures.map { .init(path: $0.0.source.path, reason: $0.1) }
        if let batch {
            for m in batch.moves where !m.toTrash {
                await SearchIndex.shared.record(m.analysis, text: m.analysis.excerpt, at: m.to, originalName: m.from.lastPathComponent)
            }
            await SearchIndex.shared.flush()
        }
        return AgentApplyResult(batch: batch.map(AgentBatch.init), skipped: skipped)
    }

    public static func history(limit: Int = 20) async -> [AgentBatch] {
        Array(await Library.shared.history().prefix(limit)).map(AgentBatch.init)
    }

    /// Undo one batch (by id) or the most recent one.
    public static func undo(batchID: String?) async throws -> (AgentBatch, [String]) {
        let lib = Library.shared
        let target: Batch?
        if let id = batchID {
            guard let u = UUID(uuidString: id) else { throw AgentError("bad_id", "Not a batch id: \(id)") }
            target = await lib.history().first { $0.id == u }
        } else {
            target = await lib.lastBatch()
        }
        guard let b = target else { throw AgentError("nothing_to_undo", "Nothing to undo.") }
        let errs = await lib.undo(batch: b.id)
        let after = await lib.history().first { $0.id == b.id } ?? b
        return (AgentBatch(after), errs)
    }

    public static func redo(batchID: String?) async throws -> (AgentBatch, [String]) {
        let lib = Library.shared
        let target: Batch?
        if let id = batchID, let u = UUID(uuidString: id) { target = await lib.history().first { $0.id == u } } else { target = await lib.lastUndone() }
        guard let b = target else { throw AgentError("nothing_to_redo", "Nothing to redo.") }
        let errs = await lib.redo(batch: b.id)
        let after = await lib.history().first { $0.id == b.id } ?? b
        return (AgentBatch(after), errs)
    }

    public static func search(_ q: String, limit: Int = 20) async -> [AgentSearchHit] {
        await SearchIndex.shared.search(q, limit: limit).map(AgentCommands.agentHit)
    }

    /// Explain a name: from history if Sift sorted it, otherwise by reading the file now.
    public static func why(_ path: String, settings: Settings, refiner: NameRefiner? = nil) async throws -> AgentWhy {
        let u = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL
        guard FileManager.default.fileExists(atPath: u.path) else { throw AgentError("not_found", "No such file: \(path)") }
        if let m = await Library.shared.move(at: u) { return AgentWhy(path: u, original: m.from.lastPathComponent, a: m.analysis, sorted: true) }
        if let e = await SearchIndex.shared.entry(for: u) { return AgentWhy(path: u, original: e.originalName, a: e.analysis, sorted: true) }
        let p = await Scanner.propose(u, settings: settings, refiner: refiner)
        return AgentWhy(path: u, original: nil, a: p.analysis, sorted: false)
    }

    public static func inbox() async -> [AgentFile] {
        let s = Settings.load()
        return await Inbox.shared.all().map { AgentFile($0, settings: s) }
    }

    public struct Doctor: Codable, Sendable {
        public var version: String
        public var macos: String
        public var data_directory: String
        public var engines: [String: Bool]
        public var settings: [String: String]
        public var indexed_files: Int
        public var batches: Int
    }

    public static func doctor(settings: Settings) async -> Doctor {
        let kev = await KevRefiner(endpoint: URL(string: settings.kevEndpoint) ?? URL(string: "http://127.0.0.1:8009")!).isReachable()
        let local = await LocalModelRefiner(endpoint: URL(string: settings.localModelEndpoint)!).isReachable()
        return Doctor(version: Sift.version, macos: ProcessInfo.processInfo.operatingSystemVersionString,
                      data_directory: Settings.directory.path,
                      engines: ["built_in": true, "apple_intelligence": Engines.appleIntelligenceAvailable, "local_model": local, "kev": kev],
                      settings: ["template": settings.template, "engine": settings.engine, "auto_sort": String(settings.autoSort), "use_kev": String(settings.useKev)],
                      indexed_files: await SearchIndex.shared.count, batches: await Library.shared.history().count)
    }
}

/// Full proposals behind a plan id, so apply keeps everything Sift read (for search and Why).
enum PlanCache {
    static var dir: URL {
        let d = Settings.directory.appendingPathComponent("plans", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static func save(_ id: String, _ ps: [Proposal]) {
        try? JSONEncoder().encode(ps).write(to: dir.appendingPathComponent("\(id).json"), options: .atomic)
        // Keep the 30 most recent plans.
        let fm = FileManager.default
        if let all = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]), all.count > 30 {
            let sorted = all.sorted { ((try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) < ((try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast) }
            sorted.prefix(all.count - 30).forEach { try? fm.removeItem(at: $0) }
        }
    }

    static func load(_ id: String) -> [Proposal]? {
        guard UUID(uuidString: id) != nil else { return nil }
        return try? JSONDecoder().decode([Proposal].self, from: Data(contentsOf: dir.appendingPathComponent("\(id).json")))
    }
}

/// Rules in a flat shape agents can read and write.
public struct AgentRule: Codable, Sendable {
    public var id: String
    /// "names", "routes" or "ignore"
    public var section: String
    /// from, kind, category, nameContains, textContains, amountOver, amountUnder, olderThanDays, inFolder
    public var subject: String
    public var value: String
    /// callAs, fileUnder, nameWith, moveToTrash, leaveAlone, neverRename
    public var action: String
    /// The alias, folder or template for callAs / fileUnder / nameWith.
    public var argument: String?
    public var enabled: Bool
    /// AND conditions: every one must match too. Nil when the rule has none.
    public var also: [Condition]?

    public struct Condition: Codable, Sendable { public var subject: String; public var value: String }

    public init(_ r: Rule) {
        id = r.id.uuidString; section = r.section.rawValue; subject = r.subject.rawValue; value = r.value; enabled = r.enabled
        also = r.also.isEmpty ? nil : r.also.map { Condition(subject: $0.subject.rawValue, value: $0.value) }
        switch r.action {
        case .callAs(let s): action = "callAs"; argument = s
        case .fileUnder(let s): action = "fileUnder"; argument = s
        case .nameWith(let s): action = "nameWith"; argument = s
        case .moveToTrash: action = "moveToTrash"
        case .leaveAlone: action = "leaveAlone"
        case .neverRename: action = "neverRename"
        }
    }

    public func rule() throws -> Rule {
        guard let sec = Rule.Section(rawValue: section) else { throw AgentError("bad_rule", "section must be names, routes or ignore") }
        guard let sub = Rule.Subject(rawValue: subject) else { throw AgentError("bad_rule", "unknown subject \(subject)") }
        let act: Rule.Action
        switch action {
        case "callAs": act = .callAs(argument ?? "")
        case "fileUnder": act = .fileUnder(argument ?? "")
        case "nameWith": act = .nameWith(argument ?? "")
        case "moveToTrash": act = .moveToTrash
        case "leaveAlone": act = .leaveAlone
        case "neverRename": act = .neverRename
        default: throw AgentError("bad_rule", "unknown action \(action)")
        }
        if ["callAs", "fileUnder", "nameWith"].contains(action), (argument ?? "").isEmpty { throw AgentError("bad_rule", "\(action) needs an argument") }
        let conditions = try (also ?? []).map { c -> Rule.Condition in
            guard let s = Rule.Subject(rawValue: c.subject) else { throw AgentError("bad_rule", "unknown subject \(c.subject) in also") }
            return Rule.Condition(s, c.value)
        }
        var r = Rule(section: sec, subject: sub, value: value, action: act, enabled: enabled, also: conditions)
        if let u = UUID(uuidString: id) { r.id = u }
        return r
    }
}

public enum Sift {
    public static let version = "0.2.0"
}
