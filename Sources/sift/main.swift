import Foundation
import SiftCore

let usage = """
sift \(Sift.version) — read, rename and sort files on your Mac. Nothing leaves your machine.

USAGE
  sift scan <path>...              Propose names and folders. Changes nothing. (--json prints a plan)
  sift apply <plan.json|->         Apply a plan from `scan --json` (edit new_name/category/include first)
  sift sort <path>... [--yes]      Scan and file the files Sift is sure about (--all: also the unsure ones)
  sift undo [<batch-id>]           Put a batch back (default: the latest)
  sift redo [<batch-id>]           Re-apply an undone batch
  sift history [--limit N]         Past batches
  sift search <words>              Find a sorted file by what it is
  sift why <file>                  Explain a name with the evidence Sift read
  sift read <file>                 Print the text Sift reads from a file (OCR, PDF text, transcript)
  sift inbox                       Files auto-sort held back for review
  sift duplicates <path>...        Identical and near-identical files, with the copy to keep
  sift rules [add <json>|remove <id>]   List or change rules
  sift watch <folder>...           Auto-sort new arrivals until stopped (sure files only)
  sift status                      Version, engines available, settings
  sift samples <folder>            Make messy sample files to try it on
  sift mcp                         Run as an MCP server over stdio (for Claude Code, Codex, Cursor…)
  sift commands                    More commands (ask, cleanup, tidy, …) from the command registry

OPTIONS
  --json        Machine-readable JSON on stdout (errors as {"error","code"} on stderr)
  --yes, -y     Don't ask before changing files
  --kev         Ask a local Kev decision model (127.0.0.1:8009) for a second opinion on folders
  --model URL   Use a local OpenAI-compatible model to refine names

EXIT CODES
  0 ok · 1 error · 2 usage · 3 nothing to do · 4 some files skipped
"""

var args = Array(CommandLine.arguments.dropFirst())
func flag(_ names: String...) -> Bool {
    let hit = args.contains { names.contains($0) }
    args.removeAll { names.contains($0) }
    return hit
}
func option(_ name: String) -> String? {
    guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
    let v = args[i + 1]; args.removeSubrange(i...(i + 1)); return v
}

let json = flag("--json")
let yes = flag("--yes", "-y")
let all = flag("--all")
let useKev = flag("--kev")
let modelURL = option("--model")
let limit = option("--limit").flatMap(Int.init) ?? 20
if flag("--help", "-h") { print(usage); exit(0) }
if args.isEmpty { FileHandle.standardError.write(Data((usage + "\n").utf8)); exit(2) }

let cmd = args.removeFirst()
let rest = args
let settings = Settings.load()

var steps: [NameRefiner] = []
if let m = modelURL, let u = URL(string: m) { steps.append(LocalModelRefiner(endpoint: u)) }
if useKev { steps.append(KevRefiner(endpoint: URL(string: settings.kevEndpoint) ?? URL(string: "http://127.0.0.1:8009")!)) }
let refiner: NameRefiner? = ["mcp", "bench"].contains(cmd) ? nil : (steps.isEmpty ? await Engines.refiner(settings: settings) : (steps.count == 1 ? steps[0] : ChainRefiner(steps: steps)))

let isTTY = isatty(STDOUT_FILENO) != 0 && !json
func dim(_ s: String) -> String { isTTY ? "\u{1B}[2m\(s)\u{1B}[0m" : s }
func bold(_ s: String) -> String { isTTY ? "\u{1B}[1m\(s)\u{1B}[0m" : s }
func cyan(_ s: String) -> String { isTTY ? "\u{1B}[36m\(s)\u{1B}[0m" : s }

func emit<T: Encodable>(_ v: T) {
    let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    print(String(decoding: try! e.encode(v), as: UTF8.self))
}

