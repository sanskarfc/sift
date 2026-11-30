import XCTest
@testable import SiftCore

final class DuplicatesAndCloudTests: XCTestCase {
    func testExtrasGoToDuplicatesFolderAndUndo() async throws {
        let sb = try Sandbox("dupes")
        let a = try sb.file("invoice.pdf", "same bytes here")
        try sb.file("invoice copy.pdf", "same bytes here")
        try sb.file("Sub/invoice (1).pdf", "same bytes here")
        let sets = Duplicates.sets([a, sb.root.appendingPathComponent("invoice copy.pdf"), sb.root.appendingPathComponent("Sub/invoice (1).pdf")])
        XCTAssertEqual(sets.count, 1)
        let keep = sets[0].members[sets[0].keep].url.lastPathComponent
        let (batch, failures) = await Duplicates.collect(sets, library: sb.library)
        XCTAssertTrue(failures.isEmpty)
        let b = try XCTUnwrap(batch)
        XCTAssertEqual(b.origin, .duplicates)
        XCTAssertEqual(b.moves.count, 2)
        let keptFolder = sets[0].members[sets[0].keep].url.deletingLastPathComponent().standardizedFileURL
        XCTAssertTrue(b.moves.allSatisfy { $0.to.deletingLastPathComponent().lastPathComponent == "Duplicates" && $0.to.deletingLastPathComponent().deletingLastPathComponent().standardizedFileURL == keptFolder }, "beside the kept copy")
        XCTAssertTrue(sb.names().contains(keep) || sb.names("Sub").contains(keep))
        XCTAssertTrue(sb.names(".trash").isEmpty, "nothing deleted or trashed")
        _ = await sb.library.undo(batch: b.id)
        XCTAssertEqual(sb.names(), ["invoice.pdf", "invoice copy.pdf", "Sub"])
        XCTAssertEqual(sb.names("Sub"), ["invoice (1).pdf"])
    }

    func testICloudPlaceholdersAreNeverScanned() throws {
        let sb = try Sandbox("cloud")
        try sb.file("here.txt", "local")
        // Legacy iCloud placeholder for a file whose bytes are not on this Mac.
        try sb.file(".Report.pdf.icloud", "bplist")
        XCTAssertTrue(CloudFiles.isCloudOnly(sb.root.appendingPathComponent(".Report.pdf.icloud")))
        XCTAssertFalse(CloudFiles.isCloudOnly(sb.root.appendingPathComponent("here.txt")))
        XCTAssertEqual(Scanner.candidates(in: sb.root, settings: Settings()).map(\.lastPathComponent), ["here.txt"])
        XCTAssertTrue(CloudFiles.isCloudOnly(flags: CloudFiles.datalessFlag, ubiquitous: true, status: .current), "SF_DATALESS wins")
    }

    func testICloudDownloadsPreset() throws {
        let sb = try Sandbox("preset")
        XCTAssertFalse(FolderPreset.iCloudDownloads(home: sb.root).available)
        try sb.folder("Library/Mobile Documents/com~apple~CloudDocs/Downloads")
        let p = FolderPreset.iCloudDownloads(home: sb.root)
        XCTAssertTrue(p.available)
        XCTAssertTrue(p.path.hasSuffix("com~apple~CloudDocs/Downloads"))
        XCTAssertEqual(FolderPreset.all(home: sb.root).map(\.id), ["downloads", "desktop", "documents", "icloud-downloads"])
    }

    func testSortingSettingsDecodeOldAndNew() throws {
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"template":"{who}"}"#.utf8))
        XCTAssertEqual(old.sorting.duplicatesAction, "folder")
        var s = Settings(); s.sorting.unopenedMonths = 9
        let back = try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.sorting.unopenedMonths, 9)
    }
}
