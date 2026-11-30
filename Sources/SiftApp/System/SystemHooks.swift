import AppKit
import Combine
import SiftCore

/// The app's seam to the Mac: background agent, notifications, Focus and sounds (owned by W3, docs/PLAN.md).
/// App code calls `start(model:)` once at launch; everything else goes through here.
@MainActor
enum SystemHooks {
    private static var lock: WatcherLock?
    private static var bag = Set<AnyCancellable>()

    // MARK: App lifecycle

    static func start(model: AppModel) {
        takeWatcherLock()
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                // What's in the folders now is "seen": the agent sorts only what lands after the app closes.
                let s = AppModel.shared.settings
                AgentSeen.snapshot(folders: LaunchAgent.folders(s).map { URL(fileURLWithPath: $0) }, settings: s)
                lock?.release(); lock = nil
            }
        }
        // Keep the LaunchAgent's WatchPaths in step with the folders that have auto-sort on.
        model.$settings
            .map { s in s.system.backgroundSorting ? LaunchAgent.folders(s) : [] }
            .removeDuplicates()
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)
            .sink { folders in reconcileAgent(folders: folders) }
            .store(in: &bag)
        Focus.shared.start()
    }

    /// Hold `watcher.lock` so a LaunchAgent run started while the app is open exits at once (one sorter, one batch).
    /// If an agent is mid-run, ask it to step aside and take the lock when it lets go.
    private static func takeWatcherLock() {
        if let l = WatcherLock.tryAcquire(role: "app") { lock = l; return }
        let yield = WatcherLock.yieldFile()
        FileManager.default.createFile(atPath: yield.path, contents: nil)
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { t in
            MainActor.assumeIsolated {
                guard let l = WatcherLock.tryAcquire(role: "app") else { return }
                lock = l
                try? FileManager.default.removeItem(at: yield)
                t.invalidate()
            }
        }
    }

    private static func reconcileAgent(folders: [String]) {
        let s = AppModel.shared.settings
        guard s.system.backgroundSorting else { return }
        let st = LaunchAgent.status()
        let exe = Bundle.main.executablePath
        guard !folders.isEmpty else { LaunchAgent.uninstall(); return }
        // Rewrite when folders change, the app moved or was updated, or the plist went missing.
        if st.installed, st.loaded, st.folders == folders, st.executable == exe { return }
        _ = try? LaunchAgent.install(settings: s, app: exe)
    }

    // MARK: Background sorting (Settings toggle)

    /// Turns sorting-while-closed on or off. Throws with a sentence for the user when it can't be turned on.
    static func setBackgroundSorting(_ on: Bool) throws {
        let model = AppModel.shared
        if on {
            try LaunchAgent.install(settings: model.settings, app: Bundle.main.executablePath)
        } else {
            LaunchAgent.uninstall()
        }
        model.settings.system.backgroundSorting = on
    }

    static var backgroundSortingStatus: LaunchAgent.Status { LaunchAgent.status() }
}
