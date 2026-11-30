import Foundation

/// A folder Tidy proposes to move into a group, whole.
public struct TidyMember: Codable, Hashable, Sendable {
    public var path: String
    public var name: String
    /// A git repository: it moves as one unit and nothing inside is read or changed.
    public var isRepository: Bool

    enum CodingKeys: String, CodingKey { case path, name, isRepository = "is_repository" }
    public init(path: String, name: String, isRepository: Bool) { self.path = path; self.name = name; self.isRepository = isRepository }
    public var url: URL { URL(fileURLWithPath: path, isDirectory: true) }
}

/// "Group 4 folders into paper-era/".
public struct TidyGroup: Codable, Hashable, Sendable, Identifiable {
    public var id: String { name }
    /// The group folder's name; editable before apply.
    public var name: String
    public var members: [TidyMember]
    /// A folder with this name already sits beside them; members move into it.
    public var existing: Bool
    /// Why Sift grouped them, in one sentence.
    public var reason: String
    /// Suggested by a model rather than a shared prefix: shown as Check, never preselected.
    public var suggested: Bool
    public var include: Bool

    enum CodingKeys: String, CodingKey { case name, members, existing, reason, suggested, include }
    public init(name: String, members: [TidyMember], existing: Bool = false, reason: String, suggested: Bool = false, include: Bool = true) {
        self.name = name; self.members = members; self.existing = existing; self.reason = reason; self.suggested = suggested; self.include = include
    }
    public var sentence: String { "Group \(members.count) folders into \(name)/" }
}

public struct TidyPlan: Codable, Sendable {
    public var folder: String
    public var groups: [TidyGroup]
    /// Sibling folders Tidy leaves where they are.
    public var untouched: [String]

    public init(folder: String, groups: [TidyGroup], untouched: [String]) { self.folder = folder; self.groups = groups; self.untouched = untouched }
}

public struct TidyResult: Codable, Sendable {
    public struct Skipped: Codable, Sendable { public var path: String; public var reason: String }
    public var batch: AgentBatch?
    public var moved: Int
    public var skipped: [Skipped]
}

/// Clusters sibling folders by a shared name prefix (`paper-era-web`, `paper-era-api` → `paper-era/`).
/// Folders move whole: their contents, names and dates are never touched. Review first; one undoable batch.
public enum FolderTidy {
    /// First words too vague to group by.
    static let vague: Set<String> = ["new", "old", "untitled", "copy", "my", "the", "a", "an", "test", "tests", "tmp", "temp", "folder",
                                     "archive", "backup", "backups", "misc", "stuff", "files", "final", "draft", "v", "ver", "version"]
    /// Folders Tidy never moves.
    static let reserved: Set<String> = ["duplicates", "cleanup", "desktop", "documents", "downloads", "applications", "library", "pictures", "movies", "music", "public"]

    /// Words of a folder name with where each ends: split on `-`, `_`, `.`, spaces and camelCase.
    static func words(_ name: String) -> [(word: String, end: String.Index)] {
        var out: [(String, String.Index)] = []
        var current = ""
        var prev: Character?
        var i = name.startIndex
        func flush(_ end: String.Index) { if !current.isEmpty { out.append((current.lowercased(), end)); current = "" } }
        while i < name.endIndex {
            let c = name[i]
            if c == "-" || c == "_" || c == "." || c == " " {
                flush(i)
            } else {
                // camelCase and letter→digit boundaries: "PaperEra" → paper, era; "app2" stays.
                let next = name.index(after: i) < name.endIndex ? name[name.index(after: i)] : nil
                if let p = prev, !current.isEmpty,
                   (p.isLowercase && c.isUppercase) || (p.isUppercase && c.isUppercase && next?.isLowercase == true) {
                    flush(i)
                }
                current.append(c)
            }
            prev = c
            i = name.index(after: i)
        }
        flush(name.endIndex)
        return out
    }

    /// Folder names (lowercased) Tidy never groups: the ones Sift files into, plus Duplicates, Cleanup and the home folders.
    public static func leavesAlone(settings: Settings) -> Set<String> { Scanner.sortedFolderNames(settings).union(reserved) }

