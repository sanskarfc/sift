import Foundation

/// iCloud Drive awareness: Sift never reads, moves or downloads a file that lives only in iCloud.
public enum CloudFiles {
    /// `SF_DATALESS`: the file's bytes are not on this Mac (iCloud "Optimise Mac Storage", File Provider).
    static let datalessFlag: UInt32 = 0x4000_0000

    /// True when the file's contents are only in the cloud. Checks metadata only; never triggers a download.
    public static func isCloudOnly(_ url: URL) -> Bool {
        if url.pathExtension.lowercased() == "icloud" && url.lastPathComponent.hasPrefix(".") { return true }
        var st = stat()
        let flags: UInt32 = lstat(url.path, &st) == 0 ? st.st_flags : 0
        let v = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey])
        return isCloudOnly(flags: flags, ubiquitous: v?.isUbiquitousItem ?? false, status: v?.ubiquitousItemDownloadingStatus)
    }

    /// The decision, separated from the file system so it can be tested with a dataless fixture's values.
    public static func isCloudOnly(flags: UInt32, ubiquitous: Bool, status: URLUbiquitousItemDownloadingStatus?) -> Bool {
        if flags & datalessFlag != 0 { return true }
        return ubiquitous && status == .notDownloaded
    }

    /// iCloud Drive's root on this Mac, if iCloud Drive is on.
    public static func driveRoot(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
    }
}

/// One-click folders for Settings → Folders and onboarding.
public struct FolderPreset: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var path: String
    /// The folder exists on this Mac (iCloud Drive may be off).
    public var available: Bool
    public var detail: String

    public static func all(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [FolderPreset] {
        let fm = FileManager.default
        func make(_ id: String, _ title: String, _ u: URL, _ detail: String) -> FolderPreset {
            var d: ObjCBool = false
            return FolderPreset(id: id, title: title, path: u.path, available: fm.fileExists(atPath: u.path, isDirectory: &d) && d.boolValue, detail: detail)
        }
        return [
            make("downloads", "Downloads", home.appendingPathComponent("Downloads"), "Where browsers and Mail save files."),
            make("desktop", "Desktop", home.appendingPathComponent("Desktop"), "Screenshots and quick saves."),
            make("documents", "Documents", home.appendingPathComponent("Documents"), "Your documents folder."),
            iCloudDownloads(home: home),
        ]
    }

    /// iCloud Drive's Downloads folder (where Safari on iPhone and iPad saves files).
    public static func iCloudDownloads(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> FolderPreset {
        let u = CloudFiles.driveRoot(home: home).appendingPathComponent("Downloads", isDirectory: true)
        var d: ObjCBool = false
        let ok = FileManager.default.fileExists(atPath: u.path, isDirectory: &d) && d.boolValue
        return FolderPreset(id: "icloud-downloads", title: "iCloud Drive Downloads", path: u.path, available: ok,
                            detail: ok ? "Files saved from iPhone and iPad. Files only in iCloud are left alone and never downloaded."
                                       : "Turn on iCloud Drive to sort files saved from iPhone and iPad.")
    }
}
