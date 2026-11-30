import AppKit
import SwiftUI
import SiftCore

/// Development driver. With SIFT_DEBUG=<file>, Sift reads one command per line from that file and writes the
/// window numbers of its open windows to <file>.windows, so the interface can be driven and captured from a script.
@MainActor
enum Debug {
    nonisolated(unsafe) static var safe = ProcessInfo.processInfo.environment["SIFT_DEBUG"] != nil || ProcessInfo.processInfo.environment["SIFT_DATA_DIR"] != nil
    nonisolated(unsafe) static var pinPanels = false
    /// Stand in for the system's Reduce Motion and Increase Contrast, so both can be checked without changing the Mac's settings.
    nonisolated(unsafe) static var reduceMotion = ProcessInfo.processInfo.environment["SIFT_REDUCE_MOTION"] != nil
    nonisolated(unsafe) static var increaseContrast = ProcessInfo.processInfo.environment["SIFT_INCREASE_CONTRAST"] != nil
    nonisolated(unsafe) static var reduceTransparency = ProcessInfo.processInfo.environment["SIFT_REDUCE_TRANSPARENCY"] != nil
    private static var timer: Timer?

    /// SIFT_PERF_LAUNCH=<file>: once the main window has drawn its first frame, write the milliseconds since
    /// the process started to <file> and quit (scripts/bench-launch).
    /// Milliseconds from process start to applicationDidFinishLaunching (SIFT_PERF_LAUNCH).
    nonisolated(unsafe) static var launchMark = 0.0
    /// Process start → main, and → app model ready.
    nonisolated(unsafe) static var mainMark = (0.0, 0.0)

    static func firstFrame(_ w: NSWindow) {
        guard let path = ProcessInfo.processInfo.environment["SIFT_PERF_LAUNCH"] else { return }
        RunLoop.main.perform {
            w.displayIfNeeded()
            CATransaction.flush()
            try? String(format: "%.1f main=%.1f model=%.1f finishLaunching=%.1f", Perf.msSinceProcessStart(), mainMark.0, mainMark.1, launchMark).write(toFile: path, atomically: true, encoding: .utf8)
            exit(0)
        }
    }

