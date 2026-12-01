import SwiftUI
import AppKit
import SiftCore

// MARK: - Commands

/// Something Sift can do, runnable from the command bar. Menu commands are read from the menu bar itself,
/// so the two can never drift apart.
struct AppCommand: Identifiable {
    let id: String
    let title: String
    /// Menu or area it belongs to ("File", "Go", "Settings").
    let group: String
    let symbol: String
    let keys: [String]
    var words = ""
    /// Why it cannot run now. Nil when it can.
    var blocked: String?
    let run: () -> Void
}

@MainActor
enum AppCommands {
    private static let symbols: [String: String] = [
        "About Sift": "info.circle", "Settings…": "gearshape", "Hide Sift": "eye.slash", "Quit Sift": "power",
        "Add Folder…": "folder.badge.plus", "Open": "arrow.up.forward.square", "Reveal in Finder": "folder", "Read Again": "arrow.clockwise", "Stop Reading": "stop.circle",
        "Sort Selected Files": "checkmark.circle", "Close Window": "xmark.square", "Undo Last Sort": "arrow.uturn.backward", "Redo": "arrow.uturn.forward", "Find": "magnifyingglass",
        "Leave Alone": "minus.circle", "Why This Name": "sparkle.magnifyingglass", "Quick Look": "eye", "Zoom In": "plus.magnifyingglass", "Zoom Out": "minus.magnifyingglass",
        "Actual Size": "1.magnifyingglass", "Inbox": "tray", "First Folder": "folder", "All Files": "square.stack", "Duplicates": "square.on.square", "History": "clock.arrow.circlepath",
        "Rules": "slider.horizontal.3", "Ask": "questionmark.bubble", "Cleanup": "archivebox", "Tidy": "rectangle.3.group", "Command Bar": "command", "Minimize": "minus.square",
        "Zoom": "arrow.up.left.and.arrow.down.right", "Sift": "macwindow", "Welcome to Sift": "hand.wave", "Try It on Sample Files": "doc.on.doc", "Bundle Receipts…": "doc.zipper",
    ]
    private static let synonyms: [String: String] = [
        "Settings…": "preferences prefs options", "Undo Last Sort": "undo revert put back", "Duplicates": "find duplicates dupes copies", "Quit Sift": "exit",
        "Cleanup": "clean up free space installers screenshots largest", "Tidy": "group folders organise organize", "Ask": "question answer", "Reveal in Finder": "show",
        "History": "changes undo log", "Read Again": "rescan scan refresh", "Add Folder…": "watch new", "Bundle Receipts…": "zip receipts export",
    ]
    private static let skipped: Set<String> = ["Cut", "Copy", "Paste", "Select All", "Command Bar"]

    static func keyCaps(_ item: NSMenuItem) -> [String] {
        guard !item.keyEquivalent.isEmpty else { return [] }
        var out: [String] = []
        let m = item.keyEquivalentModifierMask
        if m.contains(.control) { out.append("⌃") }
        if m.contains(.option) { out.append("⌥") }
        if m.contains(.shift) { out.append("⇧") }
        if m.contains(.command) { out.append("⌘") }
        switch item.keyEquivalent {
        case "\r": out.append("↩")
        case "\u{8}": out.append("⌫")
        default: out.append(item.keyEquivalent.uppercased())
        }
        return out
    }

