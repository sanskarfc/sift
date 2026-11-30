import Cocoa
import FinderSync
import os

/// Finder Sync extension. Sandboxed: it reads only `~/Library/Application Support/Sift/shared/badges.json`
/// (written by the app) and never touches the index or the files themselves. Menu actions open `sift://` links.
final class FinderSync: FIFinderSync {
    private let log = Logger(subsystem: "dev.sift.Sift.FinderSync", category: "finder")
    private var badges: [String: String] = [:]

    override init() {
        super.init()
        let c = FIFinderSyncController.default()
        c.setBadgeImage(NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: "Sorted by Sift") ?? NSImage(),
                        label: "Sorted by Sift", forBadgeIdentifier: "sorted")
        c.setBadgeImage(NSImage(systemSymbolName: "tray.fill", accessibilityDescription: "Waiting in Sift's Inbox") ?? NSImage(),
                        label: "Waiting in Sift's Inbox", forBadgeIdentifier: "waiting")
        reload()
        status()
        log.notice("SiftFinder loaded; watching \(c.directoryURLs.count, privacy: .public) folders")
    }

    /// The snapshot lives in the real home folder, not the sandbox container.
    static var snapshot: URL {
        let home = getpwuid(getuid()).flatMap { String(validatingUTF8: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/Sift/shared/badges.json")
    }

    private func reload() {
        struct Snapshot: Decodable { var folders: [String]; var badges: [String: String] }
        guard let data = try? Data(contentsOf: Self.snapshot), let s = try? JSONDecoder().decode(Snapshot.self, from: data) else {
            log.notice("SiftFinder: no badges.json yet")
            return
        }
        // Finder hands over /private/tmp as /tmp and vice versa: compare resolved paths.
        badges = Dictionary(s.badges.map { (Self.key($0.key), $0.value) }, uniquingKeysWith: { a, _ in a })
        FIFinderSyncController.default().directoryURLs = Set(s.folders.map { URL(fileURLWithPath: $0) })
    }

    override func requestBadgeIdentifier(for url: URL) {
        let b = badges[Self.key(url.path)]
        if let b { FIFinderSyncController.default().setBadgeIdentifier(b, for: url) }
        status(["lastRequest": url.path, "lastBadge": b ?? ""])
    }

    /// Diagnostics in the extension's own container (the only place it may write): proves it loaded and read the
    /// snapshot. `~/Library/Containers/dev.sift.Sift.FinderSync/Data/status.json`.
    private func status(_ extra: [String: String] = [:]) {
        var s = extra
        s["loaded"] = ISO8601DateFormatter().string(from: Date())
        s["snapshotBadges"] = String(badges.count)
        s["folders"] = FIFinderSyncController.default().directoryURLs.map(\.path).sorted().joined(separator: ":")
        if let d = try? JSONSerialization.data(withJSONObject: s, options: [.sortedKeys]) {
            try? d.write(to: URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("status.json"))
        }
    }

    static func key(_ path: String) -> String { URL(fileURLWithPath: path).resolvingSymlinksInPath().path }

    override var toolbarItemName: String { "Sift" }

    override func menu(for menuKind: FIMenuKind) -> NSMenu {
        let m = NSMenu(title: "Sift")
        guard menuKind == .contextualMenuForItems else { return m }
        m.addItem(withTitle: "Why This Name", action: #selector(why(_:)), keyEquivalent: "")
        return m
    }

    @objc func why(_ sender: AnyObject?) {
        guard let item = FIFinderSyncController.default().selectedItemURLs()?.first,
              var c = URLComponents(string: "sift://why") else { return }
        c.queryItems = [URLQueryItem(name: "path", value: item.path)]
        if let u = c.url { NSWorkspace.shared.open(u) }
    }
}
