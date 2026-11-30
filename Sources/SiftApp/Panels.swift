import SwiftUI
import AppKit
import Combine
import SiftCore

// MARK: - Menu bar item

final class StatusDropView: NSView {
    var onDrop: (([URL]) -> Void)?
    override init(frame: NSRect) { super.init(frame: frame); registerForDraggedTypes([.fileURL]) }
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { .copy }
    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = (sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        onDrop?(urls)
        return !urls.isEmpty
    }
}

@MainActor
final class StatusBar: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let popover = NSPopover()
    private var bag = Set<AnyCancellable>()
    private var timer: Timer?
    private var phase: CGFloat = 0

    override init() {
        super.init()
        let model = AppModel.shared
        item.button?.image = SiftIcon.menuBar()
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.setAccessibilityLabel("Sift")
        if let b = item.button {
            let drop = StatusDropView(frame: b.bounds)
            drop.autoresizingMask = [.width, .height]
            drop.onDrop = { urls in AppModel.shared.handleIncoming(urls, sort: true) }
            b.addSubview(drop)
        }
        popover.behavior = .transient
        popover.animates = true
        let host = NSHostingController(rootView: MenuBarView().environmentObject(model))
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        model.$working.map { $0 != nil }.removeDuplicates().combineLatest(model.$inbox.map { !$0.isEmpty }.removeDuplicates())
            .receive(on: RunLoop.main).sink { [weak self] working, inbox in self?.update(working: working, inbox: inbox) }.store(in: &bag)
    }

    private func update(working: Bool, inbox: Bool) {
        timer?.invalidate(); timer = nil
        if working && !Theme.Motion.reduced {
            timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    guard let self else { return }
                    self.phase = (self.phase + 1 / 24).truncatingRemainder(dividingBy: 1)
                    self.item.button?.image = SiftIcon.menuBar(phase: self.phase, inboxDot: inbox)
                }
            }
        } else {
            item.button?.image = SiftIcon.menuBar(inboxDot: inbox)
        }
    }

    @objc func toggle() {
        guard let b = item.button else { return }
        if popover.isShown { popover.performClose(nil) } else {
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func close() { popover.performClose(nil) }
    /// The menu bar item's frame in screen coordinates (origin bottom-left).
    var buttonFrame: CGRect? { item.button?.window?.frame }
    var popoverWindowNumber: Int? { popover.isShown ? popover.contentViewController?.view.window?.windowNumber : nil }
}

struct MenuBarView: View {
    @EnvironmentObject private var model: AppModel
    @State private var query = ""

    private var recent: [(move: Move, batch: Batch)] {
        var out: [(Move, Batch)] = []
        for b in model.history where !b.isUndone && b.origin != .duplicates {
            for m in b.moves where !m.undone { out.append((m, b)); if out.count == 3 { return out } }
        }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Theme.Space.s) {
                Image(systemName: "bolt.fill").font(.system(size: 13)).foregroundStyle(model.settings.autoSort ? Theme.accent : .secondary).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Auto-sort").typo(.name)
                    Text(model.settings.autoSort ? model.autoSortDetail : "Off. New files stay where they land.").lineLimit(2).typo(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Auto-sort", isOn: $model.settings.autoSort).toggleStyle(.switch).controlSize(.small).labelsHidden()
            }
            .padding(Theme.Space.m)
            if let w = model.working {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: model.workingProgress).tint(Theme.accent)
                    Text(w).typo(.caption).foregroundStyle(.secondary)
                }
                .padding(.horizontal, Theme.Space.m).padding(.bottom, Theme.Space.m)
            }
            line
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.secondary)
                TextField("Search by what it is", text: $query).textFieldStyle(.plain).typo(.body)
                    .onSubmit { model.query = query; close(); AppDelegate.shared.showMain(); model.searchActive = true }
            }
            .padding(.horizontal, Theme.Space.m).frame(height: 36)
            line
            if !model.inbox.isEmpty {
                HStack { Text("Needs a look").labelStyle(); Spacer(); Text("\(model.inbox.count)").typo(.count).foregroundStyle(.secondary) }
                    .padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.m).padding(.bottom, Theme.Space.xs)
                ForEach(model.inbox.prefix(2)) { p in
                    let item = ReviewItem(url: p.source, proposal: p)
                    row(url: p.source, kind: p.analysis.kind, title: (p.newName as NSString).deletingPathExtension, detail: nil, doubt: item.doubt ?? "Not sure", button: "Review") {
                        close(); AppDelegate.shared.showMain(); model.pane = .inbox; model.selection = p.source; model.inspectorOpen = true
                    }
                }
                if model.inbox.count > 2 {
                    Button("\(model.inbox.count - 2) more…") { close(); AppDelegate.shared.showMain(); model.pane = .inbox }
                        .buttonStyle(.plain).typo(.caption).foregroundStyle(Theme.accent).padding(.horizontal, Theme.Space.m).padding(.bottom, Theme.Space.s)
                }
                line
            }
            if recent.isEmpty && model.inbox.isEmpty {
                Text("Nothing yet. New files will show up here.").typo(.body).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding(.vertical, Theme.Space.xl)
            } else if !recent.isEmpty {
                Text("Just now").labelStyle().padding(.horizontal, Theme.Space.m).padding(.top, Theme.Space.m).padding(.bottom, Theme.Space.xs)
                ForEach(recent, id: \.move.id) { r in
                    row(url: r.move.to, kind: r.move.analysis.kind, title: (r.move.to.lastPathComponent as NSString).deletingPathExtension,
                        detail: "\(r.move.category.isEmpty ? "Renamed" : r.move.category) · \(r.batch.date.relative)", doubt: nil, button: "Undo") { model.putBack(r.move) }
                }
                Color.clear.frame(height: Theme.Space.xs)
            }
            line
            VStack(spacing: 0) {
                if let scan = model.scans.first {
                    command("Sort \(scan.name) Now", trailing: scan.fileCount.map { $0 > 0 ? "\($0)" : "" } ?? "") {
                        close(); AppDelegate.shared.showMain(); model.pane = .folder(scan.folder); model.read(scan)
                    }
                }
                command("Open Sift", trailing: "⌘O") { close(); AppDelegate.shared.showMain() }
                command("Settings…", trailing: "⌘,") { close(); AppDelegate.shared.showSettings() }
                command("Quit Sift", trailing: "⌘Q") { NSApp.terminate(nil) }
            }
            .padding(Theme.Space.xs)
        }
        .frame(width: 340)
        .tint(Theme.accent)
        .onAppear { model.scans.first?.refreshCount(settings: model.settings) }
    }

    private var line: some View { Theme.hairline.frame(height: 0.5) }
    private func close() { AppDelegate.shared.statusBar?.close() }

    private func row(url: URL, kind: DocKind, title: String, detail: String?, doubt: String?, button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: Theme.Space.s) {
            Thumb(url: url, kind: kind, width: 26, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).typo(.name).lineLimit(1).truncationMode(.middle)
                if let doubt {
                    HStack(spacing: 5) { Circle().fill(Theme.warn).frame(width: 6, height: 6); Text(doubt).typo(.caption).foregroundStyle(.secondary) }
                } else if let detail {
                    Text(detail).typo(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: Theme.Space.xs)
            Button(button, action: action).buttonStyle(QuietButtonStyle())
        }
        .padding(.horizontal, Theme.Space.m).frame(height: 46)
        .contentShape(Rectangle())
        .onTapGesture { model.reveal(url) }
        .draggable(url)
    }

    private func command(_ title: String, trailing: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).typo(.body)
                Spacer()
                Text(trailing).typo(.caption).foregroundStyle(.tertiary).monospacedDigit()
            }
            .padding(.horizontal, Theme.Space.s).frame(height: 28).contentShape(Rectangle())
        }
        .buttonStyle(HoverRowStyle())
    }
}