    /// Every menu bar command, then the ones that depend on what the user has.
    static var all: [AppCommand] {
        let m = AppModel.shared
        var out: [AppCommand] = []
        for top in NSApp.mainMenu?.items ?? [] {
            guard let menu = top.submenu else { continue }
            for item in menu.items where !item.isSeparatorItem && !skipped.contains(item.title) {
                let closure = item as? ClosureItem
                let title = item.title == "Undo" ? "Undo Last Sort" : item.title
                out.append(AppCommand(id: "menu." + menu.title + "." + item.title, title: title, group: menu.title, symbol: symbols[title] ?? "command", keys: keyCaps(item),
                                      words: synonyms[title] ?? "", blocked: closure?.blocked?()) {
                    if let closure { closure.perform() } else if let action = item.action {
                        if menu.title != "Sift" { AppDelegate.shared.showMain() }
                        NSApp.sendAction(action, to: item.target, from: item)
                    }
                })
            }
        }
        for scan in m.scans {
            out.append(AppCommand(id: "sort." + scan.folder.path, title: L("Sort %@", scan.name), group: "Sort", symbol: "folder", keys: [], words: "read scan") {
                m.go(.folder(scan.folder)); if scan.phase == .idle || scan.phase == .done { m.read(scan) }
            })
            if EngineHub.tidy.isAvailable {
                out.append(AppCommand(id: "tidy." + scan.folder.path, title: L("Tidy %@", scan.name), group: "Tidy", symbol: "rectangle.3.group", keys: [], words: "group folders") {
                    m.go(.tidy); TidyState.shared.look(in: scan.folder)
                })
            }
        }
        out.append(AppCommand(id: "autosort", title: m.settings.autoSort ? L("Turn Auto-sort Off") : L("Turn Auto-sort On"), group: "Sort", symbol: "bolt", keys: [], words: "watch automatic",
                              blocked: m.folders.isEmpty ? L("No folders yet") : nil) { m.settings.autoSort.toggle() })
        // Opens the card; never starts a download.
        out.append(AppCommand(id: "settings.betterSearch", title: L("Better Search…"), group: "Settings", symbol: "character.magnify", keys: [],
                              words: "hindi languages multilingual semantic") { AppDelegate.shared.showSettings(tab: .engine) })
        for tab in SettingsTab.allCases where tab.isAvailable {
            out.append(AppCommand(id: "settings." + tab.rawValue, title: L("Settings: %@", tab.title), group: "Settings", symbol: tab.symbol, keys: [], words: "preferences") { AppDelegate.shared.showSettings(tab: tab) })
        }
        return out
    }

    /// Words in any order; each must start a word of the title, its group or its synonyms.
    static func match(_ query: String, in commands: [AppCommand]) -> [AppCommand] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        var scored: [(Int, AppCommand)] = []
        for c in commands {
            let title = c.title.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
            let extra = (c.group + " " + c.words).lowercased().split(separator: " ").map(String.init)
            var score = 0
            for w in words {
                if title.contains(where: { $0.hasPrefix(w) }) { score += 3 } else if extra.contains(where: { $0.hasPrefix(w) }) { score += 1 } else { score = -1; break }
            }
            if score < 0 { continue }
            if c.title.lowercased().hasPrefix(query.lowercased()) { score += 4 }
            if c.blocked != nil { score -= 1 }
            scored.append((score, c))
        }
        return scored.sorted { ($0.0, $1.1.title) > ($1.0, $0.1.title) }.map(\.1)
    }

    /// Four commands worth offering before anything is typed.
    static func suggested(from commands: [AppCommand]) -> [AppCommand] {
        let m = AppModel.shared
        var ids: [String] = []
        if let s = m.scans.first(where: { ($0.fileCount ?? 0) > 0 && $0.phase == .idle }) ?? m.scans.first { ids.append("sort." + s.folder.path) }
        if m.history.contains(where: { !$0.isUndone }) { ids.append("menu.Edit.Undo") }
        ids += ["menu.Go.Duplicates", "menu.Go.Cleanup"]
        if let s = m.scans.first { ids.append("tidy." + s.folder.path) }
        ids.append("menu.Go.Ask")
        return Array(ids.compactMap { id in commands.first { $0.id == id } }.prefix(4))
    }
}

/// True when a query reads as a question for Ask rather than words to search for.
func looksLikeQuestion(_ query: String) -> Bool {
    let q = query.trimmingCharacters(in: .whitespaces).lowercased()
    if q.hasSuffix("?") { return q.count > 3 }
    let words = q.split(separator: " ")
    guard words.count >= 3 else { return false }
    let openers: Set<String> = ["how", "what", "when", "where", "which", "who", "did", "do", "does", "is", "are", "total", "count", "list"]
    return openers.contains(String(words[0])) || q.hasPrefix("show me ")
}

