import AppIntents

/// Phrases Siri and Spotlight offer without the user building a shortcut.
struct SiftShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenSiftIntent(), phrases: ["Open \(.applicationName)"], shortTitle: "Open Sift", systemImageName: "tray.full")
    }
}