    /// Plan groups for the folders directly inside `folder`. Reads names only; changes nothing.
    public static func plan(_ folder: URL, settings: Settings = Settings()) -> TidyPlan {
        let folder = folder.standardizedFileURL
        let fm = FileManager.default
        var subs: [URL] = []
        if !Scanner.isInsideRepository(folder) {
            let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .isHiddenKey, .isSymbolicLinkKey]
            let items = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
            for u in items {
                guard let v = try? u.resourceValues(forKeys: Set(keys)), v.isDirectory == true, v.isPackage != true,
                      v.isHidden != true, v.isSymbolicLink != true else { continue }
                subs.append(u)
            }
        }
        subs.sort { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        let sorted = Scanner.sortedFolderNames(settings)
        let names = Set(subs.map { $0.lastPathComponent.lowercased() })

        var buckets: [String: [URL]] = [:]
        var order: [String] = []
        for u in subs {
            let name = u.lastPathComponent
            let low = name.lowercased()
            if sorted.contains(low) || reserved.contains(low) { continue }
            let w = words(name)
            guard let first = w.first?.word, w.count >= 2 || names.contains(first) else { continue }
            guard first.count >= 3, !vague.contains(first), first.contains(where: \.isLetter) else { continue }
            if buckets[first] == nil { order.append(first) }
            buckets[first, default: []].append(u)
        }

        var groups: [TidyGroup] = []
        var grouped = Set<URL>()
        for key in order {
            guard let all = buckets[key] else { continue }
            // A folder already named like the group is where the others go.
            let common = commonPrefix(all.map(\.lastPathComponent))
            let target = all.first { $0.lastPathComponent.lowercased() == common.lowercased() }
            let movers = all.filter { $0 != target }
            guard movers.count >= 2 else { continue }
            let name = target?.lastPathComponent ?? common
            let members = movers.map { TidyMember(path: $0.path, name: $0.lastPathComponent, isRepository: fm.fileExists(atPath: $0.appendingPathComponent(".git").path)) }
            let repos = members.filter(\.isRepository).count
            var reason = "\(members.count) folders start with \u{201C}\(name)\u{201D}."
            if target != nil { reason += " A \(name) folder is already here." }
            if repos > 0 { reason += " \(repos == members.count ? "They are" : "\(repos) are") code repositories and move whole." }
            groups.append(TidyGroup(name: name, members: members, existing: target != nil, reason: reason))
            grouped.formUnion(movers)
            if let t = target { grouped.insert(t) }
        }
        let untouched = subs.filter { !grouped.contains($0) }.map(\.lastPathComponent)
        return TidyPlan(folder: folder.path, groups: groups, untouched: untouched)
    }

    /// The longest run of whole words every name starts with, spelled as in the first name ("paper-era").
    static func commonPrefix(_ names: [String]) -> String {
        guard let first = names.first else { return "" }
        let fw = words(first)
        var n = fw.count
        for other in names.dropFirst() {
            let ow = words(other).map(\.word)
            var k = 0
            while k < min(n, ow.count), fw[k].word == ow[k] { k += 1 }
            n = k
        }
        // A prefix that is a whole name still counts ("supahealth" + "supahealth-ios").
        guard n > 0 else { return "" }
        return String(first[..<fw[n - 1].end]).trimmingCharacters(in: CharacterSet(charactersIn: "-_. "))
    }

    /// Move each included group's folders into `<folder>/<group name>/` as one undoable batch.
    public static func apply(_ plan: TidyPlan, library: Library = .shared) async -> TidyResult {
        let folder = URL(fileURLWithPath: plan.folder, isDirectory: true).standardizedFileURL
        let fm = FileManager.default
        var ops: [FileOp] = []
        var skipped: [TidyResult.Skipped] = []
        for g in plan.groups where g.include {
            let name = Format.sanitize(g.name)
            guard !name.isEmpty, !name.hasPrefix("."), name == g.name.trimmingCharacters(in: .whitespaces) else {
                skipped += g.members.map { .init(path: $0.path, reason: "Invalid group name") }; continue
            }
            let dest = folder.appendingPathComponent(name, isDirectory: true)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: dest.path, isDirectory: &isDir), !isDir.boolValue {
                skipped += g.members.map { .init(path: $0.path, reason: "A file named \(name) is in the way") }; continue
            }
            for m in g.members {
                let u = m.url.standardizedFileURL
                guard u.deletingLastPathComponent().path == folder.path else { skipped.append(.init(path: m.path, reason: "Not directly inside \(folder.lastPathComponent)")); continue }
                guard fm.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue else { skipped.append(.init(path: m.path, reason: "Folder is gone")); continue }
                guard u.lastPathComponent.lowercased() != name.lowercased() else { continue }
                ops.append(FileOp(kind: .move, from: u, to: dest.appendingPathComponent(u.lastPathComponent, isDirectory: true), category: name))
            }
        }
        let (batch, failures) = await library.perform(ops, origin: .tidy)
        skipped += failures.map { .init(path: $0.0.from.path, reason: $0.1) }
        return TidyResult(batch: batch.map(AgentBatch.init), moved: batch?.moves.count ?? 0, skipped: skipped)
    }
}
