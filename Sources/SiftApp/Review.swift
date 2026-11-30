import SwiftUI
import AppKit
import SiftCore

/// Publishes a view's frame for the flights when asked, and costs nothing when not.
struct FrameAnchor: ViewModifier {
    let key: String
    let on: Bool
    func body(content: Content) -> some View {
        // Behind the view, so switching it on and off never rebuilds the view itself.
        content.background { if on { Color.clear.anchorPreference(key: FrameKey.self, value: .bounds) { [key: $0] } } }
    }
}

/// A tooltip only where the pointer is: a tooltip on every row is a tracking area on every row.
struct HelpWhen: ViewModifier {
    let text: String
    let on: Bool
    func body(content: Content) -> some View { if on { content.help(text) } else { content } }
}

/// The pending "pointer has rested here" timer of one row.
final class Dwell { var task: Task<Void, Never>? }

/// Names that were read in the same batch arrive one row per frame, top to bottom, instead of all in one long
/// main-thread turn: a screenful of rows building their words at once was the stall at the start of a read.
@MainActor final class Arrivals {
    static let shared = Arrivals()
    private var queue: [() -> Void] = []
    private var running = false
    func add(_ show: @escaping () -> Void) {
        queue.append(show)
        if !running { running = true; step() }
    }
    private func step() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0 / 60) { [self] in
            if !queue.isEmpty { queue.removeFirst()() }
            if queue.isEmpty { running = false } else { step() }
        }
    }
}

/// Whether some scroll view moved in the last tenth of a second.
@MainActor final class ScrollWatch {
    static let shared = ScrollWatch()
    private var last: CFTimeInterval = 0
    var scrolling: Bool { CACurrentMediaTime() - last < 0.1 }
    private init() {
        NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification, object: nil, queue: nil) { [weak self] note in
            guard note.object is NSClipView else { return }
            MainActor.assumeIsolated { self?.last = CACurrentMediaTime() }
        }
    }
}

struct FrameKey: PreferenceKey {
    static var defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) { value.merge(nextValue()) { $1 } }
}

// MARK: - Row

/// One file in review, the Inbox or the compact panel: checkbox, page, linked name, old name, doubt, destination.
struct ItemRow: View {
    enum Mode { case review, inbox }
    let item: ReviewItem
    var mode: Mode = .review
    var hidesThumb = false
    /// Publish the thumbnail's frame for the flights. Only while files are about to fly: an anchor on every row
    /// would be resolved again on every scroll step.
    var tracksFrame = false
    /// Rows in the main lists are one fixed height, so the list never measures them. The Finder panel's rows grow.
    var fixedHeight = true
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var textSize = TextSize.shared
    @ScaledMetric(relativeTo: .body) private var dynamic: CGFloat = 1
    @State private var hover = false
    /// The pointer has rested on the row. The highlight follows the pointer at once; the controls wait for this,
    /// so rows passing under a still pointer (scrolling, a folder being read) never build them.
    @State private var armed = false
    @State private var dwell = Dwell()
    /// The read (`resolvedAt`) whose arrival this row has started showing.
    @State private var arrived: Date?

    /// The row the pointer rests on, and the row under the cursor, get their live controls (token menus, folder menu,
    /// hover buttons, tooltip). Every other row draws the same pixels from plain text and shapes, which is what makes
    /// a long list cheap to scroll.
    private var active: Bool { armed || model.selection == item.url || model.editing == item.url }

