import Foundation

public enum Scanner {
    static let partialExtensions: Set<String> = ["download", "crdownload", "part", "partial", "tmp", "opdownload", "icloud"]

    /// Loose files in a folder that Sift may sort: the top level, plus subfolders when enabled for that folder.
    /// Folders Sift files into (Finance, Travel…) are never rescanned.
    public static func candidates(in folder: URL, settings: Settings) -> [URL] {
        if isInsideRepository(folder) { return [] }
        let recurse = settings.includeSubfolders[folder.standardizedFileURL.path] ?? false
        return files(in: folder, settings: settings, depth: recurse ? 3 : 0)
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    static func sortedFolderNames(_ settings: Settings) -> Set<String> {
        var names = Set(DocKind.allCases.map(\.defaultCategory).filter { !$0.isEmpty })
        names.formUnion(settings.folderNames.values)
        for r in settings.rules { if let first = r.folder.split(separator: "/").first { names.insert(String(first)) } }
        return Set(names.map { $0.lowercased() })
    }

    static func files(in folder: URL, settings: Settings, depth: Int) -> [URL] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isRegularFileKey, .isDirectoryKey, .isPackageKey, .isHiddenKey, .isAliasFileKey, .isSymbolicLinkKey, .fileSizeKey]
        guard let items = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else { return [] }
        let skipDirs = sortedFolderNames(settings)
        var out: [URL] = []
        for url in items {
            guard let v = try? url.resourceValues(forKeys: Set(keys)) else { continue }
            if v.isHidden == true || v.isAliasFile == true || v.isSymbolicLink == true { continue }
            let ext = url.pathExtension.lowercased()
            if v.isDirectory == true && v.isPackage != true {
                if depth > 0, !skipDirs.contains(url.lastPathComponent.lowercased()),
                   !fm.fileExists(atPath: url.appendingPathComponent(".git").path) {
                    out += files(in: url, settings: settings, depth: depth - 1)
                }
                continue
            }
            if partialExtensions.contains(ext) { continue }
            // Only in iCloud: never read it, so it is never downloaded.
            if CloudFiles.isCloudOnly(url) { continue }
            if v.isPackage == true { if ["key", "numbers", "pages", "rtfd"].contains(ext) { out.append(url) }; continue }
            if v.isRegularFile == true && (v.fileSize ?? 0) > 0 { out.append(url) }
        }
        return out
    }

    /// Sift never sorts inside a git repository or a bundle.
    public static func isInsideRepository(_ folder: URL) -> Bool {
        var dir = folder.standardizedFileURL
        let fm = FileManager.default
        while dir.path != "/" {
            if fm.fileExists(atPath: dir.appendingPathComponent(".git").path) { return true }
            if ["app", "photoslibrary", "xcodeproj", "bundle", "framework"].contains(dir.pathExtension.lowercased()) { return true }
            dir.deleteLastPathComponent()
        }
        return false
    }

    /// Read, understand and name one file.
    public static func propose(_ url: URL, settings: Settings, refiner: NameRefiner? = nil) async -> Proposal {
        guard Perf.enabled, Perf.file == nil else { return await proposeOne(url, settings: settings, refiner: refiner) }
        let times = Perf.FileTimes()
        let p = await Perf.$file.withValue(times) {
            await Perf.measure("total") { await proposeOne(url, settings: settings, refiner: refiner) }
        }
        Perf.onFile?(url, times.snapshot)
        return p
    }

    static func proposeOne(_ url: URL, settings: Settings, refiner: NameRefiner?) async -> Proposal {
        if CloudFiles.isCloudOnly(url) {
            var a = Analysis(category: "")
            a.reasons = ["It's only in iCloud, so Sift left it alone rather than download it."]
            var p = Proposal(source: url, newName: url.lastPathComponent, category: "", analysis: a, included: false)
            p.leftAloneReason = .unreadable
            return p
        }
        let index = SearchIndex.shared
        var (x, key, cached) = await Perf.measure("extract") { await index.extract(url) }
        if settings.transcribeAudio, x.type?.conforms(to: .audio) == true, x.mediaTitle == nil {
            x.transcript = await Transcriber.transcribe(url)
            if x.transcript != nil { cached = false }
        }
        let read = x
        var a = await Perf.measure("analyze") { await Work.run(on: Work.prepare) { Analyzer.analyze(read, settings: settings) } }
        if let refiner, x.hasText || x.transcript != nil, let better = await refiner.refine(a, extraction: x) {
            a = better
        }
        a.sceneLabels = x.imageLabels
        a.latitude = x.location?.lat
        a.longitude = x.location?.lon
        if a.kind == .photo, let loc = x.location, let place = Places.nearest(lat: loc.lat, lon: loc.lon) {
            a.place = place
            a.fieldConfidence["place"] = 0.8
            a.reasons.append("Taken near \(place), from the photo's location.")
        }
        let name = Perf.measure("name") { Namer.name(for: a, original: url, settings: settings) }
        await Perf.measure("index") { await index.observe(x, a, at: url, key: key, cached: cached) }
        var p = Proposal(source: url, newName: name, category: a.category, analysis: a, included: a.band == .sure)
        if !p.renames {
            if a.kind == .code { p.leftAloneReason = .project }
            else if [.installer, .archive, .audio, .video, .ebook].contains(a.kind) && a.band != .leftAlone { p.leftAloneReason = .sortedByTypeOnly }
            else if Namer.looksChosenByPerson(url.deletingPathExtension().lastPathComponent) { p.leftAloneReason = .alreadyNamed }
            else if !x.hasText && x.transcript == nil && x.imageLabels.isEmpty && a.kind != .screenshot { p.leftAloneReason = .unreadable }
            else { p.leftAloneReason = .unsure }
        }
        if !settings.rules.isEmpty { RuleEngine.apply(settings.rules, to: &p, text: x.text, settings: settings) }
        return p
    }

    /// Scan several folders concurrently, reporting each proposal as it is ready.
    public static func scan(_ folders: [URL], settings: Settings, refiner: NameRefiner? = nil,
                            onProposal: @escaping @Sendable (Proposal, Int, Int) async -> Void = { _, _, _ in }) async -> [Proposal] {
        let urls = folders.flatMap { candidates(in: $0, settings: settings) }
        return await scan(files: urls, settings: settings, refiner: refiner, onProposal: onProposal)
    }

    public static func scan(files urls: [URL], settings: Settings, refiner: NameRefiner? = nil,
                            onProposal: @escaping @Sendable (Proposal, Int, Int) async -> Void = { _, _, _ in }) async -> [Proposal] {
        Reading.begin(); defer { Reading.end() }
        let total = urls.count
        var results: [Proposal] = []
        await withTaskGroup(of: Proposal.self) { group in
            var next = 0
            let width = min(ProcessInfo.processInfo.activeProcessorCount, refiner == nil ? 6 : 2)
            for _ in 0..<min(width, total) {
                let u = urls[next]; next += 1
                group.addTask { await propose(u, settings: settings, refiner: refiner) }
            }
            while let p = await group.next() {
                if Task.isCancelled { group.cancelAll(); break }
                results.append(p)
                await onProposal(p, results.count, total)
                if next < total && !Task.isCancelled {
                    let u = urls[next]; next += 1
                    group.addTask { await propose(u, settings: settings, refiner: refiner) }
                }
            }
        }
        let order = Dictionary(urls.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        var sorted = results.sorted { (order[$0.source] ?? 0) < (order[$1.source] ?? 0) }
        Grouping.apply(&sorted, settings: settings)
        return sorted
    }

    /// Where a proposal will land.
    public static func destination(for p: Proposal, settings: Settings) -> URL {
        let folder = p.source.deletingLastPathComponent()
        guard settings.sortEnabled, !p.category.isEmpty, !settings.disabledCategories.contains(p.category) else { return folder }
        return folder.appendingPathComponent(p.category, isDirectory: true)
    }
}