// MARK: - State

enum BarRow: Identifiable {
    case file(IndexedFile)
    case command(AppCommand)
    case ask(String)
    var id: String {
        switch self {
        case .file(let f): "file." + f.path
        case .command(let c): c.id
        case .ask: "ask"
        }
    }
}

struct BarSection: Identifiable {
    let title: String
    let rows: [BarRow]
    var id: String { title }
}

@MainActor final class CommandBarState: ObservableObject {
    static let shared = CommandBarState()
    @Published var query = ""
    @Published var hits: [SearchHit] = []
    @Published var selected = 0
    @Published var focusToken = 0
    @Published var commands: [AppCommand] = []
    @Published var shown = false

    var sections: [BarSection] {
        let raw = query.trimmingCharacters(in: .whitespaces)
        if raw.isEmpty {
            let recent = AppModel.shared.library.prefix(5).map { BarRow.file($0) }
            return [BarSection(title: L("Suggested"), rows: AppCommands.suggested(from: commands).map { .command($0) }), BarSection(title: L("Recent"), rows: Array(recent))].filter { !$0.rows.isEmpty }
        }
        if raw.hasPrefix(">") {
            let q = String(raw.dropFirst()).trimmingCharacters(in: .whitespaces)
            let list = q.isEmpty ? commands : AppCommands.match(q, in: commands)
            return list.isEmpty ? [] : [BarSection(title: L("Commands"), rows: list.prefix(12).map { .command($0) })]
        }
        let canAsk = EngineHub.ask.isAvailable
        if raw.hasPrefix("?") {
            let q = String(raw.dropFirst()).trimmingCharacters(in: .whitespaces)
            return q.isEmpty || !canAsk ? [] : [BarSection(title: L("Ask"), rows: [.ask(q)])]
        }
        let order = searchOrder(query, hits, limit: 6)
        let files = BarSection(title: L("Files"), rows: (order.best + order.related).map { .file($0.file) })
        let matched = AppCommands.match(raw, in: commands)
        let cmds = BarSection(title: L("Commands"), rows: matched.prefix(5).map { .command($0) })
        let ask = BarSection(title: L("Ask"), rows: canAsk ? [.ask(raw)] : [])
        let commandFirst = matched.first.map { $0.title.lowercased().hasPrefix(raw.lowercased()) } ?? false
        let ordered = looksLikeQuestion(raw) ? [ask, files, cmds] : commandFirst || files.rows.isEmpty ? [cmds, files, ask] : [files, cmds, ask]
        return ordered.filter { !$0.rows.isEmpty }
    }

    var rows: [BarRow] { sections.flatMap(\.rows) }

    func move(_ by: Int) {
        let n = rows.count
        guard n > 0 else { return }
        selected = (selected + by + n) % n
    }

    func run(_ row: BarRow, reveal: Bool = false, why: Bool = false) {
        let m = AppModel.shared
        switch row {
        case .file(let f):
            CommandBar.shared.hide()
            if why { m.go(m.pane); m.selection = f.url; m.citation = nil; withAnimation(Theme.Motion.glide) { m.inspectorOpen = true } }
            else if reveal { m.reveal(f.url) } else { m.open(f.url) }
        case .command(let c):
            guard c.blocked == nil else { NSSound.beep(); return }
            CommandBar.shared.hide()
            DispatchQueue.main.async { c.run() }
        case .ask(let q):
            CommandBar.shared.hide()
            m.ask(q)
        }
    }
}

// MARK: - Panel

@MainActor
final class CommandBar: NSObject, NSWindowDelegate {
    static let shared = CommandBar()
    private var panel: PlainPanel?

    func toggle() { panel?.isVisible == true ? hide() : show() }