func fail(_ e: Error) -> Never {
    let err = (e as? AgentError) ?? AgentError("error", "\(e)")
    if json {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        FileHandle.standardError.write(try! enc.encode(err) + Data("\n".utf8))
    } else {
        FileHandle.standardError.write(Data("sift: \(err.error)\n".utf8))
    }
    exit(["nothing_to_undo", "nothing_to_redo", "nothing_to_do"].contains(err.code) ? 3 : 1)
}

func usageError(_ message: String) -> Never {
    if json {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        FileHandle.standardError.write(try! enc.encode(AgentError("usage", message)) + Data("\n".utf8))
    } else {
        FileHandle.standardError.write(Data("sift: \(message)\n\n\(usage)\n".utf8))
    }
    exit(2)
}

func need(_ n: Int, _ what: String) {
    if rest.count < n { usageError("\(cmd): missing \(what)") }
}

func describe(_ f: AgentFile) -> String {
    let band = f.band == "sure" ? "" : f.band == "check" ? "  ⚠︎ " + (f.doubts.first ?? "check") : "  · " + (f.left_alone_reason ?? "left alone")
    let dest = f.moves ? cyan("[\((f.destination as NSString).lastPathComponent)]") : dim("[stays]")
    var s = dim(f.original_name) + "\n  → " + bold(f.new_name) + "  " + dest + band
    let facts = [f.who.map { "who: \($0)" }, f.date.map { "date: \($0)" }, f.amount.map { "amount: \($0)" }, f.place.map { "place: \($0)" }].compactMap { $0 }
    if !facts.isEmpty { s += "\n  " + dim(f.kind + " · " + facts.joined(separator: " · ")) }
    return s
}

func printApply(_ r: AgentApplyResult) -> Never {
    if json { emit(r) } else {
        print("Sorted \(r.moved) file\(r.moved == 1 ? "" : "s")." + (r.batch.map { dim("  batch \($0.id) — `sift undo` puts it back") } ?? ""))
        for s in r.skipped { print("  skipped \((s.path as NSString).lastPathComponent): \(s.reason)") }
    }
    exit(r.moved == 0 ? 3 : (r.skipped.isEmpty ? 0 : 4))
}

func confirm(_ prompt: String) -> Bool {
    if yes { return true }
    guard isatty(STDIN_FILENO) != 0 else {
        usageError("refusing to change files without --yes when not interactive")
    }
    print(prompt + " [y/N] ", terminator: "")
    return readLine()?.lowercased().hasPrefix("y") == true
}