    var body: some View {
        let selected = model.selection == item.url
        let active = active
        HStack(spacing: Theme.Space.m) {
            if mode == .review {
                Checkbox(on: item.checked, enabled: item.isActionable) { model.toggleChecked(item.url) }
            }
            Thumb(url: item.url, kind: item.proposal?.analysis.kind ?? .document)
                .opacity(hidesThumb ? 0 : 1)
                .modifier(FrameAnchor(key: item.url.path, on: tracksFrame))
            // In the Finder panel the row is narrow: the doubt goes under the name so the name keeps its width.
            VStack(alignment: .leading, spacing: 4) {
                names
                if model.transient != nil, item.failure == nil, let doubt = item.doubt { DoubtChip(text: doubt) }
            }
            .layoutPriority(1)
            Spacer(minLength: Theme.Space.s)
            if let failure = item.failure {
                Label(failure, systemImage: "exclamationmark.triangle.fill").typo(.caption).foregroundStyle(Theme.warn).fixedSize()
            } else if let doubt = item.doubt, model.transient == nil {
                // With the inspector open the row is narrow; the inspector states the doubt in full.
                if model.inspectorOpen && model.transient == nil {
                    Circle().fill(Theme.warn).frame(width: 7, height: 7).help(doubt).accessibilityLabel("Needs a look: \(doubt)")
                } else {
                    DoubtChip(text: doubt)
                }
            }
            if item.proposal != nil {
                // Their space is always there, so the name does not reflow under the pointer; the buttons exist only on hover.
                ZStack {
                    if armed {
                        HStack(spacing: 0) {
                            IconButton(symbol: "sparkle.magnifyingglass", help: "Why this name") { showWhy() }
                            if mode == .inbox {
                                IconButton(symbol: "checkmark.circle", help: "File It") { model.fileInbox([item.url]) }
                                IconButton(symbol: "minus.circle", help: "Leave Alone") { model.dropFromInbox([item.url]) }
                            } else {
                                IconButton(symbol: "minus.circle", help: "Leave Alone") { model.leaveAlone(item.url) }
                            }
                        }
                        .transition(.opacity)
                    }
                }
                .frame(width: mode == .inbox ? 84 : 56, height: 28)
            }
            if let p = item.proposal { DestinationMenu(url: item.url, proposal: p, compact: model.inspectorOpen && model.transient == nil, interactive: active) }
        }
        .padding(.horizontal, Theme.Space.m)
        .frame(minHeight: 56 * dynamic * textSize.scale, maxHeight: fixedHeight ? 56 * dynamic * textSize.scale : nil)
        .background {
            RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                .fill(selected ? AnyShapeStyle(Theme.accentSoft) : hover ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(.clear))
        }
        .overlay {
            if hover && !selected { RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.5) }
        }
        .contentShape(Rectangle())
        .onChange(of: item.resolvedAt, initial: true) { _, at in
            guard let at, isFresh else { return }
            Arrivals.shared.add { arrived = at }
        }
        .onHover { h in
            dwell.task?.cancel()
            if h {
                // Rows sliding under a still pointer stay as they are; the one it ends up on lights when it has rested.
                if !ScrollWatch.shared.scrolling { withAnimation(Theme.Motion.snap) { hover = true } }
                dwell.task = Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(90))
                    if !Task.isCancelled { withAnimation(Theme.Motion.snap) { hover = true; armed = true } }
                }
            } else if hover || armed { withAnimation(Theme.Motion.snap) { hover = false; armed = false } }
        }
        .onTapGesture(count: 2) { beginEdit() }
        .onTapGesture { model.selection = item.url; if mode == .inbox { withAnimation(Theme.Motion.glide) { model.inspectorOpen = true } } }
        .draggable(item.url)
        .contextMenu { menu }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(a11y)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityAction(named: "Edit Name") { beginEdit() }
        .accessibilityAction(named: "Why This Name") { showWhy() }
        .accessibilityAction(named: item.checked ? "Leave Out of the Sort" : "Include in the Sort") { model.toggleChecked(item.url) }
        .accessibilityAction(named: "Leave Alone") { model.leaveAlone(item.url) }
    }

    @ViewBuilder private var names: some View {
        VStack(alignment: .leading, spacing: 3) {
            if let p = item.proposal {
                if model.editing == item.url {
                    NameEditor(name: p.newName) { model.setName($0, for: item.url); model.editing = nil } cancel: { model.editing = nil }
                } else if p.renames, active || (isFresh && !waiting) {
                    // A name that has just been read arrives word by word; its menus wait for the pointer like any other row's.
                    TokenName(url: item.url, name: p.newName, analysis: p.analysis, fresh: isFresh, interactive: active)
                } else if p.renames {
                    // At rest a name is one piece of text: the same words, the extension in grey, no per-word views.
                    // A just-read name waiting its turn is this text, unseen: its words start out invisible anyway.
                    restName(p).opacity(waiting ? 0 : 1)
                } else {
                    Text(p.originalName).typo(.name).lineLimit(1).truncationMode(.middle)
                }
                Group {
                    if p.renames { Text("was \(p.originalName)") } else { Text(item.leftAloneReason == nil ? "keeps its name" : "") }
                }
                .typo(.was).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                .transition(.asymmetric(insertion: .offset(y: -16).combined(with: .opacity), removal: .opacity))
            } else {
                Text(item.url.lastPathComponent).typo(.name).lineLimit(1).truncationMode(.middle)
                    .foregroundStyle(.secondary).modifier(Shimmer())
                    .transition(.opacity)
                Text("reading").typo(.was).foregroundStyle(.tertiary)
            }
        }
        .modifier(HelpWhen(text: item.proposal?.newName ?? item.url.lastPathComponent, on: armed))
    }

    /// What `TokenName` draws, as one piece of text: the words, separators and extension in the same greys, and
    /// the whole name cut in the middle when it does not fit.
    private func restName(_ p: Proposal) -> some View {
        let ext = (p.newName as NSString).pathExtension
        let sep = model.settings.separator
        var stem = Text((p.newName as NSString).deletingPathExtension)
        if sep != " " {
            // Separators other than a space are grey, so the words have to be told apart.
            stem = Tokenizer.tokens(name: p.newName, source: item.url, analysis: p.analysis, settings: model.settings).tokens
                .reduce(Text("")) { $0 + ($1.id > 0 ? Text(sep).foregroundColor(.secondary) : Text("")) + Text($1.text) }
        }
        return ViewThatFits(in: .horizontal) {
            (stem + Text(ext.isEmpty ? "" : "." + ext).foregroundColor(.secondary)).lineLimit(1).fixedSize()
            Text(p.newName).lineLimit(1).truncationMode(.middle)
        }
        .typo(.name)
    }

    /// Long enough for the last word's underline to fade.
    private var isFresh: Bool { item.resolvedAt.map { Date().timeIntervalSince($0) < 1.6 } ?? false }
    /// Just read, and its turn to build the arriving words has not come (see `Arrivals`).
    private var waiting: Bool { isFresh && arrived != item.resolvedAt }

    private var a11y: String {
        guard let p = item.proposal else { return "\(item.url.lastPathComponent). Reading." }
        var s = p.renames ? "\(p.newName). Was \(p.originalName)." : "\(p.originalName)."
        if !p.folderLabel.isEmpty { s += " Going to \(p.folderLabel)." }
        if let d = item.doubt { s += " Needs a look: \(d)." }
        if mode == .review { s += item.checked ? " Included in the sort." : " Not included in the sort." }
        return s
    }

    private func beginEdit() {
        guard item.proposal != nil else { return }
        model.selection = item.url
        model.editing = item.url
    }

    private func showWhy() {
        model.selection = item.url
        if model.transient?.items.contains(where: { $0.url == item.url }) == true { CompactPanel.shared.showWhy(item.url) }
        else { withAnimation(Theme.Motion.glide) { model.inspectorOpen = true } }
    }

    @ViewBuilder private var menu: some View {
        Button("Edit Name") { beginEdit() }
        Button("Why This Name") { showWhy() }
        Menu("Change Folder") {
            ForEach(model.knownFolders, id: \.self) { f in Button(f) { model.setCategory(f, for: item.url) } }
        }
        Button("Leave Alone") { mode == .inbox ? model.dropFromInbox([item.url]) : model.leaveAlone(item.url) }
        Divider()
        Button("Quick Look") { QuickLook.shared.toggle(item.url) }
        Button("Reveal in Finder") { model.reveal(item.url) }
        Button("Open") { model.open(item.url) }
    }
}

