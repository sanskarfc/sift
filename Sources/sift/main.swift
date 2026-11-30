import Foundation
import SiftCore

let usage = """
sift — read, rename and sort files on your Mac. Nothing leaves your machine.

  sift scan <folder|file>...   Show what Sift would name and where it would file things
  sift sort <folder|file>...   Rename and sort (asks first; --yes to skip)
  sift undo [--all]            Put the last batch back (or everything)
  sift history                 List past batches
  sift search <words>          Find a sorted file by what it is
  sift why <file>              Explain a name Sift gave
  sift watch <folder>...        Auto-sort new arrivals (sure files only; the rest wait in the Inbox)
  sift redo                    Re-apply the last undone batch
  sift samples <folder>        Create messy sample files to try it on

Options: --json  machine-readable output   --model <url>  use a local OpenAI-compatible model
         --kev   ask a local Kev server (127.0.0.1:8009) for a second opinion on folders
"""

var args = Array(CommandLine.arguments.dropFirst())
let json = args.contains("--json"); args.removeAll { $0 == "--json" }
let yes = args.contains("--yes") || args.contains("-y"); args.removeAll { $0 == "--yes" || $0 == "-y" }
var refiner: NameRefiner?
let useKev = args.contains("--kev"); args.removeAll { $0 == "--kev" }
if let i = args.firstIndex(of: "--model"), i + 1 < args.count, let u = URL(string: args[i + 1]) {
    refiner = LocalModelRefiner(endpoint: u); args.removeSubrange(i...(i + 1))
}
if useKev { refiner = refiner.map { ChainRefiner(steps: [$0, KevRefiner()]) } ?? KevRefiner() }
guard let cmd = args.first else { print(usage); exit(0) }
let rest = Array(args.dropFirst())
let settings = Settings.load()

func urls(_ paths: [String]) -> [URL] {
    paths.flatMap { p -> [URL] in
        let u = URL(fileURLWithPath: (p as NSString).expandingTildeInPath).standardizedFileURL
        var dir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: u.path, isDirectory: &dir) else { FileHandle.standardError.write(Data("no such file: \(p)\n".utf8)); return [] }
        return dir.boolValue ? Scanner.candidates(in: u, settings: settings) : [u]
    }
}

func describe(_ p: Proposal) -> String {
    let a = p.analysis
    let dest = Scanner.destination(for: p, settings: settings).lastPathComponent
    var s = "\u{1B}[2m\(p.originalName)\u{1B}[0m\n  → \u{1B}[1m\(p.newName)\u{1B}[0m  \u{1B}[36m[\(dest)]\u{1B}[0m  \(Int(a.confidence * 100))%"
    let facts = [a.who.map { "who: \($0)" }, a.amount.map { "amount: \($0)" }, a.date.map { "date: \(Format.date($0))" }, a.place.map { "place: \($0)" }].compactMap { $0 }
    if !facts.isEmpty { s += "\n  \u{1B}[2m\(a.kind.label) · " + facts.joined(separator: " · ") + "\u{1B}[0m" }
    return s
}

func printJSON<T: Encodable>(_ v: T) {
    let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; e.dateEncodingStrategy = .iso8601
    print(String(decoding: try! e.encode(v), as: UTF8.self))
}

switch cmd {
case "scan", "sort":
    let files = urls(rest)
    guard !files.isEmpty else { print("Nothing to sort."); exit(0) }
    let proposals = await Scanner.scan(files: files, settings: settings, refiner: refiner)
    if json { printJSON(proposals) } else { proposals.forEach { print(describe($0)) } }
    guard cmd == "sort" else { break }
    if !yes {
        print("\nSort \(proposals.count) files? [y/N] ", terminator: "")
        guard readLine()?.lowercased().hasPrefix("y") == true else { exit(0) }
    }
    let (batch, failures) = await Library.shared.apply(proposals, settings: settings, origin: .cli)
    for m in batch?.moves ?? [] {
        await SearchIndex.shared.record(m.analysis, text: m.analysis.excerpt, at: m.to, originalName: m.from.lastPathComponent)
    }
    await SearchIndex.shared.flush()
    print("Sorted \(batch?.moves.count ?? 0) files." + (failures.isEmpty ? "" : " \(failures.count) skipped."))
    for (p, e) in failures { print("  \(p.originalName): \(e)") }
case "undo":
    let lib = Library.shared
    let all = rest.contains("--all")
    var count = 0
    repeat {
        guard let b = await lib.lastBatch() else { break }
        let errs = await lib.undo(batch: b.id)
        count += b.active.count
        errs.forEach { print("  ! \($0)") }
    } while all
    print(count == 0 ? "Nothing to undo." : "Put \(count) files back.")
case "history":
    let h = await Library.shared.history()
    if json { printJSON(h) } else {
        for b in h {
            print("\(Format.date(b.date, format: "yyyy-MM-dd HH:mm"))  \(b.origin.rawValue)  \(b.active.count)/\(b.moves.count) files\(b.isUndone ? "  (undone)" : "")")
            for m in b.moves.prefix(5) { print("   \(m.from.lastPathComponent) → \(m.category)/\(m.to.lastPathComponent)") }
        }
    }
case "search":
    let hits = await SearchIndex.shared.search(rest.joined(separator: " "))
    if hits.isEmpty { print("No matches.") }
    for h in hits { print("\(h.file.url.lastPathComponent)  \u{1B}[2m\(h.file.analysis.category) · \(String(format: "%.2f", h.score))\n  \(h.snippet)\u{1B}[0m") }
case "why":
    guard let f = urls(rest).first else { exit(1) }
    if let e = await SearchIndex.shared.entry(for: f) {
        let a = e.analysis
        print("\(f.lastPathComponent)\n  was \(e.originalName)\n  \(a.kind.label) · \(a.engine)")
        for ev in a.evidence { print("  \(ev.field.rawValue): \(ev.text)") }
        for r in a.reasons { print("  · \(r)") }
    } else {
        let p = await Scanner.propose(f, settings: settings, refiner: refiner)
        print(describe(p)); p.analysis.evidence.forEach { print("  \($0.field.rawValue): \($0.text)") }; p.analysis.reasons.forEach { print("  · \($0)") }
    }
case "redo":
    guard let b = await Library.shared.lastUndone() else { print("Nothing to redo."); exit(0) }
    let errs = await Library.shared.redo(batch: b.id)
    errs.forEach { print("  ! \($0)") }
    print("Re-applied \(b.moves.count - errs.count) files.")
case "watch":
    let folders = rest.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
    guard !folders.isEmpty else { print(usage); exit(1) }
    print("Watching \(folders.map(\.lastPathComponent).joined(separator: ", ")). Ctrl-C to stop.")
    let watcher = FolderWatcher { urls in
        Task {
            let r = await AutoSorter.handle(urls, settings: Settings.load(), refiner: refiner)
            for m in r.batch?.moves ?? [] { print("✓ \(m.from.lastPathComponent) → \(m.category)/\(m.to.lastPathComponent)") }
            for p in r.held { print("? \(p.originalName) waits in the Inbox: \(p.analysis.doubts.first ?? "not sure")") }
        }
    }
    watcher.watch(folders)
    while true { try await Task.sleep(for: .seconds(3600)) }
case "samples":
    let dir = URL(fileURLWithPath: ((rest.first ?? "~/Desktop/Sift Samples") as NSString).expandingTildeInPath)
    let made = try Samples.make(in: dir)
    print("Made \(made.count) messy files in \(dir.path)")
default:
    print(usage)
}
