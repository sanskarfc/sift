import AppIntents

/// Brings Sift's window forward.
struct OpenSiftIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Sift"
    static let description = IntentDescription("Opens Sift's main window.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppDelegate.shared.showMain()
        return .result()
    }
}
