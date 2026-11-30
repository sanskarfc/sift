import Foundation

// Owned by W2 (see docs/PLAN.md). Add commands here; they appear in the CLI and MCP automatically.
extension AgentCommands {
    public static var sorting: [AgentCommand] { [tidy, tidyApply] }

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
}