struct Checkbox: View {
    let on: Bool
    var enabled = true
    var mixed = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                    .fill(on || mixed ? Theme.accent : Color.clear)
                RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                    .strokeBorder(on || mixed ? Color.clear : Color.primary.opacity(0.28), lineWidth: 1.2)
                Image(systemName: mixed && !on ? "minus" : "checkmark").glyph(.mark).foregroundStyle(Theme.onAccent)
                    .opacity(on || mixed ? 1 : 0).scaleEffect(on || mixed ? 1 : 0.4)
            }
            .frame(width: 16, height: 16)
            .frame(width: 28, height: 28)
            .contentShape(Rectangle())
            .animation(Theme.Motion.snap, value: on)
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.3)
        .disabled(!enabled)
        .accessibilityLabel(mixed && !on ? "Some included in the sort" : on ? "Included in the sort" : "Not included in the sort")
        .accessibilityAddTraits(.isToggle)
    }
}

/// Inline name editor. Opens holding the proposed name with the stem selected; the extension is shown but not editable.
struct NameEditor: View {
    let ext: String
    let commit: (String) -> Void
    let cancel: () -> Void
    @State private var draft: String
    @FocusState private var focus: Bool

    init(name: String, commit: @escaping (String) -> Void, cancel: @escaping () -> Void) {
        ext = (name as NSString).pathExtension
        _draft = State(initialValue: (name as NSString).deletingPathExtension)
        self.commit = commit; self.cancel = cancel
    }

    var body: some View {
        HStack(spacing: 0) {
            TextField("Name", text: $draft)
                .textFieldStyle(.plain)
                .focused($focus)
                .onSubmit { commit(draft) }
                .onExitCommand { cancel() }
            if !ext.isEmpty { Text("." + ext).foregroundStyle(.secondary).fixedSize() }
        }
        // Clicking elsewhere keeps what was typed, as renaming does in Finder.
        .onChange(of: focus) { was, now in if was && !now { commit(draft) } }
        .typo(.name)
        .padding(.horizontal, 6).frame(height: 24)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous).strokeBorder(Theme.accent, lineWidth: 1.5))
        .onAppear {
            focus = true
            // Select the whole stem once the field editor is in place.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil) }
        }
        .accessibilityLabel("Name")
    }
}

/// The destination chip. A menu of every folder, New Folder, and staying put.
struct DestinationMenu: View {
    let url: URL
    let proposal: Proposal
    /// Glyph only, for rows squeezed by the inspector.
    var compact = false
    /// False draws the chip alone. A row at rest does not need a menu behind it, and a menu is the costliest thing in a row.
    var interactive = true
    @EnvironmentObject private var model: AppModel

