import Foundation

// Owned by W1 (see docs/PLAN.md). Add commands here; they appear in the CLI and MCP automatically.
extension AgentCommands {
    public static var intelligence: [AgentCommand] {
        [
            AgentCommand(name: "ask", summary: "Answer a question from your files, with citations (file, page, quote, box). Says so when it can't find it.",
                         schema: object(["question": str("A question, e.g. \"how much did I spend at Daily Basket in November\"")], required: ["question"]),
                         mutates: false) { a in
                let settings = try indexAccess()
                let q = (a["question"] as? String) ?? (a["args"] as? [String])?.joined(separator: " ") ?? ""
                guard !q.trimmingCharacters(in: .whitespaces).isEmpty else { throw AgentError("bad_args", "Ask what? e.g. sift ask \"when is my flight to Tokyo\"") }
                return await Ask.answer(q, writer: await Writers.available(settings: settings))
            },
            AgentCommand(name: "summarize", summary: "Summarise a file in a few sentences; each sentence links to its source passage.",
                         schema: object(["path": str("File to summarise"), "sentences": ["type": "integer", "description": "How many sentences (default 3)"]], required: ["path"]),
                         mutates: false) { a in
                let settings = try indexAccess()
                let u = try file(a)
                let n = int(a, "sentences") ?? settings.intelligence.summarySentences
                return await Summarizer.summarize(u, sentences: max(1, min(n, 10)), writer: await Writers.available(settings: settings))
            },
            AgentCommand(name: "similar", summary: "Find pictures that look like this one (on-device feature prints).",
                         schema: object(["path": str("An image Sift has read"), "limit": ["type": "integer"]], required: ["path"]), mutates: false) { a in
                _ = try indexAccess()
                let u = try file(a)
                return await SearchIndex.shared.similar(to: u, limit: int(a, "limit") ?? 20).map(agentHit)
            },
            AgentCommand(name: "index", summary: "What Sift's search index holds: counts per folder, size, exclusions.", mutates: false) { _ in
                await SearchIndex.shared.status()
            },
            AgentCommand(name: "index-crawl", summary: "Read the added folders (or the folders given) into the index and wait until done. Never moves files.",
                         schema: object(["folders": ["type": "array", "items": ["type": "string"], "description": "Folders to read (default: watched folders)"]]),
                         mutates: false) { a in
                let settings = Settings.load()
                var folders = strings(a, "folders")
                if folders.isEmpty { folders = settings.watchedFolders }
                guard !folders.isEmpty else { throw AgentError("bad_args", "No folders: pass some, or add folders in Sift first.") }
                let urls = folders.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath).standardizedFileURL }
                let crawler = IndexCrawler.shared
                await crawler.start(folders: urls, settings: settings)
                await crawler.wait()
                return await crawler.progress
            },
            AgentCommand(name: "forget", summary: "Remove a file or a whole folder from the index (the files themselves are untouched).",
                         schema: object(["path": str("File or folder")], required: ["path"]), mutates: true) { a in
                guard let p = string(a, "path") else { throw AgentError("bad_args", "Forget what? Pass a file or folder.") }
                let u = URL(fileURLWithPath: (p as NSString).expandingTildeInPath).standardizedFileURL
                var dir: ObjCBool = false
                if FileManager.default.fileExists(atPath: u.path, isDirectory: &dir), dir.boolValue { await SearchIndex.shared.forget(folder: u) }
                else { await SearchIndex.shared.forget(u); await SearchIndex.shared.forget(folder: u) }
                return await SearchIndex.shared.status()
            },
            AgentCommand(name: "index-erase", summary: "Erase the whole search index. Files are untouched; Sift reads them again when it next sees them.", mutates: true) { _ in
                await SearchIndex.shared.erase()
                return await SearchIndex.shared.status()
            },
            AgentCommand(name: "index-exclude", summary: "Never index a folder (and forget what was indexed there). --undo to index it again.",
                         schema: object(["folder": str("Folder"), "undo": ["type": "boolean"]], required: ["folder"]), mutates: true) { a in
                guard let p = string(a, "folder") else { throw AgentError("bad_args", "Which folder?") }
                let u = URL(fileURLWithPath: (p as NSString).expandingTildeInPath).standardizedFileURL
                if bool(a, "undo") { await SearchIndex.shared.include(folder: u) } else { await SearchIndex.shared.exclude(folder: u) }
                return await SearchIndex.shared.status()
            },
            searchModel,
        ]
    }

    /// `sift search-model status|download|remove`: Better search (multilingual meaning model). MCP: status only.
    static var searchModel: AgentCommand {
        var c = AgentCommand(
            name: "search-model",
            summary: "Better search, the optional multilingual search model: `sift search-model status|download|remove` (download and remove need --yes). Agents can read status only.",
            schema: object(["action": ["type": "string", "enum": ["status", "download", "remove"], "description": "Default: status"]]),
            mutates: true
        ) { a in
            let action = (a["action"] as? String) ?? (a["args"] as? [String])?.first ?? "status"
            let bs = BetterSearch.shared
            if action != "status" {
                if bool(a, "_mcp") { throw AgentError("not_allowed", "Agents can read Better search's status only; the person starts or removes it in Sift.") }
                if !bool(a, "yes") { throw AgentError("needs_yes", "sift search-model \(action) changes what is on this Mac: add --yes.") }
            }
            switch action {
            case "status":
                return await bs.status()
            case "download":
                guard BetterSearch.supported else { throw AgentError("unsupported", "Better search needs a Mac with Apple silicon and macOS 15.") }
                let log = { (s: String) in FileHandle.standardError.write(Data((s + "\n").utf8)) }
                let id = await bs.observe { s in
                    switch s.phase {
                    case .downloading: log(String(format: "Downloading %.0f of %.0f MB", Double(s.downloadedBytes) / 1e6, Double(s.downloadBytes) / 1e6))
                    case .verifying: log("Checking the download…")
                    case .preparing: log("Preparing \(s.prepared) of \(s.total) files")
                    case .waiting: log("Waiting: Low Power Mode or thermal pressure")
                    default: break
                    }
                }
                await bs.download()
                await bs.wait()
                await bs.stopObserving(id)
                let s = await bs.status()
                if [.failed, .mismatch, .noSpace, .offline].contains(s.phase) {
                    throw AgentError(s.phase.rawValue, s.error ?? (s.phase == .noSpace ? "Needs \(s.neededBytes / 1_000_000) MB; \(s.freeBytes / 1_000_000) MB free." : "The download did not finish."))
                }
                return s
            case "remove":
                let freed = await bs.remove()
                var s = await bs.status()
                s.error = nil
                return ["freed_bytes": AnyEncodable(freed), "status": AnyEncodable(s)]
            default:
                throw AgentError("usage", "sift search-model status|download|remove")
            }
        }
        c.mcpReadOnlySchema = object([:])
        return c
    }

    static func object(_ props: [String: Any], required: [String] = []) -> [String: Any] {
        ["type": "object", "properties": props, "required": required]
    }

    static func str(_ d: String) -> [String: Any] { ["type": "string", "description": d] }

    /// Throws `index_access_off` when agent access to the index is off. Every agent route into the index checks it.
    public static func indexAccess() throws -> Settings {
        let s = Settings.load()
        guard s.intelligence.agentIndexAccess else { throw AgentError("index_access_off", "Agent access to the index is off in Sift's Privacy settings.") }
        return s
    }

    static func file(_ a: [String: Any]) throws -> URL {
        guard let p = string(a, "path") else { throw AgentError("bad_args", "Pass a file path.") }
        let u = URL(fileURLWithPath: (p as NSString).expandingTildeInPath).standardizedFileURL
        guard FileManager.default.fileExists(atPath: u.path) else { throw AgentError("not_found", "No such file: \(p)") }
        return u
    }

    static func agentHit(_ h: SearchHit) -> AgentSearchHit {
        let a = h.file.analysis
        return AgentSearchHit(path: h.file.path, name: h.file.url.lastPathComponent, original_name: h.file.originalName, kind: a.kind.rawValue,
                              category: a.category, who: a.who, amount: a.amount, date: a.date.map { Format.date($0) },
                              score: (h.score * 1000).rounded() / 1000, related_only: h.isRelated, snippet: h.snippet,
                              sorted: h.file.isSorted)
    }
}