    static func start() {
        guard let path = ProcessInfo.processInfo.environment["SIFT_DEBUG"] else { return }
        pinPanels = true
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
            Task { @MainActor in
                if let text = try? String(contentsOfFile: path, encoding: .utf8), !text.isEmpty {
                    try? "".write(toFile: path, atomically: true, encoding: .utf8)
                    for line in text.split(separator: "\n") { run(String(line)) }
                }
                var w = AppDelegate.shared.windowNumbers
                CompactPanel.shared.windowNumbers.forEach { w[$0] = $1 }
                if let n = Toasts.shared.windowNumber { w["toast"] = n }
                if let n = CommandBar.shared.windowNumber { w["bar"] = n }
                if let n = CompareWindow.shared.windowNumber { w["compare"] = n }
                if let n = AppDelegate.shared.statusBar?.popoverWindowNumber { w["popover"] = n }
                let out = w.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: "\n")
                try? out.write(toFile: path + ".windows", atomically: true, encoding: .utf8)
            }
        }
    }

    /// Writes what the 0.2.0 panes hold to <SIFT_DEBUG>.state, so a script can check them without a screenshot.
    static func dump() {
        let m = AppModel.shared
        var out: [String] = []
        switch AskState.shared.phase {
        case .answer(let a):
            out.append("ask.route \(a.route)")
            out.append("ask.headline \(a.headline ?? "-")")
            out.append("ask.text \(a.text)")
            out.append("ask.rows \(a.rows.count) ask.citations \(a.citations.count) ask.totals \(a.totals.joined(separator: " + "))")
            for c in a.citations { out.append("ask.cite \(c.id) \(c.url.lastPathComponent) p\(c.page) box=\(c.box != nil) \(c.quote.prefix(60))") }
        case .failed(let a, let b): out.append("ask.failed \(a) \(b)")
        case .asking(let q): out.append("ask.asking \(q)")
        case .empty: out.append("ask.empty")
        }
        let c = CleanupState.shared
        for sc in m.scans { out.append("scan.phase \(sc.phase) \(sc.name) \(sc.done)/\(sc.total)") }
        out.append("cleanup.phase \(c.phase) items \(c.items.count) checked \(c.checked.count)")
        for i in c.items { out.append("cleanup.item \(i.section.rawValue) \(i.url.lastPathComponent) best=\(i.best) \(i.reason)") }
        if let r = c.result { out.append("cleanup.result count \(r.count) batch \(r.batch?.uuidString ?? "nil") failures \(r.failures.count)") }
        let t = TidyState.shared
        out.append("tidy.phase \(t.phase) root \(t.root?.lastPathComponent ?? "-")")
        for g in t.groups { out.append("tidy.group \(g.name) checked=\(g.checked) suggested=\(g.suggested) [\(g.folders.map(\.url.lastPathComponent).joined(separator: ", "))]") }
        out.append("tidy.others [\(t.others.map { $0.url.lastPathComponent + ($0.siftCreated ? "*" : "") }.joined(separator: ", "))]")
        for r in m.settings.rules { out.append("rule \(r.enabled ? "on" : "off") \(r.sentence) also=\(r.also.count)") }
        for b in m.history.prefix(8) { out.append("batch \(b.origin.rawValue) \(b.isUndone ? "undone" : "active") \(b.moves.count) \(b.moves.first.map { $0.from.lastPathComponent + " -> " + $0.to.path } ?? "")") }
        out.append("bundling \(m.bundling)")
        out.append("settings fy=\(m.settings.sorting.financialYearStart) unopened=\(m.settings.sorting.unopenedMonths) crawl=\(m.settings.intelligence.crawlFolders) sounds=\(m.settings.system.sounds)")
        try? out.joined(separator: "\n").write(toFile: (ProcessInfo.processInfo.environment["SIFT_DEBUG"] ?? "/dev/null") + ".state", atomically: true, encoding: .utf8)
    }

    static func run(_ line: String) {
        let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
        let arg = parts.count > 1 ? parts[1] : ""
        let m = AppModel.shared
        var scan: FolderScan? { if case .folder(let u) = m.pane { return m.scan(for: u) }; return m.scans.first }
        switch parts.first ?? "" {
        case "main": AppDelegate.shared.showMain()
        case "onboarding": m.prefs.onboarded = false; AppDelegate.shared.showOnboarding()
        case "onbdone": AppDelegate.shared.finishOnboarding()
        case "onbstep": OnboardingFlow.shared.useSamples = true; withAnimation(Theme.Motion.glide) { OnboardingFlow.shared.step = Int(arg) ?? 0 }
        case "settings": AppDelegate.shared.showSettings(tab: SettingsTab(rawValue: arg) ?? .general)
        case "samples": m.makeSamples()
        case "folder": m.addFolder(URL(fileURLWithPath: arg))
        case "read": if let s = scan { m.read(s) }
        case "sort": if let s = scan { m.sort(s) }
        case "done": if let s = scan { m.dismissResult(s) }
        case "checkall": if let s = scan { for i in s.actionable { m.update(i.url) { $0.checked = true } } }
        case "leftalone": scan?.showLeftAlone = true
        case "select": if let s = scan, let i = Int(arg), s.actionable.indices.contains(i) { m.selection = s.actionable[i].url }
        case "selectname": m.selection = (scan?.items.first { $0.url.lastPathComponent.contains(arg) })?.url ?? m.inbox.first { $0.source.lastPathComponent.contains(arg) }?.source ?? m.library.first { $0.url.lastPathComponent.contains(arg) }?.url
        case "inspector": withAnimation(Theme.Motion.glide) { m.inspectorOpen = arg != "off" }
        case "hover": m.hoverField = Field(rawValue: arg)
        case "zoom": m.zoomField = Field(rawValue: arg)
        case "edit": m.editing = m.selection
        case "setfield":
            let kv = arg.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2, let f = Field(rawValue: kv[0]), let s = m.selection { m.setField(f, to: kv[1], for: s) }
        case "pane":
            m.query = ""; m.searchActive = false
            switch arg {
            case "inbox": m.pane = .inbox
            case "all": m.pane = .allFiles
            case "duplicates": m.pane = .duplicates
            case "history": m.pane = .history
            case "rules": m.pane = .rules
            case "ask": m.pane = .ask
            case "cleanup": m.pane = .cleanup
            case "tidy": m.pane = .tidy
            default: if let f = m.folders.first(where: { $0.lastPathComponent == arg }) ?? m.folders.first { m.pane = .folder(f) } else { m.pane = .category(arg) }
            }
        case "search": m.searchActive = !arg.isEmpty; m.query = arg
        case "undo": m.undoLast()
        case "redo": m.redoLast()
        case "toast": Toasts.shared.show(.init(url: m.library.first?.url, line1: m.library.first.map { ($0.url.lastPathComponent as NSString).deletingPathExtension } ?? "Nimbus Cloud Services Invoice 2026-10-02 $138.80", line2: "Filed in Finance", button: "Undo") {})
        case "popover": AppDelegate.shared.statusBar?.toggle()
        case "bar": CommandBar.shared.show(arg)
        case "bardown": CommandBarState.shared.move(1)
        case "barrun": let s = CommandBarState.shared; if s.rows.indices.contains(s.selected) { s.run(s.rows[s.selected]) }
        case "searchdown": m.searchIndex += 1
        case "service": m.handleIncoming(arg.split(separator: "|").map { URL(fileURLWithPath: String($0)) }, sort: true)
        case "rename": m.handleIncoming(arg.split(separator: "|").map { URL(fileURLWithPath: String($0)) }, sort: false)
        case "arrived": Task { await m.arrived(arg.split(separator: "|").map { URL(fileURLWithPath: String($0)) }) }
        case "why": if let s = m.selection { CompactPanel.shared.showWhy(s) }
        case "rule":
            m.settings.rules.append(.alias("Nimbus Cloud Services", to: "Nimbus"))
            m.settings.rules.append(.route(.from, "Lumen Studio", to: "Work/Clients/Lumen"))
            m.settings.rules.append(.ignore(.inFolder, "~/Downloads/Torrents"))
        case "closepanels": CompactPanel.shared.close(); CommandBar.shared.hide()
        case "places": NSLog("SIFT places: %@", Places.nearest(lat: 15.49, lon: 73.82) ?? "nil")
        case "compare": if let d = m.duplicates.first(where: { $0.kind == .similar }) ?? m.duplicates.first { CompareWindow.shared.show(d) }
        case "ruleshow": if let r = m.settings.rules.first { m.libraryRule = r; m.pane = .allFiles }
        case "undoresult": if let id = scan?.result?.batchID { m.undo(batch: id) }
        case "resize":
            let wh = arg.split(separator: " ").compactMap { Double($0) }
            if wh.count == 2, let w = NSApp.windows.first(where: { $0.title == "Sift" }) { w.setFrame(NSRect(x: w.frame.minX, y: w.frame.minY, width: wh[0], height: wh[1]), display: true) }
        case "frames":
            let out = NSApp.windows.filter(\.isVisible).map { "\($0.title.isEmpty ? "untitled" : $0.title) \(Int($0.frame.minX)) \(Int($0.frame.minY)) \(Int($0.frame.width)) \(Int($0.frame.height))" }.joined(separator: "\n")
                + "\nstatus " + (AppDelegate.shared.statusBar?.buttonFrame.map { "\(Int($0.midX)) \(Int($0.midY))" } ?? "none")
                + "\nscreen " + (NSScreen.screens.first.map { "\(Int($0.frame.width)) \(Int($0.frame.height))" } ?? "")
            try? out.write(toFile: (ProcessInfo.processInfo.environment["SIFT_DEBUG"] ?? "/dev/null") + ".frames", atomically: true, encoding: .utf8)
        case "setcat": if let u = m.selection { m.setCategory(arg, for: u) }
        case "zoomin": m.zoomField = nil; m.pageZoom = min(4, m.pageZoom * 1.25)
        case "norules": m.settings.rules = []
        case "mksamples": _ = try? Samples.make(in: URL(fileURLWithPath: arg))
        case "autosort": m.settings.autoSort = arg != "off"
        case "appearance": NSApp.appearance = arg == "dark" ? NSAppearance(named: .darkAqua) : arg == "light" ? NSAppearance(named: .aqua) : nil
        case "ask": m.ask(arg)
        case "asktype": m.go(.ask); AskState.shared.clear(); AskState.shared.draft = arg
        case "cite":
            if case .answer(let a) = AskState.shared.phase, let c = a.citations.first(where: { $0.id == (Int(arg) ?? 1) }) { AskState.shared.source = c.id; m.show(c) }
        case "nocite": m.citation = nil
        // Synthetic documents, clutter and project folders for the 0.2.0 panes.
        case "fixdocs": FixtureFiles.documents(in: URL(fileURLWithPath: arg))
        case "fixclutter": FixtureFiles.clutter(in: URL(fileURLWithPath: arg))
        case "fixprojects": FixtureFiles.projects(in: URL(fileURLWithPath: arg))
        case "cleanup": m.go(.cleanup); if arg == "look" { CleanupState.shared.phase = .idle; CleanupState.shared.look() }
        case "cleancheck": if let s = CleanupSection(rawValue: arg) { CleanupState.shared.toggle(s) }
        case "cleanfilter": CleanupState.shared.filter = CleanupSection(rawValue: arg)
        case "cleanaction": CleanupState.shared.action = CleanupAction(rawValue: arg) ?? .trash
        case "cleanapply": CleanupState.shared.apply()
        case "cleanundo": CleanupState.shared.undo()
        case "cleancursor": let all = CleanupState.shared.items; if let i = Int(arg), all.indices.contains(i) { CleanupState.shared.cursor = all[i].id }
        case "tidy": m.go(.tidy); if let f = m.folders.first(where: { $0.lastPathComponent == arg }) { TidyState.shared.phase = .idle; TidyState.shared.look(in: f) }
        case "tidycursor": TidyState.shared.cursor = (TidyState.shared.groups.flatMap(\.folders) + TidyState.shared.others).first { $0.url.lastPathComponent == arg }?.url
        case "tidyshift": TidyState.shared.shift(Int(arg) ?? 1)
        case "tidyrename": TidyState.shared.renaming = TidyState.shared.groups.first?.id
        case "tidyname": let kv = arg.split(separator: "=", maxSplits: 1).map(String.init); if kv.count == 2, let i = TidyState.shared.groups.firstIndex(where: { $0.name == kv[0] }) { TidyState.shared.renaming = nil; TidyState.shared.groups[i].name = kv[1] }
        case "tidycheck": if let i = TidyState.shared.groups.firstIndex(where: { $0.name == arg }) { TidyState.shared.groups[i].checked.toggle() }
        case "tidyapply": TidyState.shared.apply()
        case "tidyundo": TidyState.shared.undo()
        case "pick": m.picked = Set((m.hits.map(\.file.url) + (m.query.isEmpty ? m.library.map(\.url) : [])).prefix(Int(arg) ?? 3))
        case "bulk":
            let urls = Array(m.picked).sorted { $0.path < $1.path }
            let kv = arg.split(separator: "=", maxSplits: 1).map(String.init)
            if kv.count == 2 { m.bulk = BulkRequest(kind: .rename, urls: urls, find: kv[0], with: kv[1]) } else { m.bulk = BulkRequest(kind: arg == "move" ? .move : arg == "trash" ? .trash : .rename, urls: urls) }
        case "rulefield": m.go(.rules); RuleDraft.shared.text = arg; DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { RuleDraft.shared.submit += 1 }
        case "reducemotion": reduceMotion = arg != "off"
        case "contrast": increaseContrast = arg != "off"; m.objectWillChange.send()
        case "reducetransparency": reduceTransparency = arg != "off"; m.objectWillChange.send()
        case "bulkclose": m.bulk = nil; m.bundling = false
        case "bundle": AppDelegate.shared.showMain(); m.bundling = true
        case "bundlezip": BundleDraft.shared.create += 1
        case "ruleconfirm": RuleDraft.shared.confirm += 1
        case "textsize": m.settings.appearance.textSize = Double(arg) ?? 1
        case "engine": m.settings.engine = arg
        case "dupes": m.pane = .duplicates
        case "hitches": if arg == "stop" { Hitches.stop() } else { Hitches.start(arg) }
        case "scroll": Hitches.scroll(ticks: Int(arg) ?? 200)
        case "bartype": Hitches.type(arg)
        case "dump": dump()
        case "quit": NSApp.terminate(nil)
        default: break
        }
    }
}
