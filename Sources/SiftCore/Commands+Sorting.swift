import Foundation

// Owned by W2 (see docs/PLAN.md). Add commands here; they appear in the CLI and MCP automatically.
extension AgentCommands {
    public static var sorting: [AgentCommand] { [tidy, tidyApply, cleanup, cleanupApply, duplicatesCollect, folderPresets, bundleReceipts, ocrLanguages, ruleParse, ruleAdd] }

    static func folderURL(_ a: [String: Any], _ key: String = "folder") throws -> URL {
        guard let p = string(a, key) ?? strings(a, "args").first else { throw AgentError("usage", "Give a folder.") }
        let u = URL(fileURLWithPath: (p as NSString).expandingTildeInPath, isDirectory: true).standardizedFileURL
        var d: ObjCBool = false
        guard FileManager.default.fileExists(atPath: u.path, isDirectory: &d), d.boolValue else { throw AgentError("not_found", "No such folder: \(p)") }
        return u
    }

    /// A list from an array, a comma-separated string, or nothing.
    static func list(_ a: [String: Any], _ key: String) -> [String]? {
        if let v = a[key] as? [String] { return v }
        if let s = a[key] as? String { return s.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
        return nil
    }

    /// An object passed inline (MCP) or as a path to a JSON file (CLI).
    static func decode<T: Decodable>(_ type: T.Type, _ a: [String: Any], _ key: String) throws -> T? {
        guard let v = a[key] else { return nil }
        let data: Data
        if let s = v as? String { data = try Data(contentsOf: URL(fileURLWithPath: (s as NSString).expandingTildeInPath)) }
        else { data = try JSONSerialization.data(withJSONObject: v) }
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw AgentError("bad_\(key)", "Couldn't read \(key): \(error.localizedDescription)") }
    }

    static let folderSchema: [String: Any] = ["type": "object", "properties": ["folder": ["type": "string", "description": "Absolute folder path"]], "required": ["folder"]]

    static var tidy: AgentCommand {
        AgentCommand(name: "tidy", summary: "Propose grouping sibling folders that share a name prefix (paper-era-* → paper-era/). Changes nothing.",
                     schema: folderSchema, mutates: false) { a in
            FolderTidy.plan(try folderURL(a), settings: Settings.load())
        }
    }

    static var tidyApply: AgentCommand {
        AgentCommand(name: "tidy-apply", summary: "Move tidy groups into their folders as one undoable batch. Folders move whole; contents untouched.",
                     schema: ["type": "object", "properties": [
                        "folder": ["type": "string"],
                        "plan": ["type": "object", "description": "A plan from sift_tidy, edited (rename groups, move members, include: false)"],
                        "groups": ["type": "array", "items": ["type": "string"], "description": "Only these group names (default: all included)"],
                     ]], mutates: true) { a in
            var plan: TidyPlan
            if let p = try decode(TidyPlan.self, a, "plan") { plan = p } else { plan = FolderTidy.plan(try folderURL(a), settings: Settings.load()) }
            if let only = list(a, "groups") { for i in plan.groups.indices { plan.groups[i].include = only.contains(plan.groups[i].name) } }
            guard plan.groups.contains(where: \.include) else { throw AgentError("nothing_to_do", "No folders to group.") }
            return await FolderTidy.apply(plan)
        }
    }