    @ViewBuilder private func chip(_ here: String) -> some View {
        HStack(spacing: 6) {
            if proposal.category.isEmpty {
                if compact { GlyphChip(symbol: "folder", color: .secondary, size: 18) } else { Text("Stays in \(here)").typo(.caption).foregroundStyle(.secondary) }
            } else if compact {
                let c = Theme.category(proposal.folderLabel.components(separatedBy: "/").first ?? "")
                GlyphChip(symbol: c.symbol, color: c.color, size: 18)
            } else {
                CategoryChip(name: proposal.folderLabel)
            }
            Image(systemName: "chevron.up.chevron.down").glyph(.chevron).foregroundStyle(.tertiary)
        }
        .frame(height: 28).contentShape(Rectangle())
    }

    var body: some View {
        let here = url.deletingLastPathComponent().lastPathComponent
        if interactive { menu(here) } else {
            chip(here).fixedSize().frame(minWidth: compact ? 0 : 108, alignment: .trailing)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(proposal.category.isEmpty ? "Stays in \(here)" : "Folder: \(proposal.folderLabel)")
        }
    }

    private func menu(_ here: String) -> some View {
        Menu {
            ForEach(model.knownFolders, id: \.self) { f in
                Button { model.setCategory(f, for: url) } label: { Label(f, systemImage: Theme.category(f).symbol) }
            }
            Divider()
            Button("New Folder…") {
                if let name = Prompt.text(title: "New folder", message: "Sift will create it beside the file. Use a slash for a folder inside a folder.", placeholder: "Work/Clients") {
                    model.setCategory(name, for: url)
                }
            }
            Button("Keep in \(here)") { model.setCategory("", for: url) }
        } label: { chip(here) }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .frame(minWidth: compact ? 0 : 108, alignment: .trailing)
        .help(proposal.category.isEmpty ? "Stays in \(here). Click to choose a folder." : "Goes to \(proposal.folderLabel). Click to change.")
        .accessibilityElement(children: .combine)
        .accessibilityLabel(proposal.category.isEmpty ? "Stays in \(here)" : "Folder: \(proposal.folderLabel)")
    }
}

enum Prompt {
    @MainActor static func text(title: String, message: String, placeholder: String, value: String = "") -> String? {
        let a = NSAlert()
        a.messageText = title; a.informativeText = message
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        f.placeholderString = placeholder; f.stringValue = value
        a.accessoryView = f
        a.addButton(withTitle: "OK"); a.addButton(withTitle: "Cancel")
        a.window.initialFirstResponder = f
        guard a.runModal() == .alertFirstButtonReturn else { return nil }
        let v = f.stringValue.trimmingCharacters(in: .whitespaces)
        return v.isEmpty ? nil : v
    }
}

// MARK: - Review screen

struct Flight: Identifiable {
    let id: URL
    let kind: DocKind
    let from: CGPoint
    let to: CGPoint
    let delay: Double
    let angle: Double
    /// Coming back from a folder to its row (undo, or a move that failed).
    var reverse = false
    /// More than zero: one stack of thumbnails standing in for this many files.
    var stack = 0
    /// A folder travelling in Tidy: drawn as its tile, with this name.
    var folder: String?
}

/// Latest on-screen frames of row thumbnails and shelf tiles, in the list's coordinate space.
final class FrameBox {
    var rects: [String: CGRect] = [:]
    var size: CGSize = .zero
}

struct ReviewView: View {
    @ObservedObject var scan: FolderScan
    @EnvironmentObject private var model: AppModel
    @State private var flights: [Flight] = []
    @State private var flown: Set<URL> = []
    @State private var frames = FrameBox()
    /// Rows publish their frames only while a flight is being set up.
    @State private var measuring = false
    @FocusState private var listFocus: Bool