do {
    switch cmd {
    case "scan":
        need(1, "a file or folder")
        let plan = try await AgentAPI.scan(rest, settings: settings, refiner: refiner)
        if json { emit(plan) } else {
            plan.items.compactMap(\.file).forEach { print(describe($0)) }
            let sure = plan.items.filter(\.include).count
            print(dim("\n\(plan.items.count) files · \(sure) sure. `sift sort` files the sure ones; `sift scan --json > plan.json` then `sift apply plan.json` for full control."))
        }
        exit(plan.items.isEmpty ? 3 : 0)

    case "apply":
        need(1, "a plan file (or - for stdin)")
        let data = rest[0] == "-" ? FileHandle.standardInput.readDataToEndOfFile() : try Data(contentsOf: URL(fileURLWithPath: (rest[0] as NSString).expandingTildeInPath))
        guard let plan = try? JSONDecoder().decode(Plan.self, from: data) else { throw AgentError("bad_plan", "Not a Sift plan. Make one with `sift scan --json`.") }
        let n = plan.items.filter(\.include).count
        guard n > 0 else { throw AgentError("nothing_to_do", "No items have include: true.") }
        guard confirm("Apply \(n) changes?") else { exit(3) }
        printApply(try await AgentAPI.apply(plan, settings: settings))

    case "sort":
        need(1, "a file or folder")
        var plan = try await AgentAPI.scan(rest, settings: settings, refiner: refiner)
        if all { for i in plan.items.indices where plan.items[i].file?.band != "left_alone" { plan.items[i].include = true } }
        if !json { plan.items.filter(\.include).compactMap(\.file).forEach { print(describe($0)) } }
        let n = plan.items.filter(\.include).count
        guard n > 0 else { throw AgentError("nothing_to_do", "Nothing Sift is sure about. Try `sift scan`.") }
        guard confirm("\nSort \(n) files?") else { exit(3) }
        printApply(try await AgentAPI.apply(plan, settings: settings))

    case "undo", "redo":
        let (b, errs) = cmd == "undo" ? try await AgentAPI.undo(batchID: rest.first) : try await AgentAPI.redo(batchID: rest.first)
        if json {
            struct R: Encodable { let batch: AgentBatch; let problems: [String] }
            emit(R(batch: b, problems: errs))
        } else {
            print("\(cmd == "undo" ? "Put back" : "Re-applied") \(b.items.count - errs.count) files.")
            errs.forEach { print("  ! \($0)") }
        }
        exit(errs.isEmpty ? 0 : 4)

    case "history":
        let h = await AgentAPI.history(limit: limit)
        if json { emit(h) } else {
            if h.isEmpty { print("No changes yet.") }
            for b in h {
                print("\(b.date)  \(b.origin)  \(b.items.count) files\(b.undone ? "  (undone)" : "")  \(dim(b.id))")
                for m in b.items.prefix(5) { print("   \((m.from as NSString).lastPathComponent) → \(m.category)/\((m.to as NSString).lastPathComponent)") }
                if b.items.count > 5 { print(dim("   … \(b.items.count - 5) more")) }
            }
        }

    case "search":
        need(1, "what to search for")
        if json { _ = try AgentCommands.indexAccess() }
        let hits = await AgentAPI.search(rest.joined(separator: " "), limit: limit)
        if json { emit(hits); if hits.isEmpty { exit(3) } } else {
            if hits.isEmpty { print("No matches."); exit(3) }
            for h in hits { print(bold(h.name) + "  " + dim("\(h.category) · \(h.path)") + "\n  " + dim(h.snippet)) }
        }

    case "why":
        need(1, "a file")
        let w = try await AgentAPI.why(rest[0], settings: settings, refiner: refiner)
        if json { emit(w) } else {
            print(bold(w.name) + (w.original_name.map { dim("  was \($0)") } ?? ""))
            print("  \(w.kind) · \(w.category) · \(w.band) · \(w.engine)")
            for e in w.evidence { print("  \(e.field): \(e.text)") }
            for r in w.reasons { print("  · \(r)") }
            for d in w.doubts { print("  ⚠︎ \(d)") }
        }

    case "read":
        need(1, "a file")
        if json { _ = try AgentCommands.indexAccess() }
        let u = URL(fileURLWithPath: (rest[0] as NSString).expandingTildeInPath)
        guard FileManager.default.fileExists(atPath: u.path) else { throw AgentError("not_found", "No such file: \(rest[0])") }
        let x = await Extractor.extract(u)
        struct R: Encodable { let path: String; let pages: Int; let text: String; let image_labels: [String] }
        if json { emit(R(path: u.path, pages: x.pageCount, text: x.text, image_labels: x.imageLabels)) } else { print(x.text) }

    case "inbox":
        let items = await AgentAPI.inbox()
        if json { emit(items) } else { if items.isEmpty { print("Nothing needs you.") }; items.forEach { print(describe($0)) } }

    case "duplicates":
        need(1, "a file or folder")
        let sets = Duplicates.sets(try AgentAPI.files(rest, settings: settings))
        struct S: Encodable { let kind: String; let keep: String; let copies: [String]; let recoverable_bytes: Int }
        let out = sets.map { s in S(kind: s.kind.rawValue, keep: s.members[s.keep].url.path, copies: s.members.map(\.url.path), recoverable_bytes: s.recoverable) }
        if json { emit(out); if out.isEmpty { exit(3) } } else {
            if out.isEmpty { print("No duplicates."); exit(3) }
            for s in out { print("\(s.kind): keep \((s.keep as NSString).lastPathComponent)"); s.copies.filter { $0 != s.keep }.forEach { print("   extra \(($0 as NSString).lastPathComponent)") } }
        }

    case "rules":
        var s = settings
        if rest.first == "add" {
            need(2, "a rule as JSON")
            var obj = (try JSONSerialization.jsonObject(with: Data(rest[1].utf8)) as? [String: Any]) ?? [:]
            obj["id"] = obj["id"] ?? UUID().uuidString; obj["enabled"] = obj["enabled"] ?? true
            s.rules.append(try JSONDecoder().decode(AgentRule.self, from: JSONSerialization.data(withJSONObject: obj)).rule())
            s.save()
        } else if rest.first == "remove" {
            need(2, "a rule id")
            s.rules.removeAll { $0.id.uuidString == rest[1] }; s.save()
        }
        let rules = s.rules.map(AgentRule.init)
        if json { emit(rules) } else {
            if rules.isEmpty { print("No rules yet.") }
            rules.forEach { print("\($0.section): when \($0.subject) is \"\($0.value)\"" + ($0.also ?? []).map { " and \($0.subject) is \"\($0.value)\"" }.joined() + " → \($0.action)\($0.argument.map { " \"\($0)\"" } ?? "")  \(dim($0.id))") }
        }

    case "status", "doctor":
        let d = await AgentAPI.doctor(settings: settings)
        if json { emit(d) } else {
            print("sift \(d.version) · \(d.macos)\ndata: \(d.data_directory)")
            for (k, v) in d.engines.sorted(by: { $0.key < $1.key }) { print("  \(v ? "✓" : "·") \(k)") }
            print("\(d.indexed_files) files indexed · \(d.batches) batches in history")
        }

    case "watch":
        need(1, "a folder")
        let folders = rest.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath).standardizedFileURL }
        FileHandle.standardError.write(Data("Watching \(folders.map(\.lastPathComponent).joined(separator: ", ")). Ctrl-C to stop.\n".utf8))
        let watcher = FolderWatcher { urls in
            Task {
                let r = await AutoSorter.handle(urls, settings: Settings.load(), refiner: refiner)
                if json {
                    struct Event: Encodable { let batch: AgentBatch?; let held: [AgentFile] }
                    emit(Event(batch: r.batch.map(AgentBatch.init), held: r.held.map { AgentFile($0, settings: settings) }))
                } else {
                    for m in r.batch?.moves ?? [] { print("✓ \(m.from.lastPathComponent) → \(m.category)/\(m.to.lastPathComponent)") }
                    for p in r.held { print("? \(p.originalName) waits in the Inbox: \(p.analysis.doubts.first ?? "not sure")") }
                }
            }
        }
        watcher.watch(folders)
        while true { try await Task.sleep(for: .seconds(3600)) }

    case "samples":
        let dir = URL(fileURLWithPath: ((rest.first ?? "~/Desktop/Sift Samples") as NSString).expandingTildeInPath)
        let made = try Samples.make(in: dir)
        if json { emit(made.map(\.path)) } else { print("Made \(made.count) messy files in \(dir.path)") }

    case "mcp":
        await MCPServer().runStdio()

    case "bench":
        // Developer benchmark on a synthetic corpus (scripts/bench). Needs SIFT_DATA_DIR.
        need(1, "a scratch folder")
        var o = Bench.Options(dir: URL(fileURLWithPath: (rest[0] as NSString).expandingTildeInPath))
        if let n = option("--files").flatMap(Int.init) { o.files = n }
        if let l = option("--label") { o.label = l }
        if let acc = option("--accuracy") {
            let names = option("--strategies").map { $0.split(separator: ",").compactMap { OCRStrategy(rawValue: String($0)) } } ?? OCRStrategy.allCases
            let report = try await AccuracySet.run(URL(fileURLWithPath: acc), strategies: names) { FileHandle.standardError.write(Data(($0 + "\n").utf8)) }
            print(report); exit(0)
        }
        if flag("--search") {
            var so = SearchEval.Options(dir: o.dir)
            if let n = option("--distractors").flatMap(Int.init) { so.distractors = n }
            if let m = option("--models") { so.models = m.split(separator: ",").map(String.init) }
            if let g = option("--gemma2-dir") { so.gemma2Dir = URL(fileURLWithPath: (g as NSString).expandingTildeInPath) }
            let report = try await SearchEval.run(so) { FileHandle.standardError.write(Data(($0 + "\n").utf8)) }
            print(report); exit(0)
        }
        if let m = option("--embed-probe") {
            print(EmbedProbe.run(model: URL(fileURLWithPath: (m as NSString).expandingTildeInPath)) { FileHandle.standardError.write(Data(($0 + "\n").utf8)) })
            exit(0)
        }
        if let probe = option("--gate-probe") {
            let prefix = option("--prefix") ?? ""
            let urls = try FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: probe), includingPropertiesForKeys: nil)
                .filter { u in ["jpg", "jpeg", "png"].contains(u.pathExtension.lowercased()) && u.lastPathComponent.hasPrefix(prefix) }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            print(Bench.gateProbe(urls)); exit(0)
        }
        if let probe = option("--ocr-probe") {
            let urls = Scanner.candidates(in: URL(fileURLWithPath: probe), settings: Settings()).filter { ["jpg", "jpeg", "png", "heic"].contains($0.pathExtension.lowercased()) }
            print(Bench.ocrProbe(urls)); exit(0)
        }
        if let w = option("--extract-width").flatMap(Int.init) {
            let corpus = o.dir.appendingPathComponent("corpus-\(o.files)")
            var urls = Scanner.candidates(in: corpus, settings: Settings())
            if let only = option("--ext") { urls = urls.filter { only.split(separator: ",").contains(Substring($0.pathExtension.lowercased())) } }
            print("extract width \(w): \(urls.count) files", String(format: "%.0f ms", await Bench.extractOnly(urls, width: w)), "peak", Bench.peakMemoryMB(), "MB")
            exit(0)
        }
        let r = try await Bench.run(o) { FileHandle.standardError.write(Data(($0 + "\n").utf8)) }
        let out = o.dir.appendingPathComponent("bench-\(o.label).json")
        try JSONSerialization.data(withJSONObject: r.json, options: [.prettyPrinted, .sortedKeys]).write(to: out)
        if json { print(String(decoding: try JSONSerialization.data(withJSONObject: r.json, options: [.prettyPrinted, .sortedKeys]), as: UTF8.self)) }
        else { print(r.markdown) }

    case "commands":
        // Every registered command (core ones above plus the workstream registry).
        struct C: Encodable { let name: String; let summary: String; let mutates: Bool }
        let list = AgentCommands.all.map { C(name: $0.name, summary: $0.summary, mutates: $0.mutates) }
        if json { emit(list) } else { list.forEach { print("  sift \($0.name.padding(toLength: 14, withPad: " ", startingAt: 0)) \($0.summary)") } }

    default:
        guard let c = AgentCommands.named(cmd) else { usageError("unknown command \(cmd)") }
        let readOnly = ["agent", "search-model"].contains(cmd) && (rest.first ?? "status") == "status"
        if c.mutates, !readOnly, !yes, isatty(STDIN_FILENO) == 0 { usageError("refusing to change files without --yes when not interactive") }
        var cliArgs = AgentCommands.arguments(fromCLI: rest)
        if yes { cliArgs["yes"] = true }
        let result = try await c.run(cliArgs)
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        print(String(decoding: try e.encode(AnyEncodable(result)), as: UTF8.self))
    }
} catch {
    fail(error)
}
