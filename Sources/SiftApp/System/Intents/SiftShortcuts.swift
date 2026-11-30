import AppIntents

/// Phrases Siri and Spotlight offer without the user building a shortcut.
struct SiftShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SortDownloadsIntent(), phrases: ["Sort Downloads with \(.applicationName)", "\(.applicationName) sort Downloads"],
                    shortTitle: "Sort Downloads", systemImageName: "arrow.down.circle")
        AppShortcut(intent: UndoLastSortIntent(), phrases: ["Undo last \(.applicationName) sort"], shortTitle: "Undo Last Sort", systemImageName: "arrow.uturn.backward")
        AppShortcut(intent: FindFilesIntent(), phrases: ["Find files with \(.applicationName)"], shortTitle: "Find Files", systemImageName: "magnifyingglass")
        AppShortcut(intent: OpenSiftIntent(), phrases: ["Open \(.applicationName)"], shortTitle: "Open Sift", systemImageName: "tray.full")
    }
}