    var body: some View {
        Group {
            if scan.access == .denied {
                EmptyState(symbol: "lock", title: "Sift cannot open \(scan.name).", message: "Allow it in System Settings › Privacy & Security › Files and Folders.") {
                    Button("Open Privacy Settings") { model.openPrivacySettings() }.buttonStyle(PrimaryButtonStyle())
                }
            } else if scan.access == .missing {
                EmptyState(symbol: "questionmark.folder", title: "This folder is gone.", message: "It may have been moved or its drive is disconnected.") {
                    Button("Locate…") { model.removeFolder(scan.folder); model.chooseFolder() }.buttonStyle(QuietButtonStyle())
                    Button("Remove from Sift") { model.removeFolder(scan.folder) }.buttonStyle(QuietButtonStyle())
                }
            } else if scan.phase == .done, let r = scan.result, scan.actionable.isEmpty || !r.failures.isEmpty {
                // The card is for when the folder is finished. While rows remain, the list stays and the bar reports (4.0).
                ResultCard(scan: scan, result: r).transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else if scan.phase == .idle || ((scan.phase == .ready || scan.phase == .done) && scan.items.isEmpty) {
                idle
            } else {
                list
            }
        }
        .onAppear { if scan.fileCount == nil { scan.refreshCount(settings: model.settings) } }
    }

    @ViewBuilder private var idle: some View {
        if (scan.fileCount ?? 0) == 0 {
            EmptyState(symbol: "checkmark.circle", title: "\(scan.name) is in order.", message: "New files will show up here.") {
                if !model.settings.autoSort {
                    Button("Sort New Files Automatically") { withAnimation(Theme.Motion.snap) { model.settings.autoSort = true } }.buttonStyle(QuietButtonStyle())
                }
            }
        } else {
            EmptyState(symbol: "folder", title: "\(scan.name) has \(countText(scan.fileCount ?? 0, "file")).",
                       message: "Sift will read them and suggest names. Nothing moves until you say so.") {
                Button("Read \(scan.name)") { model.read(scan) }.buttonStyle(PrimaryButtonStyle(large: true)).keyboardShortcut(.defaultAction)
            }
        }
    }

    private var visible: [ReviewItem] { scan.items.filter { !flown.contains($0.url) } }

    private enum Entry: Identifiable {
        case header(String, [ReviewItem])
        case row(ReviewItem)
        case leftAlone
        var id: String {
            switch self {
            case .header(let n, _): "header:" + n
            case .row(let i): i.path
            case .leftAlone: "left-alone"
            }
        }
    }

    /// One flat list, so a row keeps its identity as it resolves and moves into its folder's section.
    private func entries(_ items: [ReviewItem], _ shelf: [(name: String, count: Int)]) -> [Entry] {
        var out: [Entry] = []
        for cat in shelf where scan.filter == nil || scan.filter == cat.name {
            let rows = items.filter { $0.isActionable && $0.proposal?.folderLabel == cat.name }
            if !rows.isEmpty { out.append(.header(cat.name, rows)); out += rows.map(Entry.row) }
        }
        if scan.filter == nil {
            let staying = items.filter { $0.isActionable && ($0.proposal?.folderLabel.isEmpty ?? false) }
            if !staying.isEmpty { out.append(.header("Renamed in place", staying)); out += staying.map(Entry.row) }
            let pending = items.filter { $0.proposal == nil }
            if !pending.isEmpty { out.append(.header("Reading", [])); out += pending.map(Entry.row) }
            if !scan.leftAlone.isEmpty { out.append(.leftAlone) }
        }
        return out
    }

    private var list: some View {
        let shelf = scan.shelf
        let all = entries(visible, shelf)
        return VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(all) { entry in
                            switch entry {
                            case .header(let name, let rows): sectionHeader(name, rows)
                            case .row(let item): ItemRow(item: item, hidesThumb: flights.contains { $0.id == item.url }, tracksFrame: measuring)
                            case .leftAlone: leftAlone
                            }
                        }
                    }
                    .padding(.horizontal, Theme.Space.m)
                    .padding(.top, 64).padding(.bottom, 76)
                    .listColumn()
                }
                .onChange(of: model.selection) { _, s in if let s { withAnimation(Theme.Motion.snap) { proxy.scrollTo(s.path, anchor: .center) } } }
            }
            .focusable().focusEffectDisabled().focused($listFocus)
            .onKeyPress { keys($0) }
            .onAppear { listFocus = true }
        }
        .overlay(alignment: .top) { shelfBar(shelf) }
        .overlay(alignment: .bottom) { actionBar }
        .overlayPreferenceValue(FrameKey.self) { anchors in
            GeometryReader { g in
                let _ = remember(anchors, g)
                ZStack(alignment: .topLeading) {
                    Color.clear
                        .onAppear { flights = []; flown = [] }
                        .onChange(of: scan.phase) { _, phase in
                            if phase == .sorting {
                                // Ask the rows where they are, give layout one turn to answer, then send them off.
                                measuring = true
                                DispatchQueue.main.async { DispatchQueue.main.async { launch(); measuring = false } }
                            } else if phase != .done { flights.removeAll { !$0.reverse }; flown = [] }
                        }
                    ForEach(flights) { f in FlightView(flight: f) }
                }
            }
            .allowsHitTesting(false)
        }
        .task(id: scan.returnToken) { comeBack() }
    }

    private func remember(_ anchors: [String: Anchor<CGRect>], _ g: GeometryProxy) {
        frames.rects = anchors.mapValues { g[$0] }
        frames.size = g.size
    }

    // MARK: Shelf

    private func shelfBar(_ shelf: [(name: String, count: Int)]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Theme.Space.s) {
                ForEach(shelf, id: \.name) { cat in
                    ShelfTile(name: cat.name, count: cat.count, active: scan.filter == cat.name, dimmed: scan.filter != nil && scan.filter != cat.name, landed: scan.landed[cat.name] ?? 0) {
                        withAnimation(Theme.Motion.snap) { scan.filter = scan.filter == cat.name ? nil : cat.name }
                    } onDrop: { urls in for u in urls { model.setCategory(cat.name, for: u) } }
                    .anchorPreference(key: FrameKey.self, value: .bounds) { ["tile:" + cat.name: $0] }
                }
                if shelf.isEmpty {
                    Text("Folders will appear here as Sift reads.").typo(.caption).foregroundStyle(.tertiary).frame(height: 44)
                }
            }
            .padding(.horizontal, Theme.Space.xl).padding(.vertical, Theme.Space.s)
        }
        .listColumn()
        .barBackground(edge: .bottom)
    }

    private func sectionHeader(_ name: String, _ rows: [ReviewItem]) -> some View {
        let all = !rows.isEmpty && rows.allSatisfy(\.checked), some = rows.contains(where: \.checked)
        return HStack {
            Text(name).labelStyle()
            Spacer()
            if !rows.isEmpty {
                Text("\(rows.count)").typo(.count).foregroundStyle(.secondary).contentTransition(.numericText())
                Checkbox(on: all, mixed: some) { for r in rows { model.update(r.url) { $0.checked = !all } } }
                    .accessibilityLabel("Include everything in \(name)").accessibilityValue(all ? "All" : some ? "Some" : "None")
            }
        }
        .frame(minHeight: 28)
        .padding(.leading, Theme.Space.m).padding(.trailing, 2)
        .padding(.top, Theme.Space.m)
    }

    private var leftAlone: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(Theme.Motion.glide) { scan.showLeftAlone.toggle() } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right").glyph(.chevron).foregroundStyle(.tertiary).rotationEffect(.degrees(scan.showLeftAlone ? 90 : 0))
                    Text("Left alone").labelStyle()
                    Spacer()
                    Text("\(scan.leftAlone.count)").typo(.count).foregroundStyle(.secondary)
                }
                .padding(.horizontal, Theme.Space.m).frame(height: 36).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.top, Theme.Space.m)
            if scan.showLeftAlone {
                ForEach(scan.leftAlone) { item in LeftAloneRow(item: item) }
            }
        }
    }

    // MARK: Action bar

    private var actionBar: some View {
        let n = scan.checked.count
        return ActionBar {
            if scan.phase == .sorting {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Sorting \(scan.done) of \(scan.total)").typo(.body).monospacedDigit().contentTransition(.numericText())
                    ProgressView(value: Double(scan.done), total: Double(max(scan.total, 1))).tint(Theme.accent).animation(Theme.Motion.glide, value: scan.done)
                }
                .frame(maxWidth: .infinity)
                .transition(.opacity)
            } else if scan.phase == .done, let r = scan.result {
                // Something was sorted and there is still more to look at: say so here and keep the list.
                BarOutcome(text: "\(countText(r.count, "file")) sorted",
                           detail: r.byCategory.map { "\($0) \(r.counts[$0] ?? 0)" }.joined(separator: " · "),
                           undo: r.batchID.map { id in { model.undo(batch: id) } }, reveal: r.revealURL)
            } else {
                BarStatus(title: n == 0 ? "Nothing selected" : "\(n) selected")
            }
        } trailing: {
            if scan.phase != .sorting {
                Button(n == 0 ? "Sort" : scan.phase == .scanning ? "Sort \(countText(n, "File")) So Far" : "Sort \(countText(n, "File"))") { model.sort(scan) }
                    .buttonStyle(PrimaryButtonStyle(large: true))
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(n == 0)
                    .transition(.opacity)
            }
        }
        .animation(Theme.Motion.glide, value: scan.phase)
    }

    // MARK: Keyboard

    private func keys(_ press: KeyPress) -> KeyPress.Result {
        guard model.editing == nil else { return .ignored }
        let order = visible.filter { $0.isActionable }.map(\.url)
        let i = model.selection.flatMap { order.firstIndex(of: $0) }
        switch press.key {
        case .downArrow: if let next = i.map({ min($0 + 1, order.count - 1) }) ?? (order.isEmpty ? nil : 0) { model.selection = order[next] }; return .handled
        case .upArrow: if let i, i > 0 { model.selection = order[i - 1] }; return .handled
        case .space: if let s = model.selection { QuickLook.shared.toggle(s) }; return .handled
        case .return: if let s = model.selection { model.editing = s }; return .handled
        default: break
        }
        if press.characters == "x", let s = model.selection { model.toggleChecked(s); return .handled }
        return .ignored
    }

    // MARK: Flights

    private func launch() {
        let going = scan.checked
        guard !Theme.Motion.reduced else {
            withAnimation(Theme.Motion.fade) { flown = Set(going.map(\.url)) }
            return
        }
        var out: [Flight] = []
        var rest: [String: [ReviewItem]] = [:]
        for item in going {
            guard let p = item.proposal else { continue }
            // Up to 24 rows that are on screen fly on their own; the others go as one stack per folder.
            if out.count < 24, let from = frames.rects[item.url.path], let tile = frames.rects["tile:" + p.folderLabel], from.minY > 40, from.maxY < frames.size.height - 40 {
                let i = out.count
                out.append(Flight(id: item.url, kind: p.analysis.kind, from: CGPoint(x: from.midX, y: from.midY), to: CGPoint(x: tile.minX + 23, y: tile.midY),
                                  delay: Double(i) * 0.04, angle: i % 2 == 0 ? 4 : -4))
            } else {
                rest[p.folderLabel, default: []].append(item)
            }
        }
        let base = Double(out.count) * 0.04
        for (n, (folder, items)) in rest.sorted(by: { $0.key < $1.key }).enumerated() {
            guard let tile = frames.rects["tile:" + folder], let first = items.first, let p = first.proposal else { continue }
            out.append(Flight(id: first.url, kind: p.analysis.kind, from: CGPoint(x: frames.size.width / 2, y: frames.size.height - 110), to: CGPoint(x: tile.minX + 23, y: tile.midY),
                              delay: base + Double(n) * 0.08, angle: 0, stack: items.count))
        }
        flights = out
        let single = Set(out.filter { $0.stack == 0 }.map(\.id))
        withAnimation(Theme.Motion.glide.delay(0.1)) { flown.formUnion(going.map(\.url).filter { !single.contains($0) }) }
        for f in out {
            guard let folder = scan.items.first(where: { $0.url == f.id })?.proposal?.folderLabel else { continue }
            if f.stack == 0 { DispatchQueue.main.asyncAfter(deadline: .now() + f.delay + 0.18) { withAnimation(Theme.Motion.glide) { _ = flown.insert(f.id) } } }
            DispatchQueue.main.asyncAfter(deadline: .now() + f.delay + 0.42) { scan.landed[folder, default: 0] += max(1, f.stack) }
        }
    }

    /// Files returning from their folders: the same flight, tile to row, a little quicker.
    /// Runs outside the view's own task, which SwiftUI cancels when the result card hands over to the list.
    private func comeBack() {
        let urls = scan.returning
        guard !urls.isEmpty else { return }
        withAnimation(Theme.Motion.glide) { flown.subtract(urls) }
        guard !Theme.Motion.reduced else { scan.returning = []; return }
        measuring = true
        Task { @MainActor in
            // Let the rows take their places before measuring them.
            try? await Task.sleep(for: .milliseconds(280))
            defer { measuring = false }
            guard scan.returning == urls else { return }
            scan.returning = []
            var out: [Flight] = []
            for u in urls {
                guard out.count < 24, let item = scan.items.first(where: { $0.url == u }), let p = item.proposal,
                      let row = frames.rects[u.path], let tile = frames.rects["tile:" + p.folderLabel], row.minY > 40, row.maxY < frames.size.height - 40 else { continue }
                let i = out.count
                out.append(Flight(id: u, kind: p.analysis.kind, from: CGPoint(x: tile.minX + 23, y: tile.midY), to: CGPoint(x: row.midX, y: row.midY),
                                  delay: Double(i) * 0.03, angle: i % 2 == 0 ? -4 : 4, reverse: true))
            }
            flights = out
            let ids = Set(out.map(\.id))
            try? await Task.sleep(for: .milliseconds(Int((0.62 + Double(out.count) * 0.03) * 1000)))
            flights.removeAll { ids.contains($0.id) && $0.reverse }
        }
    }
}

