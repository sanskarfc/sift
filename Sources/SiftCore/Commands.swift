import Foundation

/// One operation exposed to both the CLI (`sift <name>`) and MCP (`sift_<name>`).
/// Workstreams add commands in their own `Commands+*.swift` files; `main.swift` and `MCP.swift` don't change.
public struct AgentCommand: @unchecked Sendable {
    public let name: String
    public let summary: String
    /// JSON Schema for the arguments object (MCP `inputSchema`).
    public let schema: [String: Any]
    /// True when it can change files or settings.
    public let mutates: Bool
    /// Arguments arrive as a JSON object. From the CLI: positional words in `args` ([String]) plus `--key value`
    /// pairs (values as strings; bare flags as "true"). Return any Encodable; it's printed/returned as JSON.
    public let run: @Sendable ([String: Any]) async throws -> any Encodable
    /// Set for commands agents may only read through MCP: the schema MCP shows (read-only), and MCP calls carry
    /// `"_mcp": true` so the command can refuse anything else.
    public var mcpReadOnlySchema: [String: Any]?

    public init(name: String, summary: String, schema: [String: Any] = ["type": "object", "properties": [String: Any]()],
                mutates: Bool, run: @escaping @Sendable ([String: Any]) async throws -> any Encodable) {
        self.name = name; self.summary = summary; self.schema = schema; self.mutates = mutates; self.run = run
    }

    public var toolName: String { "sift_" + name.replacingOccurrences(of: "-", with: "_") }
}

public enum AgentCommands {
    /// Every registered command, from all workstreams.
    public static var all: [AgentCommand] { intelligence + sorting + system }

    public static func named(_ cliName: String) -> AgentCommand? { all.first { $0.name == cliName } }
    public static func tool(_ toolName: String) -> AgentCommand? { all.first { $0.toolName == toolName } }

    /// Turn CLI words into the arguments object.
    public static func arguments(fromCLI words: [String]) -> [String: Any] {
        var out: [String: Any] = [:]
        var positional: [String] = []
        var i = 0
        while i < words.count {
            let w = words[i]
            if w.hasPrefix("--") {
                let key = String(w.dropFirst(2)).replacingOccurrences(of: "-", with: "_")
                if i + 1 < words.count, !words[i + 1].hasPrefix("--") { out[key] = words[i + 1]; i += 2 } else { out[key] = "true"; i += 1 }
            } else { positional.append(w); i += 1 }
        }
        out["args"] = positional
        return out
    }

    /// Helpers for command implementations.
    public static func string(_ a: [String: Any], _ key: String) -> String? {
        if let s = a[key] as? String { return s }
        if key != "args", let arr = a["args"] as? [String], let first = arr.first, a[key] == nil, ["path", "query", "question", "folder"].contains(key) { return first }
        return nil
    }
    public static func strings(_ a: [String: Any], _ key: String) -> [String] {
        if let v = a[key] as? [String] { return v }
        if let s = a[key] as? String { return [s] }
        if ["paths", "folders"].contains(key), let arr = a["args"] as? [String] { return arr }
        return []
    }
    public static func bool(_ a: [String: Any], _ key: String) -> Bool {
        if let b = a[key] as? Bool { return b }
        if let s = a[key] as? String { return s == "true" || s == "1" || s == "yes" }
        return false
    }
    public static func int(_ a: [String: Any], _ key: String) -> Int? {
        if let i = a[key] as? Int { return i }
        if let s = a[key] as? String { return Int(s) }
        return nil
    }
}
