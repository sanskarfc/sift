import AppKit
import SwiftUI
import SiftCore

/// Development driver. With SIFT_DEBUG=<file>, Sift reads one command per line from that file and writes the
/// window numbers of its open windows to <file>.windows, so the interface can be driven and captured from a script.
@MainActor
enum Debug {
    nonisolated(unsafe) static var safe = ProcessInfo.processInfo.environment["SIFT_DEBUG"] != nil || ProcessInfo.processInfo.environment["SIFT_DATA_DIR"] != nil
    nonisolated(unsafe) static var pinPanels = false
    private static var timer: Timer?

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
                if let n = SearchPanel.shared.windowNumber { w["search"] = n }
                if let n = CompareWindow.shared.windowNumber { w["compare"] = n }
                if let n = AppDelegate.shared.statusBar?.popoverWindowNumber { w["popover"] = n }
                let out = w.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: "\n")
                try? out.write(toFile: path + ".windows", atomically: true, encoding: .utf8)
            }
        }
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
            default: if let f = m.folders.first(where: { $0.lastPathComponent == arg }) ?? m.folders.first { m.pane = .folder(f) } else { m.pane = .category(arg) }
            }
        case "search": m.searchActive = !arg.isEmpty; m.query = arg
        case "undo": m.undoLast()
        case "redo": m.redoLast()
        case "toast": Toasts.shared.show(.init(url: m.library.first?.url, line1: m.library.first.map { ($0.url.lastPathComponent as NSString).deletingPathExtension } ?? "Nimbus Cloud Services Invoice 2026-10-02 $138.80", line2: "Filed in Finance", button: "Undo") {})
        case "popover": AppDelegate.shared.statusBar?.toggle()
        case "globalsearch": SearchPanel.shared.show(); if !arg.isEmpty { GlobalSearchState.shared.query = arg }
        case "searchdown": GlobalSearchState.shared.selected += 1; m.searchIndex += 1
        case "service": m.handleIncoming(arg.split(separator: "|").map { URL(fileURLWithPath: String($0)) }, sort: true)
        case "rename": m.handleIncoming(arg.split(separator: "|").map { URL(fileURLWithPath: String($0)) }, sort: false)
        case "arrived": Task { await m.arrived(arg.split(separator: "|").map { URL(fileURLWithPath: String($0)) }) }
        case "why": if let s = m.selection { CompactPanel.shared.showWhy(s) }
        case "rule":
            m.settings.rules.append(.alias("Nimbus Cloud Services", to: "Nimbus"))
            m.settings.rules.append(.route(.from, "Lumen Studio", to: "Work/Clients/Lumen"))
            m.settings.rules.append(.ignore(.inFolder, "~/Downloads/Torrents"))
        case "closepanels": CompactPanel.shared.close(); SearchPanel.shared.hide()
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
        case "quit": NSApp.terminate(nil)
        default: break
        }
    }
}