private struct LeftAloneRow: View {
    let item: ReviewItem
    @EnvironmentObject private var model: AppModel
    @State private var hover = false
    var body: some View {
        HStack(spacing: Theme.Space.m) {
            Color.clear.frame(width: 28, height: 1)
            Thumb(url: item.url, kind: item.proposal?.analysis.kind ?? .other, width: 26, height: 34)
            Text(item.url.lastPathComponent).typo(.body).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            Spacer()
            if hover, item.proposal?.analysis.kind != .code {
                Button("Rename anyway") { model.renameAnyway(item.url) }.buttonStyle(QuietButtonStyle()).transition(.opacity)
            }
            Text(item.leftAloneReason ?? "").typo(.caption).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, Theme.Space.m).frame(height: 44)
        .background(Color.primary.opacity(hover ? 0.04 : 0), in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
        .onHover { h in withAnimation(Theme.Motion.snap) { hover = h } }
        .onTapGesture { model.selection = item.url }
        .contextMenu {
            Button("Rename Anyway") { model.renameAnyway(item.url) }
            Button("Reveal in Finder") { model.reveal(item.url) }
        }
    }
}

struct ShelfTile: View {
    let name: String
    let count: Int
    let active: Bool
    let dimmed: Bool
    let landed: Int
    let action: () -> Void
    let onDrop: ([URL]) -> Void
    @State private var bump = false
    @State private var flash = false
    @State private var targeted = false
    @State private var hover = false