// MARK: - Notch toast

struct ToastContent: Identifiable {
    let id = UUID()
    var url: URL?
    var line1: String
    var line2: String
    var button: String?
    var duration: Double = 5
    var action: (() -> Void)?

    init(url: URL? = nil, line1: String, line2: String, button: String? = nil, duration: Double = 5, action: (() -> Void)? = nil) {
        self.url = url; self.line1 = line1; self.line2 = line2; self.button = button; self.duration = duration; self.action = action
    }
}

final class ToastPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override var canBecomeKey: Bool { false }
}

@MainActor
final class Toasts: ObservableObject {
    static let shared = Toasts()
    @Published var current: ToastContent?
    @Published var visible = false
    @Published var hovering = false { didSet { if !hovering { scheduleHide() } } }
    @Published var notch: CGSize?
    private var panel: ToastPanel?
    private var hideTask: Task<Void, Never>?

    func show(_ content: ToastContent) {
        guard AppModel.shared.settings.showNotchToast else { return }
        guard let screen = NSScreen.screens.first else { return }
        // Never draw over a full-screen app. The menu bar dot and the popover still show what happened.
        guard !Self.fullScreenAppIsFrontmost(on: screen) else { return }
        let top = screen.safeAreaInsets.top
        if top > 0, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            notch = CGSize(width: screen.frame.width - l.width - r.width, height: top)
        } else { notch = nil }
        let size = CGSize(width: 480, height: (notch?.height ?? 0) + 96)
        if panel == nil {
            let p = ToastPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
            p.level = .statusBar + 1
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            p.hidesOnDeactivate = false
            p.contentView = hosting(ToastView().environmentObject(self))
            panel = p
        }
        let y = notch != nil ? screen.frame.maxY - size.height : screen.visibleFrame.maxY - size.height
        panel?.setFrame(NSRect(x: screen.frame.midX - size.width / 2, y: y, width: size.width, height: size.height), display: true)
        panel?.orderFrontRegardless()
        withAnimation(Theme.Motion.fade) { current = content }
        withAnimation(Theme.Motion.settle) { visible = true }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: "\(content.line1). \(content.line2)", .priority: NSAccessibilityPriorityLevel.medium.rawValue])
        scheduleHide()
    }

    /// True when the frontmost app has a normal-level window covering the whole screen, menu bar included.
    static func fullScreenAppIsFrontmost(on screen: NSScreen) -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
        for w in list where (w[kCGWindowOwnerPID as String] as? Int32) == front.processIdentifier && (w[kCGWindowLayer as String] as? Int) == 0 {
            guard let b = w[kCGWindowBounds as String] as? [String: CGFloat] else { continue }
            if abs((b["Width"] ?? 0) - screen.frame.width) < 2, abs((b["Height"] ?? 0) - screen.frame.height) < 2 { return true }
        }
        return false
    }

    private func scheduleHide() {
        hideTask?.cancel()
        guard let c = current else { return }
        hideTask = Task {
            try? await Task.sleep(for: .seconds(c.duration))
            guard !Task.isCancelled, !hovering else { return }
            dismiss()
        }
    }

    func dismiss() {
        withAnimation(Theme.Motion.glide) { visible = false }
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            if !visible { panel?.orderOut(nil); current = nil }
        }
    }

    var windowNumber: Int? { panel?.isVisible == true ? panel?.windowNumber : nil }
}

