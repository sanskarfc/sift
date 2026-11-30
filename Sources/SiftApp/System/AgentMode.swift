import AppKit
import SwiftUI
import SiftCore

/// `Sift --agent`: launched by the LaunchAgent when a watched folder changes. No windows, no menu bar item and no
/// AppModel (which would start a second watcher): it sorts, shows the same notch toast, and exits.
extension SystemHooks {
    nonisolated(unsafe) static var agentMode = false

    static func runAgent() -> Never {
        agentMode = true
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Focus.shared.start()
        Task { @MainActor in
            let runner = AgentRunner { result in await MainActor.run { announce(result) } }
            let outcome = await runner.run()
            // Leave a shown toast up long enough to read and to press Undo.
            while AgentToasts.shared.busy { try? await Task.sleep(for: .milliseconds(250)) }
            _ = outcome
            exit(0)
        }
        app.run()
        exit(0)
    }

    private static func announce(_ result: AutoSortResult) {
        if let batch = result.batch, let first = batch.moves.first {
            let id = batch.id, n = batch.moves.count
            let undo: () -> Void = {
                AgentToasts.shared.working += 1
                Task {
                    defer { Task { @MainActor in AgentToasts.shared.working -= 1 } }
                    _ = await Library.shared.undo(batch: id)
                    await MainActor.run {
                        notify(ToastContent(url: first.from, line1: "Put back", line2: n == 1 ? first.from.lastPathComponent : "\(n) files", duration: 2), sound: .undo)
                    }
                }
            }
            if n == 1 {
                notify(ToastContent(url: first.to, line1: (first.to.lastPathComponent as NSString).deletingPathExtension,
                                    line2: "Filed in \(first.category)", button: "Undo", action: undo), sound: .filed)
            } else {
                var counts: [String: Int] = [:]
                for m in batch.moves { counts[m.category, default: 0] += 1 }
                let line = counts.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: " · ")
                notify(ToastContent(url: first.to, line1: "\(n) new files sorted", line2: line, button: "Undo", action: undo), sound: .filed)
            }
        } else if let p = result.held.first {
            notify(ToastContent(url: p.source, line1: p.originalName, line2: "Sift is not sure about this one", button: "Review") {
                if let u = URL(string: "sift://why?path=\(p.source.path.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")") { NSWorkspace.shared.open(u) }
            }, sound: .held)
        }
    }
}

/// The notch toast without AppModel: hosts the app's own ToastView in its own panel.
@MainActor
final class AgentToasts {
    static let shared = AgentToasts()
    private let model = Toasts()
    private var panel: ToastPanel?
    private var hideAt = Date.distantPast

    /// Work started from a toast (Undo) that must finish before the process exits.
    var working = 0
    var busy: Bool { working > 0 || Date() < hideAt || model.hovering }

    func show(_ content: ToastContent) {
        guard Settings.load().showNotchToast, let screen = NSScreen.screens.first,
              !Toasts.fullScreenAppIsFrontmost(on: screen) else { return }
        let top = screen.safeAreaInsets.top
        if top > 0, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            model.notch = CGSize(width: screen.frame.width - l.width - r.width, height: top)
        } else { model.notch = nil }
        let size = CGSize(width: 480, height: (model.notch?.height ?? 0) + 96)
        if panel == nil {
            let p = ToastPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false
            p.level = .statusBar + 1
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            p.hidesOnDeactivate = false
            p.contentView = hosting(ToastView().environmentObject(model))
            panel = p
        }
        let y = model.notch != nil ? screen.frame.maxY - size.height : screen.visibleFrame.maxY - size.height
        panel?.setFrame(NSRect(x: screen.frame.midX - size.width / 2, y: y, width: size.width, height: size.height), display: true)
        panel?.orderFrontRegardless()
        var c = content
        let action = content.action
        // Pressing the button ends the toast too.
        if let action { c.action = { action(); AgentToasts.shared.hide() } }
        withAnimation(Theme.Motion.fade) { model.current = c }
        withAnimation(Theme.Motion.settle) { model.visible = true }
        hideAt = Date().addingTimeInterval(content.duration + 0.6)
        Task {
            try? await Task.sleep(for: .seconds(content.duration))
            while model.hovering { try? await Task.sleep(for: .milliseconds(250)) }
            if Date() >= hideAt.addingTimeInterval(-0.7) { hide() }
        }
    }

    func hide() {
        withAnimation(Theme.Motion.glide) { model.visible = false }
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            if !model.visible { panel?.orderOut(nil); model.current = nil }
            // An Undo toast may follow; give it a beat before the process exits.
            hideAt = max(hideAt, Date().addingTimeInterval(0.3))
        }
    }
}