    var body: some View {
        let c = Theme.category(name)
        Button(action: action) {
            HStack(spacing: Theme.Space.s) {
                GlyphChip(symbol: c.symbol, color: c.color, flash: flash)
                Text(name).typo(.name)
                Text("\(count)").typo(.count).foregroundStyle(.secondary).contentTransition(.numericText(value: Double(count)))
            }
            .padding(.horizontal, Theme.Space.m)
            .frame(height: 44)
            .background {
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous).fill(active ? AnyShapeStyle(Theme.accentSoft) : AnyShapeStyle(.regularMaterial))
            }
            .overlay {
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    .strokeBorder(active || targeted ? Theme.accent : Theme.hairline, lineWidth: active || targeted ? 1.5 : 0.5)
            }
            .cardShadow()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .scaleEffect(bump ? 1.10 : targeted ? 1.06 : hover ? 1.02 : 1)
        .opacity(dimmed ? 0.55 : 1)
        .animation(Theme.Motion.snap, value: targeted)
        .animation(Theme.Motion.snap, value: hover)
        .animation(Theme.Motion.snap, value: count)
        .onHover { hover = $0 }
        .dropDestination(for: URL.self) { urls, _ in onDrop(urls); return true } isTargeted: { targeted = $0 }
        .onChange(of: landed) { _, _ in
            bump = true; flash = true
            withAnimation(Theme.Motion.settle) { bump = false }
            withAnimation(.easeOut(duration: 0.2).delay(0.2)) { flash = false }
        }
        .help(active ? "Show every folder" : "Show only \(name)")
        .accessibilityLabel("\(name), \(count) files")
    }
}

/// A thumbnail travelling along a curved path between its row and its shelf tile.
struct FlightView: View {
    let flight: Flight
    @State private var t: CGFloat = 0
    var body: some View {
        Group {
            if flight.stack > 0 {
                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        RoundedRectangle(cornerRadius: Theme.Radius.thumb, style: .continuous).fill(Theme.paper)
                            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.thumb, style: .continuous).strokeBorder(Color.black.opacity(0.14), lineWidth: 0.5))
                            .frame(width: 34, height: 44).offset(x: CGFloat(i - 1) * 5, y: CGFloat(1 - i) * 4).rotationEffect(.degrees(Double(i - 1) * 5))
                    }
                    Thumb(url: flight.id, kind: flight.kind).offset(x: 5, y: -4).rotationEffect(.degrees(5))
                    Text("+\(flight.stack)").typo(.badge).monospacedDigit().foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 6).frame(height: 18).background(Theme.accent, in: Capsule()).offset(x: 22, y: -24)
                }
            } else if let name = flight.folder {
                HStack(spacing: 6) {
                    Image(systemName: "folder.fill").glyph(.small).foregroundStyle(Theme.accent)
                    Text(name).typo(.name).lineLimit(1)
                }
                .padding(.horizontal, Theme.Space.m).frame(height: 36)
                .surface(.card, radius: Theme.Radius.control)
            } else {
                Thumb(url: flight.id, kind: flight.kind)
            }
        }
        .liftedShadow()
        .modifier(ArcEffect(t: t, from: flight.from, to: flight.to, angle: flight.angle, reverse: flight.reverse))
        .onAppear { withAnimation(Theme.Motion.fly.speed(flight.reverse ? 1.25 : 1).delay(flight.delay)) { t = 1 } }
    }
}

