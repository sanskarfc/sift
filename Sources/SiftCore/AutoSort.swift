import Foundation

/// Files auto-sort or a Finder service held back because Sift was unsure. Survives relaunch.
public actor Inbox {
    public static let shared = Inbox()
    private var items: [Proposal]
    private let file: URL

    public init(directory: URL = Settings.directory) {
        file = directory.appendingPathComponent("inbox.json")
        items = (try? JSONDecoder().decode([Proposal].self, from: Data(contentsOf: file))) ?? []
    }

    /// Newest first; drops files that no longer exist.
    public func all() -> [Proposal] {
        let before = items.count
        items.removeAll { !FileManager.default.fileExists(atPath: $0.source.path) }
        if items.count != before { save() }
        return items.reversed()
    }

    public func add(_ ps: [Proposal]) {
        let paths = Set(ps.map(\.source.path))
        items.removeAll { paths.contains($0.source.path) }
        items += ps
        save()
    }

    public func remove(_ urls: [URL]) {
        let paths = Set(urls.map(\.path))
        items.removeAll { paths.contains($0.source.path) }
        save()
    }

    public func update(_ p: Proposal) {
        if let i = items.firstIndex(where: { $0.source == p.source }) { items[i] = p; save() }
    }

    private func save() { try? JSONEncoder().encode(items).write(to: file, options: .atomic) }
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
