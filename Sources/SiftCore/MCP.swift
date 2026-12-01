import Foundation

/// A Model Context Protocol server over stdio (`sift mcp`). Lets Claude Code, Codex, Cursor and other agents
/// scan, sort, explain, search and undo — with the same review-first safety as the app:
/// nothing moves until an agent applies a plan it got from `sift_scan` (or calls `sift_sort`, which only files sure files).
public final class MCPServer: @unchecked Sendable {
    public static let protocolVersion = "2025-06-18"

    struct Tool {
        let name: String
        let description: String
        let schema: [String: Any]
        let readOnly: Bool
        let run: ([String: Any]) async throws -> Any
    }

    let out: (String) -> Void
    var settings: Settings { Settings.load() }

    public init(output: @escaping (String) -> Void = { s in FileHandle.standardOutput.write(Data((s + "\n").utf8)) }) {
        self.out = output
    }

    /// Read newline-delimited JSON-RPC from stdin until EOF.
    public func runStdio() async {
        while let line = readLine(strippingNewline: true) {
            guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            if let reply = await handle(line) { out(reply) }
        }
    }

    /// Handle one JSON-RPC message; returns the reply line, or nil for notifications.
    public func handle(_ line: String) async -> String? {
        guard let msg = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else {
            return encode(["jsonrpc": "2.0", "id": NSNull(), "error": ["code": -32700, "message": "Parse error"]])
        }
        let id = msg["id"]
        let method = msg["method"] as? String ?? ""
        let params = msg["params"] as? [String: Any] ?? [:]
        guard id != nil else { return nil } // notification
        do {
            let result = try await dispatch(method, params)
            return encode(["jsonrpc": "2.0", "id": id!, "result": result])
        } catch let e as RPCError {
            return encode(["jsonrpc": "2.0", "id": id!, "error": ["code": e.code, "message": e.message]])
        } catch {
            return encode(["jsonrpc": "2.0", "id": id!, "error": ["code": -32603, "message": "\(error)"]])
        }
    }

    struct RPCError: Error { let code: Int; let message: String }