struct ArcEffect: ViewModifier, Animatable {
    var t: CGFloat
    let from: CGPoint
    let to: CGPoint
    let angle: Double
    let reverse: Bool
    var animatableData: CGFloat { get { t } set { t = newValue } }

    func body(content: Content) -> some View {
        let u = max(0, min(1, t))
        let control = CGPoint(x: (from.x + to.x) / 2, y: min(from.y, to.y) - 80)
        let x = (1 - u) * (1 - u) * from.x + 2 * (1 - u) * u * control.x + u * u * to.x
        let y = (1 - u) * (1 - u) * from.y + 2 * (1 - u) * u * control.y + u * u * to.y
        // Leaving: lift, then shrink into the tile. Returning: grow out of the tile and settle on the row.
        let away = reverse ? 1 - u : u
        let scale = away < 0.1 ? 1 + 0.8 * away : 1.08 - (away - 0.1) / 0.9 * 0.78
        return content
            .scaleEffect(scale)
            .rotationEffect(.degrees(angle * Double(away)))
            .opacity(away < 0.85 ? 1 : Double((1 - away) / 0.15))
            .position(x: x, y: y)
    }
}

// MARK: - Result card

struct ResultCard: View {
    @ObservedObject var scan: FolderScan
    let result: SortResult
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let extra = [result.waiting > 0 ? "\(result.waiting) still to check" : nil, result.leftAlone > 0 ? "\(result.leftAlone) left alone" : nil, result.inbox > 0 ? "\(result.inbox) waiting in Inbox" : nil].compactMap { $0 }
        OutcomeCard(count: result.count,
                    headline: result.count == 0 ? "Nothing was moved" : "\("file".plural(result.count)) named and sorted",
                    detail: result.byCategory.map { "\($0) \(result.counts[$0] ?? 0)" }.joined(separator: " · "),
                    note: extra.joined(separator: " · "),
                    failures: result.failures,
                    retry: result.failures.isEmpty ? nil : { model.dismissResult(scan) },
                    undo: result.batchID.map { id in { model.undo(batch: id) } },
                    reveal: result.revealURL,
                    done: { model.dismissResult(scan) })
    }
}