struct NotchShape: Shape {
    var radius: CGFloat = 22
    func path(in r: CGRect) -> Path {
        var p = Path()
        let ear: CGFloat = 8
        p.move(to: CGPoint(x: r.minX - ear, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY + ear), control: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - radius))
        p.addQuadCurve(to: CGPoint(x: r.minX + radius, y: r.maxY), control: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - radius, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY - radius), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + ear))
        p.addQuadCurve(to: CGPoint(x: r.maxX + ear, y: r.minY), control: CGPoint(x: r.maxX, y: r.minY))
        p.closeSubpath()
        return p
    }
}

struct ToastView: View {
    @EnvironmentObject private var toasts: Toasts
    @State private var pressed = false

    var body: some View {
        VStack(spacing: 0) {
            if let notch = toasts.notch {
                content
                    .frame(height: 56)
                    .padding(.top, notch.height)
                    .frame(width: toasts.visible ? 440 : notch.width, height: toasts.visible ? notch.height + 60 : notch.height, alignment: .top)
                    .background(Color.black, in: NotchShape())
                    .clipShape(NotchShape())
            } else {
                content
                    .frame(width: 440, height: 56)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    .shadow(color: .black.opacity(0.3), radius: 18, y: 8)
                    .padding(.top, 8)
                    .offset(y: toasts.visible ? 0 : -24)
                    .opacity(toasts.visible ? 1 : 0)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
    }

    private var content: some View {
        HStack(spacing: Theme.Space.m) {
            if let c = toasts.current {
                if let u = c.url { Thumb(url: u, width: 26, height: 34).scaleEffect(toasts.visible ? 1 : 0.6) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.line1).typo(.name).foregroundStyle(.white).lineLimit(1).truncationMode(.middle)
                    Text(c.line2).typo(.caption).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                }
                .id(c.id).transition(.opacity)
                Spacer(minLength: Theme.Space.s)
                if let b = c.button {
                    Button {
                        withAnimation(Theme.Motion.snap) { pressed = true }
                        c.action?()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { pressed = false; if toasts.current?.id == c.id { toasts.dismiss() } }
                    } label: {
                        Group { if pressed { Image(systemName: "checkmark") } else { Text(b) } }
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 12).frame(minWidth: 52, minHeight: 28)
                            .background(Color.white.opacity(0.16), in: Capsule())
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal, 20)
        .opacity(toasts.visible ? 1 : 0)
        .contentShape(Rectangle())
        .onHover { toasts.hovering = $0 }
        .onTapGesture { if let u = toasts.current?.url { NSWorkspace.shared.activateFileViewerSelecting([u]) } }
    }
}

// MARK: - Compact review panel (Finder services)

@MainActor
final class CompactPanel: NSObject, NSWindowDelegate {
    static let shared = CompactPanel()
    private var panel: NSPanel?
    private var why: NSWindow?

    func show(items: [ReviewItem], sort: Bool) {
        let model = AppModel.shared
        let scan = FolderScan(folder: items.first?.url.deletingLastPathComponent() ?? URL(fileURLWithPath: "/"))
        scan.items = items; scan.phase = .ready
        model.transient = scan
        let p = PlainPanel(contentRect: NSRect(x: 0, y: 0, width: 560, height: 480), styleMask: [.borderless, .nonactivatingPanel, .resizable], backing: .buffered, defer: false)
        p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true
        p.level = .floating
        p.isMovableByWindowBackground = true
        p.delegate = self
        p.contentView = hosting(CompactReview(scan: scan, sort: sort).environmentObject(model))
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        var origin = NSPoint(x: mouse.x - 280, y: mouse.y - 440)
        if let v = screen?.visibleFrame {
            origin.x = max(v.minX + 12, min(origin.x, v.maxX - 572))
            origin.y = max(v.minY + 12, min(origin.y, v.maxY - 492))
        }
        p.setFrameOrigin(origin)
        panel?.close()
        panel = p
        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
    }

    func close() {
        why?.close(); why = nil
        panel?.close(); panel = nil
        AppModel.shared.transient = nil
    }

    func showWhy(_ url: URL) {
        let w = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 760, height: 560), styleMask: [.titled, .closable, .fullSizeContentView, .utilityWindow], backing: .buffered, defer: false)
        w.titlebarAppearsTransparent = true; w.title = "Why this name"
        w.level = .floating
        w.isReleasedWhenClosed = false
        w.contentView = hosting(InspectorView(url: url, wide: true).frame(width: 760, height: 560).background(.thickMaterial).tint(Theme.accent).environmentObject(AppModel.shared))
        w.center()
        why?.close()
        why = w
        w.makeKeyAndOrderFront(nil)
    }

    var windowNumbers: [String: Int] {
        var out: [String: Int] = [:]
        if let p = panel, p.isVisible { out["compact"] = p.windowNumber }
        if let w = why, w.isVisible { out["why"] = w.windowNumber }
        return out
    }
}

final class PlainPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { Task { @MainActor in CompactPanel.shared.close(); SearchPanel.shared.hide() } }
}