    static func pathURLs(_ a: [String: Any], _ key: String = "paths") throws -> [URL] {
        let ps = strings(a, key)
        guard !ps.isEmpty else { throw AgentError("usage", "Give one or more paths.") }
        return ps.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath).standardizedFileURL }
    }

    static var cleanup: AgentCommand {
        AgentCommand(name: "cleanup", summary: "Find clutter: installers already installed, old screenshots, files not opened in months, largest files, near-identical photos (keeps the best shot). Changes nothing.",
                     schema: ["type": "object", "properties": [
                        "paths": ["type": "array", "items": ["type": "string"], "description": "Folders to look in"],
                        "only": ["type": "array", "items": ["type": "string", "enum": CleanupKind.allCases.map(\.rawValue)]],
                        "months": ["type": "integer", "description": "Not-opened threshold (default from settings, 6)"],
                        "top": ["type": "integer", "description": "How many largest files (default 20)"],
                     ], "required": ["paths"]], mutates: false) { a in
            let folders = try pathURLs(a)
            var o = CleanupOptions(settings: Settings.load().sorting)
            if let only = list(a, "only") {
                o.kinds = Set(try only.map { k in guard let c = CleanupKind(rawValue: k) else { throw AgentError("usage", "Unknown finder \(k).") }; return c })
            }
            if let m = int(a, "months") { o.unopenedMonths = m }
            if let t = int(a, "top") { o.largestCount = t }
            return Cleanup.report(folders, options: o)
        }
    }

    static var cleanupApply: AgentCommand {
        AgentCommand(name: "cleanup-apply", summary: "Move chosen cleanup files to the Trash, or with hold: true into a Cleanup/ folder beside them. One undoable batch.",
                     schema: ["type": "object", "properties": [
                        "paths": ["type": "array", "items": ["type": "string"]],
                        "hold": ["type": "boolean", "description": "Hold in Cleanup/ instead of the Trash"],
                     ], "required": ["paths"]], mutates: true) { a in
            let r = await Cleanup.apply(try pathURLs(a), action: bool(a, "hold") ? .hold : .trash)
            guard r.moved > 0 else { throw AgentError("nothing_to_do", "None of those files could be moved.") }
            return r
        }
    }

    static var duplicatesCollect: AgentCommand {
        AgentCommand(name: "duplicates-collect", summary: "Move extra copies of duplicates into a Duplicates/ folder beside them (or the Trash with trash: true). One undoable batch.",
                     schema: ["type": "object", "properties": [
                        "paths": ["type": "array", "items": ["type": "string"]],
                        "trash": ["type": "boolean", "description": "Trash extras instead (default from settings: folder)"],
                     ], "required": ["paths"]], mutates: true) { a in
            let settings = Settings.load()
            let sets = Duplicates.sets(try AgentAPI.files(strings(a, "paths"), settings: settings))
            guard !sets.isEmpty else { throw AgentError("nothing_to_do", "No duplicates.") }
            let toTrash = a["trash"] != nil ? bool(a, "trash") : settings.sorting.duplicatesAction == "trash"
            let batch: Batch?
            if toTrash { batch = await Library.shared.trash(Duplicates.extras(sets)) } else { batch = await Duplicates.collect(sets).batch }
            guard let batch else { throw AgentError("nothing_to_do", "None of the extra copies could be moved.") }
            return AgentApplyResult(batch: AgentBatch(batch), skipped: [])
        }
    }

    static var folderPresets: AgentCommand {
        AgentCommand(name: "folder-presets", summary: "Suggested folders to sort (Downloads, Desktop, Documents, iCloud Drive Downloads) and whether each exists.",
                     mutates: false) { _ in FolderPreset.all() }
    }

    /// Documents under a folder (and its sorted subfolders) with what Sift knows about them: history first, else a fresh read.
    static func readDocuments(in folder: URL, settings: Settings) async -> [(url: URL, analysis: Analysis)] {
        let urls = documentFiles(in: folder)
        var out: [(URL, Analysis)] = []
        var unknown: [URL] = []
        for u in urls { if let m = await Library.shared.move(at: u) { out.append((u, m.analysis)) } else { unknown.append(u) } }
        for p in await Scanner.scan(files: unknown, settings: settings) { out.append((p.source, p.analysis)) }
        return out
    }

    static func documentFiles(in folder: URL) -> [URL] {
        let fm = FileManager.default
        var urls: [URL] = []
        if let e = fm.enumerator(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
            for case let u as URL in e {
                if e.level > 4 { e.skipDescendants(); continue }
                let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                if v?.isDirectory == true {
                    if fm.fileExists(atPath: u.appendingPathComponent(".git").path) { e.skipDescendants() }
                    continue
                }
                guard ["pdf", "png", "jpg", "jpeg", "heic", "txt", "docx", "xlsx"].contains(u.pathExtension.lowercased()), !CloudFiles.isCloudOnly(u) else { continue }
                urls.append(u)
            }
        }
        return urls
    }

    static var bundleReceipts: AgentCommand {
        AgentCommand(name: "bundle-receipts", summary: "Bundle a month's or year's receipts into \"Receipts 2026-10.zip\" with a summary.csv inside. Originals stay; undo trashes the ZIP.",
                     schema: ["type": "object", "properties": [
                        "folder": ["type": "string", "description": "Where to look (sorted subfolders included) and where the ZIP goes"],
                        "period": ["type": "string", "description": "2026-10 (month) or 2026 (year)"],
                        "kinds": ["type": "array", "items": ["type": "string"], "description": "Default: receipt, invoice"],
                     ], "required": ["folder", "period"]], mutates: true) { a in
            let folder = try folderURL(a)
            guard let period = string(a, "period") else { throw AgentError("usage", "Give a period: 2026-10 or 2026.") }
            let kinds = Set((list(a, "kinds") ?? []).compactMap(DocKind.init(rawValue:)))
            let docs = await readDocuments(in: folder, settings: Settings.load())
            return try await ReceiptBundler.bundle(docs, period: period, into: folder, kinds: kinds.isEmpty ? ReceiptBundler.defaultKinds : kinds)
        }
    }

    static var ocrLanguages: AgentCommand {
        AgentCommand(name: "ocr-languages", summary: "Languages Sift can read: OCR languages this Mac supports (asked at run time) and text-layer languages.",
                     mutates: false) { _ in
            struct R: Encodable { let ocr: [String]; let text_layer: [String]; let devanagari_ocr: Bool }
            return R(ocr: Lexicon.ocrLanguages(), text_layer: Lexicon.languages, devanagari_ocr: Lexicon.hasDevanagariOCR)
        }
    }

    /// A rule in agent JSON: the flat AgentRule fields plus AND conditions and the sentence.
    public struct AgentParsedRule: Encodable {
        public struct Condition: Encodable { public let subject: String; public let value: String }
        public let rule: AgentRule
        public let also: [Condition]
        public let sentence: String
        init(_ r: Rule) { rule = AgentRule(r); also = r.also.map { Condition(subject: $0.subject.rawValue, value: $0.value) }; sentence = r.sentence }
    }

    struct AgentRuleParse: Encodable {
        let understood: Bool
        let message: String
        let rule: AgentParsedRule?
        let nearest: AgentParsedRule?
        let saved: Bool
    }

    static func sentence(_ a: [String: Any]) throws -> String {
        let t = (a["text"] as? String) ?? strings(a, "args").joined(separator: " ")
        guard !t.trimmingCharacters(in: .whitespaces).isEmpty else { throw AgentError("usage", "Write the rule as a sentence.") }
        return t
    }

    static let sentenceSchema: [String: Any] = ["type": "object", "properties": ["text": ["type": "string", "description": "e.g. anything from Lumen over $500 goes in Work/Big invoices"]], "required": ["text"]]

    static var ruleParse: AgentCommand {
        AgentCommand(name: "rule-parse", summary: "Turn a sentence into a rule and show what Sift understood. Saves nothing.", schema: sentenceSchema, mutates: false) { a in
            let p = RuleParser.parse(try sentence(a))
            return AgentRuleParse(understood: p.understood, message: p.message, rule: p.rule.map(AgentParsedRule.init), nearest: p.nearest.map(AgentParsedRule.init), saved: false)
        }
    }

    static var ruleAdd: AgentCommand {
        AgentCommand(name: "rule-add", summary: "Add a rule written as a sentence (only when Sift understood it fully).", schema: sentenceSchema, mutates: true) { a in
            let p = RuleParser.parse(try sentence(a))
            guard p.understood, let r = p.rule else { throw AgentError("not_understood", p.message) }
            var s = Settings.load()
            s.rules.append(r)
            s.save()
            return AgentRuleParse(understood: true, message: p.message, rule: AgentParsedRule(r), nearest: nil, saved: true)
        }
    }
}
