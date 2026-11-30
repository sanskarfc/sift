import AppKit
import Intents
import UserNotifications
import SiftCore

/// The sound that goes with an event. Synthesised in code, off unless Settings → system → sounds is on.
enum DropSound { case filed, held, undo }

extension SystemHooks {
    /// The one way app code tells the user something happened (PLAN §3: W3 owns notifications and sounds).
    /// Focus on (and "quiet under Focus" on): no toast, no sound, one passive notification that macOS files
    /// under the Focus rules. Otherwise the toast, and the sound when sounds are on (see `play`).
    static func notify(_ toast: ToastContent, sound: DropSound? = nil) {
        let s = settings
        if Focus.shared.state == .on, s.system.quietUnderFocus {
            Notifier.post(title: toast.line1, body: toast.line2)
            return
        }
        present(toast)
        if let sound { play(sound) }
    }

    /// A sound on its own (a sort finished in the window, a Listen button). Off unless sounds are on; never during
    /// a Focus when "quiet under Focus" is on, nor when Focus can't be read and quiet mode wants to know.
    static func play(_ sound: DropSound) {
        let s = settings
        guard s.system.sounds else { return }
        if s.system.quietUnderFocus, Focus.shared.state != .off { return }
        Sounds.shared.play(sound, volume: s.system.soundVolume)
    }

    /// Settings as the current process sees them: the app's live copy, or the file for the agent.
    static var settings: Settings { agentMode ? Settings.load() : AppModel.shared.settings }

    /// For the Settings "Quiet under Focus" row: asks for Focus status access (one system prompt, ever).
    static func requestFocusAccess(_ done: @escaping @MainActor (Bool) -> Void = { _ in }) { Focus.shared.request(done) }
    static var focusAccess: Bool { Focus.shared.authorized }

    static func present(_ toast: ToastContent) {
        if agentMode { AgentToasts.shared.show(toast) } else { Toasts.shared.show(toast) }
    }
}

// MARK: - Focus

/// Whether a Focus is on. Needs the user's permission (NSFocusStatusUsageDescription); without it we can't tell.
@MainActor
final class Focus {
    static let shared = Focus()
    enum State { case on, off, unknown }
    private(set) var authorized = false

    /// Reads the permission without asking. Asking happens only from `request()` (Settings or onboarding), never at launch.
    func start() {
        authorized = INFocusStatusCenter.default.authorizationStatus == .authorized
    }

    /// Shows the system prompt once; later calls return the stored answer.
    func request(_ done: @escaping @MainActor (Bool) -> Void = { _ in }) {
        INFocusStatusCenter.default.requestAuthorization { status in
            Task { @MainActor in Focus.shared.authorized = status == .authorized; done(status == .authorized) }
        }
    }

    var state: State {
        guard authorized, let on = INFocusStatusCenter.default.focusStatus.isFocused else { return .unknown }
        return on ? .on : .off
    }
}

// MARK: - System notifications

enum Notifier {
    /// A passive notification: no sound, no banner breakthrough; macOS applies Focus rules to it.
    static func post(title: String, body: String) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert]) { granted, _ in
            guard granted else { return }
            let c = UNMutableNotificationContent()
            c.title = title
            c.body = body
            c.interruptionLevel = .passive
            c.threadIdentifier = "dev.sift.sorted"
            center.add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
        }
    }
}