    func dispatch(_ method: String, _ params: [String: Any]) async throws -> Any {
        switch method {
        case "initialize":
            return [
                "protocolVersion": (params["protocolVersion"] as? String) ?? Self.protocolVersion,
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": "sift", "title": "Sift — on-device file sorter", "version": Sift.version],
                "instructions": Self.instructions,
            ]
        case "ping":
            return [String: Any]()
        case "tools/list":
            let registry: [[String: Any]] = AgentCommands.all.map { c in
                let readOnly = !c.mutates || c.mcpReadOnlySchema != nil
                return ["name": c.toolName, "description": c.summary, "inputSchema": c.mcpReadOnlySchema ?? c.schema,
                        "annotations": ["readOnlyHint": readOnly, "destructiveHint": false, "idempotentHint": readOnly, "openWorldHint": false]]
            }
            return ["tools": registry + tools.map { t in
                ["name": t.name, "description": t.description, "inputSchema": t.schema,
                 "annotations": ["readOnlyHint": t.readOnly, "destructiveHint": false, "idempotentHint": t.readOnly, "openWorldHint": false]] as [String: Any]
            }]
        case "tools/call":
            guard let name = params["name"] as? String else { throw RPCError(code: -32602, message: "Unknown tool") }
            var args = params["arguments"] as? [String: Any] ?? [:]
            args["_mcp"] = true
            if let c = AgentCommands.tool(name) {
                do {
                    let value = try await c.run(args)
                    let json = Self.json(AnyEncodable(value))
                    var result: [String: Any] = ["content": [["type": "text", "text": json]], "isError": false]
                    if let obj = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] { result["structuredContent"] = obj }
                    return result
                } catch let e as AgentError {
                    return ["content": [["type": "text", "text": Self.json(e)]], "isError": true]
                }
            }
            guard let tool = tools.first(where: { $0.name == name }) else { throw RPCError(code: -32602, message: "Unknown tool") }
            do {
                let value = try await tool.run(args)
                let json = Self.json(value)
                var result: [String: Any] = ["content": [["type": "text", "text": json]], "isError": false]
                if let obj = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any] { result["structuredContent"] = obj }
                return result
            } catch let e as AgentError {
                return ["content": [["type": "text", "text": Self.json(e)]], "isError": true]
            }
        default:
            throw RPCError(code: -32601, message: "Method not found: \(method)")
        }
    }

    static let instructions = """
    Sift reads files on this Mac (PDFs, images via OCR, text, audio), names them by content ("Nimbus Cloud Services Invoice 2026-10-02 $138.80.pdf") \
    and files them into category folders beside where they are (Downloads/Finance). Everything runs on-device.
    Safe workflow: 1) sift_scan the folder → review items (band "sure" | "check" | "left_alone", doubts, reasons). \
    2) Optionally pass edits to sift_apply via `changes`. 3) sift_apply with the plan_id. Every apply is one batch; sift_undo puts it back exactly.
    Use sift_why to explain a name with evidence, sift_search to find files by meaning, sift_history to list batches.
    Only include files the user asked about. Prefer leaving "check" files for the user unless they told you to decide.
    """

    lazy var tools: [Tool] = [
        Tool(name: "sift_scan",
             description: "Read files or folders and propose a new name and folder for each. Changes nothing. Returns a plan_id for sift_apply and one item per file with band (sure/check/left_alone), doubts, reasons and the fields read (who, what, date, amount).",
             schema: obj(["paths": arr("string", "Absolute paths of files or folders (folders: their loose files).")], required: ["paths"]),
             readOnly: true) { [unowned self] a in
                 let plan = try await AgentAPI.scan(Self.strings(a["paths"]), settings: settings, refiner: await Engines.refiner(settings: settings))
                 return ["plan_id": plan.id, "items": plan.items.compactMap(\.file).map(Self.dict)] as [String: Any]
             },
        Tool(name: "sift_apply",
             description: "Rename and move the files in a plan from sift_scan. By default applies items Sift marked include=true (the sure ones). Use `changes` to edit new_name/category or set include per path. Files changed since the scan are skipped. Returns a batch_id usable with sift_undo.",
             schema: obj(["plan_id": str("Plan id from sift_scan."),
                          "changes": ["type": "array", "description": "Optional per-file overrides.", "items": obj(["path": str("Path (or file name) of an item in the plan."), "new_name": str("New file name, extension optional."), "category": str("Folder to file under, e.g. Finance or Work/Clients/Lumen."), "include": ["type": "boolean"]], required: ["path"])],
                          "include_all": ["type": "boolean", "description": "Apply every item including check ones (default false)."]],
                         required: ["plan_id"]),
             readOnly: false) { [unowned self] a in
                 guard let id = a["plan_id"] as? String else { throw AgentError("bad_args", "plan_id is required") }
                 var plan = try AgentAPI.plan(id: id, changes: a["changes"] as? [[String: Any]] ?? [])
                 if a["include_all"] as? Bool == true { for i in plan.items.indices where plan.items[i].file?.band != "left_alone" || plan.items[i].file?.moves == true { plan.items[i].include = true } }
                 return try await AgentAPI.apply(plan, settings: settings, origin: .cli)
             },
        Tool(name: "sift_sort",
             description: "One step: scan the paths and file only the files Sift is sure about. Unsure files are left untouched and listed. Returns the batch (undoable) and the files left for review.",
             schema: obj(["paths": arr("string", "Absolute paths of files or folders.")], required: ["paths"]),
             readOnly: false) { [unowned self] a in
                 let s = settings
                 let plan = try await AgentAPI.scan(Self.strings(a["paths"]), settings: s, refiner: await Engines.refiner(settings: s))
                 let result = try await AgentAPI.apply(plan, settings: s, origin: .cli)
                 let waiting = plan.items.filter { !$0.include }.compactMap(\.file).map(Self.dict)
                 return ["result": Self.dict(result), "not_sorted": waiting] as [String: Any]
             },
        Tool(name: "sift_undo",
             description: "Put every file in a batch back under its old name and folder. Without batch_id, undoes the most recent batch.",
             schema: obj(["batch_id": str("Batch id from sift_apply, sift_sort or sift_history.")]),
             readOnly: false) { a in
                 let (b, errs) = try await AgentAPI.undo(batchID: a["batch_id"] as? String)
                 return ["batch": Self.dict(b), "problems": errs] as [String: Any]
             },
        Tool(name: "sift_redo",
             description: "Re-apply an undone batch. Without batch_id, redoes the most recently undone batch.",
             schema: obj(["batch_id": str("Batch id.")]),
             readOnly: false) { a in
                 let (b, errs) = try await AgentAPI.redo(batchID: a["batch_id"] as? String)
                 return ["batch": Self.dict(b), "problems": errs] as [String: Any]
             },
        Tool(name: "sift_history",
             description: "Recent batches of changes, newest first, each with from/to paths and whether it was undone.",
             schema: obj(["limit": ["type": "integer", "description": "Max batches (default 20)."]]),
             readOnly: true) { a in
                 ["batches": await AgentAPI.history(limit: a["limit"] as? Int ?? 20).map(Self.dict)]
             },
        Tool(name: "sift_search",
             description: "Find files Sift has read by meaning or words, e.g. \"flight to Tokyo\", \"electricity bill October\". Returns paths with kind, sender, amount and a text snippet.",
             schema: obj(["query": str("What the file is."), "limit": ["type": "integer"]], required: ["query"]),
             readOnly: true) { a in
                 _ = try AgentCommands.indexAccess()
                 return ["results": await AgentAPI.search(a["query"] as? String ?? "", limit: a["limit"] as? Int ?? 20).map(Self.dict)]
             },
        Tool(name: "sift_why",
             description: "Explain a file's name: kind, who/what/date/amount, the exact text each came from (with page and normalized box), reasons and doubts.",
             schema: obj(["path": str("Absolute path of a file.")], required: ["path"]),
             readOnly: true) { [unowned self] a in
                 Self.dict(try await AgentAPI.why(a["path"] as? String ?? "", settings: settings))
             },
        Tool(name: "sift_read",
             description: "Return the text Sift reads from a file (OCR for images and scanned PDFs, text layer for PDFs, transcript for audio when available). Changes nothing.",
             schema: obj(["path": str("Absolute path of a file."), "max_chars": ["type": "integer"]], required: ["path"]),
             readOnly: true) { a in
                 _ = try AgentCommands.indexAccess()
                 let p = (a["path"] as? String ?? "") as NSString
                 let u = URL(fileURLWithPath: p.expandingTildeInPath)
                 guard FileManager.default.fileExists(atPath: u.path) else { throw AgentError("not_found", "No such file: \(p)") }
                 let x = await Extractor.extract(u)
                 return ["path": u.path, "pages": x.pageCount, "text": String(x.text.prefix(a["max_chars"] as? Int ?? 8000)), "image_labels": x.imageLabels] as [String: Any]
             },
        Tool(name: "sift_inbox",
             description: "Files auto-sort held back because Sift was unsure, with the reason.",
             schema: obj([:]), readOnly: true) { _ in
                 ["items": await AgentAPI.inbox().map(Self.dict)]
             },
        Tool(name: "sift_duplicates",
             description: "Find identical and near-identical files (same bytes, resized pictures, re-exported PDFs) in the given paths. Suggests which copy to keep. Changes nothing.",
             schema: obj(["paths": arr("string", "Files or folders.")], required: ["paths"]),
             readOnly: true) { [unowned self] a in
                 let urls = try AgentAPI.files(Self.strings(a["paths"]), settings: settings)
                 return ["sets": Duplicates.sets(urls).map { set in
                     ["kind": set.kind.rawValue, "keep": set.members[set.keep].url.path, "recoverable_bytes": set.recoverable,
                      "copies": set.members.map { ["path": $0.url.path, "bytes": $0.size] as [String: Any] }] as [String: Any]
                 }]
             },
        Tool(name: "sift_trash",
             description: "Move files to the Trash as one undoable batch (e.g. extra duplicate copies). Never deletes.",
             schema: obj(["paths": arr("string", "Files to move to the Trash.")], required: ["paths"]),
             readOnly: false) { a in
                 let urls = Self.strings(a["paths"]).map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
                 guard let b = await Library.shared.trash(urls) else { throw AgentError("nothing_trashed", "None of those files could be moved to the Trash.") }
                 return Self.dict(AgentBatch(b))
             },
        Tool(name: "sift_rules",
             description: "List, add or remove sorting rules. Rule shape: {section: names|routes|ignore, subject: from|kind|category|nameContains|textContains|amountOver|amountUnder|olderThanDays|inFolder, value, action: callAs|fileUnder|nameWith|moveToTrash|leaveAlone|neverRename, argument, also: [{subject, value}] (optional AND conditions)}. Examples: alias {section:names, subject:from, value:\"HDFC Bank Limited\", action:callAs, argument:\"HDFC\"}; route {section:routes, subject:from, value:\"Lumen Studio\", action:fileUnder, argument:\"Work/Clients/Lumen\"}.",
             schema: obj(["op": ["type": "string", "enum": ["list", "add", "remove"]], "rule": ["type": "object", "description": "For add."], "id": str("For remove.")], required: ["op"]),
             readOnly: false) { a in
                 var s = Settings.load()
                 switch a["op"] as? String {
                 case "add":
                     guard let r = a["rule"] as? [String: Any] else { throw AgentError("bad_args", "rule is required") }
                     var full = r; full["id"] = full["id"] ?? UUID().uuidString; full["enabled"] = full["enabled"] ?? true
                     let ar = try JSONDecoder().decode(AgentRule.self, from: JSONSerialization.data(withJSONObject: full))
                     s.rules.append(try ar.rule()); s.save()
                 case "remove":
                     guard let id = a["id"] as? String else { throw AgentError("bad_args", "id is required") }
                     s.rules.removeAll { $0.id.uuidString == id }; s.save()
                 case "list": break
                 default: throw AgentError("bad_args", "op must be list, add or remove")
                 }
                 return ["rules": s.rules.map { Self.dict(AgentRule($0)) }]
             },
        Tool(name: "sift_status",
             description: "Sift's version, data folder, which engines are available (built-in, Apple Intelligence, local model, Kev) and key settings.",
             schema: obj([:]), readOnly: true) { [unowned self] _ in
                 Self.dict(await AgentAPI.doctor(settings: settings))
             },
    ]

    // MARK: JSON helpers

    func obj(_ props: [String: Any], required: [String] = []) -> [String: Any] {
        var o: [String: Any] = ["type": "object", "properties": props, "additionalProperties": false]
        if !required.isEmpty { o["required"] = required }
        return o
    }
    func str(_ d: String) -> [String: Any] { ["type": "string", "description": d] }
    func arr(_ t: String, _ d: String) -> [String: Any] { ["type": "array", "items": ["type": t], "description": d] }

    static func strings(_ v: Any?) -> [String] {
        if let a = v as? [String] { return a }
        if let s = v as? String { return [s] }
        return []
    }

    static func dict<T: Encodable>(_ v: T) -> Any {
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
        guard let d = try? e.encode(v), let o = try? JSONSerialization.jsonObject(with: d) else { return [String: Any]() }
        return o
    }

    static func json(_ v: Any) -> String {
        if let e = v as? Encodable {
            let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
            if let d = try? enc.encode(AnyEncodable(e)) { return String(decoding: d, as: UTF8.self) }
        }
        guard JSONSerialization.isValidJSONObject(v), let d = try? JSONSerialization.data(withJSONObject: v, options: [.sortedKeys]) else { return "{}" }
        return String(decoding: d, as: UTF8.self)
    }

    func encode(_ v: [String: Any]) -> String {
        (try? JSONSerialization.data(withJSONObject: v, options: [.sortedKeys])).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
    }
}

public struct AnyEncodable: Encodable {
    public let value: Encodable
    public init(_ v: Encodable) { value = v }
    public func encode(to encoder: Encoder) throws { try value.encode(to: encoder) }
}