    func show(_ query: String = "") {
        let model = AppModel.shared
        if panel == nil {
            let p = PlainPanel(contentRect: NSRect(x: 0, y: 0, width: 640, height: 500), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true
            p.level = .modalPanel
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.delegate = self
            p.contentView = hosting(CommandBarView().environmentObject(model))
            panel = p
        }
        let state = CommandBarState.shared
        state.query = query; state.selected = 0; state.hits = []
        state.commands = AppCommands.all
        Task { await model.refreshLibrary() }
        if let v = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame {
            panel?.setFrameOrigin(NSPoint(x: v.midX - 320, y: v.maxY - v.height * 0.18 - 500))
        }
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
        state.focusToken += 1
        withAnimation(Theme.Motion.glide) { state.shown = true }
    }

    func hide() { panel?.orderOut(nil); CommandBarState.shared.shown = false }
    func windowDidResignKey(_ notification: Notification) { if Debug.pinPanels == false { hide() } }
    var windowNumber: Int? { panel?.isVisible == true ? panel?.windowNumber : nil }
}

struct CommandBarView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var state = CommandBarState.shared
    @FocusState private var focus: Bool
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var pointer = NSEvent.mouseLocation

    var body: some View {
        let sections = state.sections
        let rows = sections.flatMap(\.rows)
        let raw = state.query.trimmingCharacters(in: .whitespaces)
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: Theme.Space.m) {
                    Image(systemName: raw.hasPrefix(">") ? "command" : raw.hasPrefix("?") || looksLikeQuestion(raw) ? "questionmark.bubble" : "magnifyingglass")
                        .glyph(.large).foregroundStyle(.secondary).frame(width: 24)
                    TextField(L("Search, ask, or run a command"), text: $state.query)
                        .textFieldStyle(.plain).typo(.field)
                        .focused($focus)
                        .onKeyPress { press in key(press, rows) }
                        .onExitCommand { if state.query.isEmpty { CommandBar.shared.hide() } else { state.query = "" } }
                        .accessibilityLabel(L("Command bar"))
                    Text("esc").typo(.caption).foregroundStyle(.tertiary)
                        .padding(.horizontal, 6).frame(height: 20).background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous))
                }
                .padding(.horizontal, Theme.Space.l).frame(height: 60)
                Theme.hairline.frame(height: 0.5)
                if rows.isEmpty {
                    Text(raw.isEmpty ? L("Type to find a file, run a command or ask a question.") : L("Nothing matches “%@”.", raw)).typo(.body).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity).padding(.vertical, Theme.Space.xl)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                ForEach(sections) { s in
                                    Text(s.title).labelStyle().padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.s).padding(.bottom, Theme.Space.xs)
                                    ForEach(s.rows) { row in
                                        let i = rows.firstIndex { $0.id == row.id } ?? 0
                                        BarRowView(row: row, selected: i == state.selected, strong: contrast == .increased)
                                            .id(row.id)
                                            .onTapGesture { state.run(row) }
                                            // One highlight, not two: moving the pointer moves the selection, as the arrow keys do.
                                            .onContinuousHover { phase in
                                                // Only a pointer that actually moved: a bar that opens under a resting pointer keeps its first row selected.
                                                guard case .active = phase, NSEvent.mouseLocation != pointer else { return }
                                                pointer = NSEvent.mouseLocation
                                                if state.selected != i { state.selected = i }
                                            }
                                    }
                                }
                            }
                            .padding(Theme.Space.s)
                        }
                        .frame(maxHeight: 380).fixedSize(horizontal: false, vertical: true)
                        .onChange(of: state.selected) { _, i in if rows.indices.contains(i) { proxy.scrollTo(rows[i].id) } }
                    }
                }
                Theme.hairline.frame(height: 0.5)
                HStack(spacing: Theme.Space.m) {
                    Text(L("↑↓ to choose")).typo(.caption)
                    Text(hint(rows)).typo(.caption)
                    if rows.indices.contains(state.selected), case .file = rows[state.selected] {
                        Text(L("⌘↩ to show in Finder")).typo(.caption)
                        Text(L("⌘I why")).typo(.caption)
                    }
                    Spacer()
                    Text(L("> commands   ? ask")).typo(.caption)
                }
                .foregroundStyle(.tertiary).padding(.horizontal, Theme.Space.l).frame(height: 28)
            }
            .surface(.panel, radius: Theme.Radius.sheet)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.sheet, style: .continuous))
            .offset(y: state.shown || Theme.Motion.reduced ? 0 : -12)
            .opacity(state.shown ? 1 : 0)
            Spacer(minLength: 0)
        }
        .frame(width: 640, height: 500, alignment: .top)
        .tint(Theme.accent)
        .onAppear { focus = true; pointer = NSEvent.mouseLocation }
        .onChange(of: state.focusToken) { _, _ in focus = true; pointer = NSEvent.mouseLocation }
        .onChange(of: state.selected) { _, _ in pointer = NSEvent.mouseLocation }
        .onChange(of: state.query) { _, _ in state.selected = 0 }
        .task(id: state.query) {
            let q = state.query.trimmingCharacters(in: .whitespaces)
            guard !q.isEmpty, !q.hasPrefix(">"), !q.hasPrefix("?") else { state.hits = []; return }
            try? await Task.sleep(for: .milliseconds(30))
            if Task.isCancelled { return }
            let found = await SearchIndex.shared.search(q)
            if !Task.isCancelled { state.hits = found }
        }
    }

    private func hint(_ rows: [BarRow]) -> String {
        guard rows.indices.contains(state.selected) else { return "" }
        switch rows[state.selected] {
        case .file: return L("↩ to open")
        case .command: return L("↩ to run")
        case .ask: return L("↩ to ask")
        }
    }

    private func key(_ press: KeyPress, _ rows: [BarRow]) -> KeyPress.Result {
        switch press.key {
        case .downArrow: withAnimation(Theme.Motion.snap) { state.move(1) }; return .handled
        case .upArrow: withAnimation(Theme.Motion.snap) { state.move(-1) }; return .handled
        case .return:
            guard rows.indices.contains(state.selected) else { return .handled }
            state.run(rows[state.selected], reveal: press.modifiers.contains(.command))
            return .handled
        default: break
        }
        if press.characters == "i", press.modifiers.contains(.command), rows.indices.contains(state.selected), case .file = rows[state.selected] {
            state.run(rows[state.selected], why: true); return .handled
        }
        return .ignored
    }
}

