import AppIntents
import UniformTypeIdentifiers
import SiftCore

/// Shortcuts actions. They run inside the app (no extension) and call SiftCore directly, recording batches with
/// origin `.shortcut`, so Undo, History and the menu bar see them like any other sort. Only sure files move.
enum IntentWork {
    static func sort(_ folder: URL) async throws -> String {
        let settings = Settings.load()
        var dir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &dir), dir.boolValue else {
            throw AgentError("not_found", "\(folder.lastPathComponent) is not a folder Sift can read.")
        }
        let plan = try await AgentAPI.scan([folder.path], settings: settings, refiner: await Engines.refiner(settings: settings))
        guard plan.items.contains(where: \.include) else { return "Nothing in \(folder.lastPathComponent) that Sift is sure about." }
        let r = try await AgentAPI.apply(plan, settings: settings, origin: .shortcut)
        guard let b = r.batch, !b.items.isEmpty else { return "Nothing was moved." }
        var counts: [String: Int] = [:]
        for m in b.items { counts[m.category, default: 0] += 1 }
        let line = counts.sorted { $0.value > $1.value }.map { "\($0.key) \($0.value)" }.joined(separator: " · ")
        return "Sorted \(b.items.count) \(b.items.count == 1 ? "file" : "files") from \(folder.lastPathComponent): \(line)."
    }

    static func url(_ f: IntentFile) throws -> URL {
        guard let u = f.fileURL else { throw AgentError("not_found", "Pick a folder in Finder, not a copy of one.") }
        return u
    }
}

struct SortFolderIntent: AppIntent {
    static let title: LocalizedStringResource = "Sort Folder"
    static let description = IntentDescription("Names and files the documents Sift is sure about. Unsure files stay put. Undo puts everything back.")

    @Parameter(title: "Folder", supportedTypeIdentifiers: ["public.folder"])
    var folder: IntentFile

    static var parameterSummary: some ParameterSummary { Summary("Sort \(\.$folder)") }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value: try await IntentWork.sort(try IntentWork.url(folder)))
    }
}

struct SortDownloadsIntent: AppIntent {
    static let title: LocalizedStringResource = "Sort Downloads"
    static let description = IntentDescription("Sorts the Downloads folder: only files Sift is sure about move.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        return .result(value: try await IntentWork.sort(downloads))
    }
}

struct UndoLastSortIntent: AppIntent {
    static let title: LocalizedStringResource = "Undo Last Sort"
    static let description = IntentDescription("Puts back the files from Sift's most recent sort.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let (b, problems) = try await AgentAPI.undo(batchID: nil)
        let n = b.items.count - problems.count
        return .result(value: problems.isEmpty ? "Put back \(n) \(n == 1 ? "file" : "files")." : "Put back \(n); \(problems.count) could not be moved.")
    }
}

struct FindFilesIntent: AppIntent {
    static let title: LocalizedStringResource = "Find Files"
    static let description = IntentDescription("Finds files Sift has read by what they are: \"Lumen invoices\", \"flight to Tokyo\".")

    @Parameter(title: "Search for")
    var query: String

    @Parameter(title: "Limit", default: 10, inclusiveRange: (1, 100))
    var limit: Int

    static var parameterSummary: some ParameterSummary { Summary("Find \(\.$query)") { \.$limit } }

    func perform() async throws -> some IntentResult & ReturnsValue<[IntentFile]> {
        let hits = await AgentAPI.search(query, limit: limit)
        let files = hits.map { h in
            let u = URL(fileURLWithPath: h.path)
            return IntentFile(fileURL: u, filename: u.lastPathComponent, type: UTType(filenameExtension: u.pathExtension))
        }
        return .result(value: files)
    }
}

struct AskSiftIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask Sift"
    static let description = IntentDescription("Answers a question from your files, with the files it used.")

    @Parameter(title: "Question")
    var question: String

    static var parameterSummary: some ParameterSummary { Summary("Ask Sift \(\.$question)") }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        // Until the Ask engine (W1, Ask.answer) lands: the closest files, never a guess.
        let hits = await AgentAPI.search(question, limit: 5)
        guard !hits.isEmpty else { return .result(value: "I couldn't find that in your files.") }
        let list = hits.map { "• \($0.name)" }.joined(separator: "\n")
        return .result(value: "These files look closest:\n\(list)")
    }
}

struct CleanUpIntent: AppIntent {
    static let title: LocalizedStringResource = "Clean Up"
    static let description = IntentDescription("Finds identical copies in a folder and returns the extras. Nothing is deleted.")

    @Parameter(title: "Folder", supportedTypeIdentifiers: ["public.folder"])
    var folder: IntentFile

    static var parameterSummary: some ParameterSummary { Summary("Find extra copies in \(\.$folder)") }

    func perform() async throws -> some IntentResult & ReturnsValue<[IntentFile]> {
        // Duplicates only for now; the Cleanup finders (W2) join here when they land.
        let root = try IntentWork.url(folder)
        let files = Scanner.candidates(in: root, settings: Settings.load())
        let extras = Duplicates.groups(files).flatMap { $0.dropFirst() }
        return .result(value: extras.map { IntentFile(fileURL: $0, filename: $0.lastPathComponent, type: UTType(filenameExtension: $0.pathExtension)) })
    }
}