struct CompactReview: View {
    @ObservedObject var scan: FolderScan
    let sort: Bool
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let n = scan.checked.count
        let verb = sort ? "Sort" : "Rename"
        VStack(spacing: 0) {
            HStack {
                Text("\(verb) \(countText(scan.actionable.count, "file"))").typo(.heading)
                Spacer()
                if scan.toCheck > 0 { DoubtChip(text: "\(scan.toCheck) to check") }
                IconButton(symbol: "xmark", help: "Cancel (Esc)") { CompactPanel.shared.close() }
            }
            .padding(.leading, Theme.Space.l).padding(.trailing, Theme.Space.s).frame(height: 52)
            Theme.hairline.frame(height: 0.5)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(scan.actionable) { ItemRow(item: $0) }
                    if !scan.leftAlone.isEmpty {
                        Text("\(countText(scan.leftAlone.count, "file")) left alone. They already have clear names.").typo(.caption).foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(Theme.Space.m)
                    }
                }
                .padding(Theme.Space.s)
            }
            Theme.hairline.frame(height: 0.5)
            HStack {
                Text("Nothing has moved yet.").typo(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { CompactPanel.shared.close() }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
                Button("\(verb) \(n)") {
                    let chosen = scan.checked.compactMap(\.proposal).map { p -> Proposal in var p = p; p.included = true; return p }
                    CompactPanel.shared.close()
                    Task { await model.applyIncoming(chosen, sort: sort) }
                }
                .buttonStyle(PrimaryButtonStyle()).keyboardShortcut(.defaultAction).disabled(n == 0)
            }
            .padding(.horizontal, Theme.Space.l).frame(height: 56)
        }
        .frame(minWidth: 560, minHeight: 480)
        .surface(.panel, radius: Theme.Radius.sheet)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.sheet, style: .continuous))
        .tint(Theme.accent)
    }
}

