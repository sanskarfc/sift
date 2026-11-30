import Foundation

/// Files auto-sort or a Finder service held back because Sift was unsure. Survives relaunch.
public actor Inbox {
    /// One instance per data directory (follows SIFT_DATA_DIR).
    public static var shared: Inbox { PerDirectory.instance(of: Inbox.self) { Inbox(directory: $0) } }
    private let store: SharedFile<[Proposal]>

    public init(directory: URL = Settings.directory) {
        store = SharedFile(directory.appendingPathComponent("inbox.json"), empty: [])
    }

    /// Newest first; drops files that no longer exist.
    public func all() -> [Proposal] {
        store.reloadIfChanged()
        if store.value.contains(where: { !FileManager.default.fileExists(atPath: $0.source.path) }) {
            store.update { $0.removeAll { !FileManager.default.fileExists(atPath: $0.source.path) } }
        }
        return store.value.reversed()
    }

    public func add(_ ps: [Proposal]) {
        let paths = Set(ps.map(\.source.path))
        store.update { items in items.removeAll { paths.contains($0.source.path) }; items += ps }
    }

    public func remove(_ urls: [URL]) {
        let paths = Set(urls.map(\.path))
        store.update { $0.removeAll { paths.contains($0.source.path) } }
    }

    public func update(_ p: Proposal) {
        store.update { items in if let i = items.firstIndex(where: { $0.source == p.source }) { items[i] = p } }
    }
}

/// What happened to a burst of arrivals.
public struct AutoSortResult: Sendable {
    public var batch: Batch?
    public var held: [Proposal]
    public var leftAlone: [Proposal]
}

public enum AutoSorter {
    /// Read new arrivals; file the sure ones, hold the rest in the Inbox. One batch per burst.
    public static func handle(_ urls: [URL], settings: Settings, refiner: NameRefiner? = nil, origin: Batch.Origin = .auto) async -> AutoSortResult {
        // Files the user put back with Undo stay where they put them.
        let restored = await Library.shared.restoredPaths()
        let urls = urls.filter { !restored.contains($0.standardizedFileURL.path) }
        guard !urls.isEmpty else { return AutoSortResult(batch: nil, held: [], leftAlone: []) }
        let proposals = await Scanner.scan(files: urls, settings: settings, refiner: refiner)
        var sure: [Proposal] = [], held: [Proposal] = [], alone: [Proposal] = []
        for var p in proposals {
            switch p.analysis.band {
            case .sure where p.analysis.confidence >= settings.autoSortThreshold:
                p.included = true; sure.append(p)
            case .leftAlone:
                // Type-only kinds (installers, archives, audio, video) still sort by type.
                if [.installer, .archive, .audio, .video, .ebook].contains(p.analysis.kind) { p.included = true; sure.append(p) } else { alone.append(p) }
            default:
                held.append(p)
            }
        }
        let (batch, _) = await Library.shared.apply(sure, settings: settings, origin: origin)
        if let batch {
            for m in batch.moves { await SearchIndex.shared.record(m.analysis, text: m.analysis.excerpt, at: m.to, originalName: m.from.lastPathComponent) }
            await SearchIndex.shared.flush()
        }
        if !held.isEmpty { await Inbox.shared.add(held) }
        return AutoSortResult(batch: batch, held: held, leftAlone: alone)
    }
}
