import SwiftUI
import AppKit
import Carbon.HIToolbox
import ServiceManagement
import Combine
import SiftCore

final class ClosureItem: NSMenuItem {
    private var handler: (() -> Void)?
    /// Why the command cannot run right now; the command bar shows it in place of the shortcut.
    var blocked: (() -> String?)?
    convenience init(_ title: String, key: String = "", mods: NSEvent.ModifierFlags = .command, blocked: (() -> String?)? = nil, _ handler: @escaping () -> Void) {
        self.init(title: title, action: #selector(run), keyEquivalent: key)
        keyEquivalentModifierMask = mods
        target = self
        self.handler = handler
        self.blocked = blocked
    }
    @objc private func run() { handler?() }
    func perform() { handler?() }
}

/// A hosting view that fills the whole window, title bar included, and never resizes it.
@MainActor func hosting<V: View>(_ view: V) -> NSView {
    let h = NSHostingView(rootView: view)
    h.safeAreaRegions = []
    h.sizingOptions = []
    return h
}

final class PlainWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static var shared: AppDelegate { NSApp.delegate as! AppDelegate }
    let model = AppModel.shared
    private var mainWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private(set) var statusBar: StatusBar?
    private var serviceArrived = false
    private var bag = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ note: Notification) {
        Debug.launchMark = Perf.msSinceProcessStart()
        NSApp.setActivationPolicy(.accessory)
        NSApp.applicationIconImage = SiftIcon.image(points: 256)
        NSApp.mainMenu = buildMenu()
        NSApp.servicesProvider = self
        NSUpdateDynamicServices()
        let rest = { [self] in
            statusBar = StatusBar()
            HotKey.install { CommandBar.shared.toggle() }
            HotKey.register(code: model.prefs.hotKeyCode, mods: model.prefs.hotKeyMods)
            Debug.start()
            SystemHooks.start(model: model)
            EngineHub.start(model: model)
        }
        if model.prefs.onboarded, ProcessInfo.processInfo.environment["SIFT_BACKGROUND"] == nil, Self.plainLaunch {
            // Opened by the user: draw the window first; the menu bar item, hot key and system hooks
            // (about 25 ms) follow on the next turn of the run loop.
            showMain()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: rest)
            return
        }
        rest()
        if !model.prefs.onboarded {
            showOnboarding()
        } else if ProcessInfo.processInfo.environment["SIFT_BACKGROUND"] == nil {
            // Give a Finder service a moment to arrive first: services launch Sift without a window.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { if !self.serviceArrived { self.showMain() } }
        }
    }

    /// Opened by the user (Dock, Finder, Spotlight, `open`), not to run a service or open files or links:
    /// the main window can show at once instead of waiting 350 ms for a service request that won't come.
    private static var plainLaunch: Bool {
        guard let e = NSAppleEventManager.shared().currentAppleEvent, e.eventClass == kCoreEventClass, e.eventID == kAEOpenApplication else { return false }
        return e.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue != keyAELaunchedAsServiceItem
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool { showMain(); return true }
    func applicationWillTerminate(_ note: Notification) { LocalEngine.shared.stop() }

    func application(_ application: NSApplication, open urls: [URL]) {
        serviceArrived = true
        for link in urls where link.scheme == "sift" { model.handle(link: link) }
        let files = urls.filter(\.isFileURL)
        if !files.isEmpty { model.handleIncoming(files, sort: true) }
    }

    // MARK: Windows

    private func present(_ w: NSWindow) {
        NSApp.setActivationPolicy(.regular)
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func showMain() {
        if model.prefs.onboarded == false, onboardingWindow?.isVisible == true { return }
        if mainWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1120, height: 720),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.title = "Sift"
            w.minSize = Self.minimum(inspector: model.inspectorOpen)
            w.contentMinSize = w.minSize
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.contentView = hosting(MainView().environmentObject(model))
            w.setContentSize(NSSize(width: 1120, height: 720))
            w.center()
            w.setFrameAutosaveName("SiftMain")
            mainWindow = w
            model.$inspectorOpen.removeDuplicates().sink { [weak self] open in self?.applyMinimum(inspector: open) }.store(in: &bag)
        }
        applyMinimum(inspector: model.inspectorOpen)
        present(mainWindow!)
        Debug.firstFrame(mainWindow!)
    }

    func showOnboarding() {
        if onboardingWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 540), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.title = "Welcome to Sift"
            w.isMovableByWindowBackground = true
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.standardWindowButton(.miniaturizeButton)?.isHidden = true
            w.standardWindowButton(.zoomButton)?.isHidden = true
            w.contentView = hosting(OnboardingView().environmentObject(model))
            w.setContentSize(NSSize(width: 720, height: 540))
            w.center()
            onboardingWindow = w
        }
        present(onboardingWindow!)
    }

    func finishOnboarding(openMain: Bool = true) {
        model.prefs.onboarded = true
        onboardingWindow?.close()
        onboardingWindow = nil
        if openMain { showMain() }
    }

    func showSettings(tab: SettingsTab? = nil) {
        if let tab { SettingsState.shared.tab = tab }
        if settingsWindow == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 480), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.title = "Settings"
            w.titleVisibility = .hidden
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.contentView = hosting(SettingsView().environmentObject(model))
            w.setContentSize(NSSize(width: 560, height: 560))
            w.center()
            settingsWindow = w
        }
        present(settingsWindow!)
    }

    var windowNumbers: [String: Int] {
        var out: [String: Int] = [:]
        for (name, w) in [("main", mainWindow), ("onboarding", onboardingWindow), ("settings", settingsWindow)] { if let w, w.isVisible { out[name] = w.windowNumber } }
        return out
    }

    /// Smallest size at which every control still fits. The inspector needs room of its own.
    static func minimum(inspector: Bool) -> NSSize { NSSize(width: inspector ? 1080 : 900, height: 580) }

    private func applyMinimum(inspector: Bool) {
        guard let w = mainWindow else { return }
        let m = Self.minimum(inspector: inspector)
        w.minSize = m; w.contentMinSize = m
        var f = w.frame
        if f.width < m.width || f.height < m.height {
            let grownH = max(f.height, m.height)
            f.origin.y -= grownH - f.height
            f.size = NSSize(width: max(f.width, m.width), height: grownH)
            if let v = w.screen?.visibleFrame {
                f.origin.x = max(v.minX, min(f.origin.x, v.maxX - f.width))
                f.origin.y = max(v.minY, min(f.origin.y, v.maxY - f.height))
            }
            w.setFrame(f, display: true, animate: !Theme.Motion.reduced)
        }
    }

    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        guard sender === mainWindow else { return frameSize }
        let m = Self.minimum(inspector: model.inspectorOpen)
        return NSSize(width: max(frameSize.width, m.width), height: max(frameSize.height, m.height))
    }

    /// Scripts and accessibility tools can set a frame directly, past the minimum. Put it back.
    func windowDidResize(_ note: Notification) {
        guard let w = note.object as? NSWindow, w === mainWindow, !w.inLiveResize else { return }
        let m = Self.minimum(inspector: model.inspectorOpen)
        if w.frame.width < m.width - 0.5 || w.frame.height < m.height - 0.5 { DispatchQueue.main.async { self.applyMinimum(inspector: self.model.inspectorOpen) } }
    }

    func windowWillClose(_ note: Notification) {
        let closing = note.object as? NSWindow
        if closing === onboardingWindow, !model.prefs.onboarded { model.prefs.onboarded = true }
        DispatchQueue.main.async {
            let open = [self.mainWindow, self.onboardingWindow, self.settingsWindow].compactMap { $0 }.filter { $0.isVisible && $0 !== closing }
            if open.isEmpty { NSApp.setActivationPolicy(.accessory) }
        }
    }

    // MARK: Finder services

    private func urls(from pboard: NSPasteboard) -> [URL] {
        (pboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }

    @objc func renameWithSift(_ pboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        serviceArrived = true
        model.handleIncoming(urls(from: pboard), sort: false)
    }

    @objc func sortWithSift(_ pboard: NSPasteboard, userData: String, error: AutoreleasingUnsafeMutablePointer<NSString>) {
        serviceArrived = true
        model.handleIncoming(urls(from: pboard), sort: true)
    }

    // MARK: Menu

    private var currentScan: FolderScan? { if case .folder(let u) = model.pane { return model.scan(for: u) }; return nil }

    private func buildMenu() -> NSMenu {
        let main = NSMenu()
        func menu(_ title: String, _ items: [NSMenuItem]) -> NSMenu {
            let m = NSMenu(title: title)
            items.forEach(m.addItem)
            let host = NSMenuItem(); host.submenu = m; main.addItem(host)
            return m
        }
        let m = model
        let needsFile: () -> String? = { m.selection == nil ? L("No file selected") : nil }
        let needsFolder: () -> String? = { self.currentScan == nil ? L("No folder open") : nil }
        _ = menu("Sift", [
            ClosureItem("About Sift") {
                NSApp.setActivationPolicy(.regular); NSApp.activate(ignoringOtherApps: true)
                NSApp.orderFrontStandardAboutPanel(options: [.applicationIcon: SiftIcon.image(points: 64), .applicationName: "Sift",
                    .credits: NSAttributedString(string: "Every file, named for what it is.\nFree and open source. Your files never leave this Mac.", attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])])
            },
            .separator(),
            ClosureItem("Settings…", key: ",") { self.showSettings() },
            .separator(),
            NSMenuItem(title: "Hide Sift", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"),
            .separator(),
            NSMenuItem(title: "Quit Sift", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"),
        ])
        _ = menu("File", [
            ClosureItem("Add Folder…", key: "n") { self.showMain(); m.chooseFolder() },
            ClosureItem("Open", key: "o", blocked: needsFile) { if let s = m.selection { m.open(s) } },
            ClosureItem("Reveal in Finder", key: "r", mods: [.command, .shift], blocked: needsFile) { if let s = m.selection { m.reveal(s) } },
            .separator(),
            ClosureItem("Read Again", key: "r", blocked: { [.cleanup, .tidy].contains(m.pane) ? nil : needsFolder() }) {
                if m.pane == .cleanup { CleanupState.shared.look() } else if m.pane == .tidy { TidyState.shared.look() } else if let s = self.currentScan { m.read(s) }
            },
            ClosureItem("Stop Reading", key: ".", blocked: { self.currentScan?.phase == .scanning ? nil : L("Nothing is being read") }) { if let s = self.currentScan { m.stop(s) } },
            ClosureItem("Sort Selected Files", key: "\r", blocked: { [.inbox, .cleanup, .tidy].contains(m.pane) ? nil : needsFolder() }) {
                if m.pane == .cleanup { CleanupState.shared.apply() } else if m.pane == .tidy { TidyState.shared.apply() }
                else if let s = self.currentScan, s.phase == .ready || s.phase == .scanning || s.phase == .done { m.sort(s) } else if m.pane == .inbox { m.fileInbox(m.inbox.map(\.source)) }
            },
        ] + (EngineHub.bundles.isAvailable ? [ClosureItem("Bundle Receipts…", blocked: { m.folders.isEmpty ? L("No folders yet") : nil }) { self.showMain(); m.bundling = true }] : []) + [
            .separator(),
            NSMenuItem(title: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"),
        ])
        _ = menu("Edit", [
            // In a text field ⌘Z undoes typing; anywhere else it undoes the last sort.
            ClosureItem("Undo", key: "z", blocked: { m.history.contains { !$0.isUndone } ? nil : L("Nothing to undo") }) {
                if let text = NSApp.keyWindow?.firstResponder as? NSTextView { text.undoManager?.undo() } else { m.undoLast() }
            },
            ClosureItem("Redo", key: "z", mods: [.command, .shift], blocked: { m.history.contains { $0.isUndone } ? nil : L("Nothing to redo") }) {
                if let text = NSApp.keyWindow?.firstResponder as? NSTextView { text.undoManager?.redo() } else { m.redoLast() }
            },
            .separator(),
            NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"),
            NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"),
            NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"),
            NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"),
            .separator(),
            ClosureItem("Find", key: "f") { self.showMain(); m.searchFocus += 1 },
            ClosureItem("Leave Alone", key: "\u{8}", blocked: needsFile) { if let s = m.selection { m.pane == .inbox ? m.dropFromInbox([s]) : m.leaveAlone(s) } },
        ])
        _ = menu("View", [
            ClosureItem("Why This Name", key: "i") { withAnimation(Theme.Motion.glide) { m.inspectorOpen.toggle() } },
            ClosureItem("Quick Look", key: "y", blocked: needsFile) { if let s = m.selection { QuickLook.shared.toggle(s) } },
            .separator(),
            ClosureItem("Zoom In", key: "+") { withAnimation(Theme.Motion.snap) { m.zoomField = nil; m.pageZoom = min(4, m.pageZoom * 1.25) } },
            ClosureItem("Zoom Out", key: "-") { withAnimation(Theme.Motion.snap) { m.zoomField = nil; m.pageZoom = max(1, m.pageZoom / 1.25) } },
            ClosureItem("Actual Size", key: "0", mods: [.command, .shift]) { withAnimation(Theme.Motion.snap) { m.zoomField = nil; m.pageZoom = 1 } },
        ])
        let go: (Pane) -> Void = { p in m.go(p) }
        var extra: [NSMenuItem] = []
        if EngineHub.ask.isAvailable { extra.append(ClosureItem("Ask", key: "7") { go(.ask); AskState.shared.focusToken += 1 }) }
        if EngineHub.cleanup.isAvailable { extra.append(ClosureItem("Cleanup", key: "8") { go(.cleanup) }) }
        if EngineHub.tidy.isAvailable { extra.append(ClosureItem("Tidy", key: "9") { go(.tidy) }) }
        _ = menu("Go", [
            ClosureItem("Inbox", key: "1") { go(.inbox) },
            ClosureItem("First Folder", key: "2", blocked: { m.folders.isEmpty ? L("No folders yet") : nil }) { if let f = m.folders.first { go(.folder(f)) } },
            ClosureItem("All Files", key: "3") { go(.allFiles) },
            ClosureItem("Duplicates", key: "4") { go(.duplicates) },
            ClosureItem("History", key: "5") { go(.history) },
            ClosureItem("Rules", key: "6") { go(.rules) },
        ] + extra + [
            .separator(),
            ClosureItem("Command Bar", key: "k") { CommandBar.shared.toggle() },
        ])
        let window = menu("Window", [
            NSMenuItem(title: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"),
            NSMenuItem(title: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: ""),
            .separator(),
            ClosureItem("Sift", key: "0") { self.showMain() },
        ])
        NSApp.windowsMenu = window
        _ = menu("Help", [
            ClosureItem("Welcome to Sift") { self.model.prefs.onboarded = false; self.showOnboarding() },
            ClosureItem("Try It on Sample Files") { self.showMain(); if self.model.makeSamples() != nil, let s = self.model.scans.last { self.model.read(s) } },
        ])
        return main
    }
}

// MARK: - Global shortcut (⌃⌥S)

enum HotKey {
    nonisolated(unsafe) private static var handler: (() -> Void)?
    nonisolated(unsafe) private static var ref: EventHotKeyRef?
    nonisolated(unsafe) private static var installed = false

    static func install(_ action: @escaping () -> Void) {
        handler = action
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async { HotKey.handler?() }
            return noErr
        }, 1, &spec, nil, nil)
    }

    static func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }

    /// `mods` is a Carbon modifier mask (controlKey, optionKey, shiftKey, cmdKey).
    static func register(code: UInt32, mods: UInt32) {
        unregister()
        let id = EventHotKeyID(signature: OSType(0x53494654), id: 1)
        RegisterEventHotKey(code, mods, id, GetApplicationEventTarget(), 0, &ref)
    }
}

enum LoginItem {
    static func set(_ on: Bool) {
        if on { try? SMAppService.mainApp.register() } else { try? SMAppService.mainApp.unregister() }
    }
}