private struct BarRowView: View {
    let row: BarRow
    let selected: Bool
    let strong: Bool

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            switch row {
            case .file(let f):
                Thumb(url: f.url, kind: f.analysis.kind, width: 28, height: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.url.lastPathComponent).typo(.name).lineLimit(1).truncationMode(.middle)
                    Text(shortLocation(f.url)).typo(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            case .command(let c):
                chip(c.symbol)
                Text(c.title).typo(.body).foregroundStyle(c.blocked == nil ? .primary : .secondary)
                // The menu a command lives in, unless its title already starts with that word ("Sort Desk").
                if !c.title.hasPrefix(c.group) { Text(c.group).typo(.caption).foregroundStyle(.tertiary) }
                Spacer(minLength: 0)
                if let why = c.blocked { Text(why).typo(.caption).foregroundStyle(.secondary) } else if !c.keys.isEmpty { KeyCaps(keys: c.keys) }
            case .ask(let q):
                chip("questionmark.bubble")
                Text(L("Ask “%@”", q)).typo(.body).lineLimit(1).truncationMode(.tail)
                Spacer(minLength: 0)
                Text(L("Answered from your files")).typo(.caption).foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, Theme.Space.m)
        .frame(minHeight: { if case .file = row { return 48 }; return 36 }())
        .background {
            RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                .fill(selected ? AnyShapeStyle(Theme.accentSoft) : AnyShapeStyle(.clear))
        }
        .overlay { if selected && strong { RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).strokeBorder(Theme.accent, lineWidth: 1.5) } }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
    }

    private func chip(_ symbol: String) -> some View {
        Image(systemName: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) == nil ? "command" : symbol)
            .glyph(.small).foregroundStyle(.secondary)
            .frame(width: 22, height: 22)
            .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous))
    }
}