// MARK: - Global search panel

@MainActor
final class SearchPanel: NSObject, NSWindowDelegate {
    static let shared = SearchPanel()
    private var panel: PlainPanel?

    func toggle() { panel?.isVisible == true ? hide() : show() }

    func show() {
        let model = AppModel.shared
        if panel == nil {
            let p = PlainPanel(contentRect: NSRect(x: 0, y: 0, width: 640, height: 500), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = true
            p.level = .modalPanel
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.delegate = self
            p.contentView = hosting(GlobalSearch().environmentObject(model))
            panel = p
        }
        GlobalSearchState.shared.query = ""; GlobalSearchState.shared.selected = 0
        Task { await model.refreshLibrary() }
        if let v = (NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main)?.visibleFrame {
            panel?.setFrameOrigin(NSPoint(x: v.midX - 320, y: v.maxY - v.height * 0.18 - 500))
        }
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
        GlobalSearchState.shared.focusToken += 1
    }

    func hide() { panel?.orderOut(nil) }
    func windowDidResignKey(_ notification: Notification) { if Debug.pinPanels == false { hide() } }
    var windowNumber: Int? { panel?.isVisible == true ? panel?.windowNumber : nil }
}

struct GlobalSearch: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var state = GlobalSearchState.shared
    @FocusState private var focus: Bool

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: Theme.Space.m) {
                    Image(systemName: "magnifyingglass").font(.system(size: 18, weight: .medium)).foregroundStyle(.secondary)
                    TextField("Search by what it is", text: $state.query)
                        .textFieldStyle(.plain).font(.system(size: 20))
                        .focused($focus)
                        .onKeyPress { press in searchKey(press, query: state.query, hits: state.hits, selected: &state.selected, limit: 6) { SearchPanel.shared.hide() } }
                        .onExitCommand { SearchPanel.shared.hide() }
                    Text("esc").typo(.caption).foregroundStyle(.tertiary)
                        .padding(.horizontal, 6).frame(height: 20).background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .padding(.horizontal, Theme.Space.l).frame(height: 60)
                Theme.hairline.frame(height: 0.5)
                SearchResults(query: $state.query, hits: state.hits, selected: $state.selected, compact: true, limit: 6)
                    .frame(maxHeight: 380)
                    .fixedSize(horizontal: false, vertical: true)
                Theme.hairline.frame(height: 0.5)
                HStack(spacing: Theme.Space.m) {
                    Text("↑↓ to choose").typo(.caption)
                    Text("↩ to open").typo(.caption)
                    Text("⌘↩ to show in Finder").typo(.caption)
                    Spacer()
                }
                .foregroundStyle(.tertiary).padding(.horizontal, Theme.Space.l).frame(height: 28)
            }
            .surface(.panel, radius: Theme.Radius.sheet)
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.sheet, style: .continuous))
            Spacer(minLength: 0)
        }
        .frame(width: 640, height: 500, alignment: .top)
        .tint(Theme.accent)
        .onAppear { focus = true }
        .onChange(of: state.focusToken) { _, _ in focus = true }
        .task(id: state.query) {
            let q = state.query
            guard !q.trimmingCharacters(in: .whitespaces).isEmpty else { state.hits = []; return }
            try? await Task.sleep(for: .milliseconds(120))
            if Task.isCancelled { return }
            let found = await SearchIndex.shared.search(q)
            if !Task.isCancelled { state.hits = found }
        }
    }
}

/// The global panel keeps its own query, apart from the main window's search field.
@MainActor final class GlobalSearchState: ObservableObject {
    static let shared = GlobalSearchState()
    @Published var query = ""
    @Published var hits: [SearchHit] = []
    @Published var selected = 0
    @Published var focusToken = 0
}
