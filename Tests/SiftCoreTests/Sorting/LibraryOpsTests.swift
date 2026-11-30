import XCTest
@testable import SiftCore

final class LibraryOpsTests: XCTestCase {
    func testMovedFolderUndoRedo() async throws {
        let sb = try Sandbox("lib-folder")
        let repo = try sb.folder("paper-era-web")
        try sb.file(".git/HEAD", "ref: refs/heads/main", in: repo)
        try sb.file("src/index.ts", "export {}", in: repo)
        let before = treeDigest(repo)
        let (batch, failures) = await sb.library.perform([.move(repo, to: sb.root.appendingPathComponent("paper-era/paper-era-web"))], origin: .tidy)
        XCTAssertTrue(failures.isEmpty)
        let b = try XCTUnwrap(batch)
        XCTAssertTrue(sb.exists("paper-era/paper-era-web/src/index.ts"))
        XCTAssertEqual(treeDigest(sb.root.appendingPathComponent("paper-era/paper-era-web")), before)
        let errors = await sb.library.undo(batch: b.id)
        XCTAssertTrue(errors.isEmpty, "\(errors)")
        XCTAssertEqual(sb.names(), ["paper-era-web"], "the group folder Sift made is gone after undo")
        XCTAssertEqual(treeDigest(repo), before)
        let redo = await sb.library.redo(batch: b.id)
        XCTAssertTrue(redo.isEmpty, "\(redo)")
        XCTAssertTrue(sb.exists("paper-era/paper-era-web/.git/HEAD"))
    }

    func testCopiedFileUndoTrashesCopyOnly() async throws {
        let sb = try Sandbox("lib-copy")
        let src = try sb.file("photo.jpg", "pixels")
        let (batch, _) = await sb.library.perform([.copy(src, to: sb.root.appendingPathComponent("Imports/photo.jpg"))], origin: .cardImport)
        let b = try XCTUnwrap(batch)
        XCTAssertEqual(b.moves.first?.kind, .copy)
        XCTAssertTrue(sb.exists("Imports/photo.jpg") && sb.exists("photo.jpg"))
        _ = await sb.library.undo(batch: b.id)
        XCTAssertFalse(sb.exists("Imports/photo.jpg"))
        XCTAssertTrue(sb.exists("photo.jpg"), "the original is never touched")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: sb.trash.path), ["photo.jpg"], "undo trashes, never deletes")
        let restored = await sb.library.restoredPaths()
        XCTAssertFalse(restored.contains(src.standardizedFileURL.path), "undoing a copy doesn't pin the original")
        _ = await sb.library.redo(batch: b.id)
        XCTAssertTrue(sb.exists("Imports/photo.jpg"))
    }

    func testCreatedFileUndoRedo() async throws {
        let sb = try Sandbox("lib-create")
        let (b, url) = try await sb.library.create(named: "Receipts 2026-10.zip", in: sb.root, origin: .bundle) { try Data("zip".utf8).write(to: $0) }
        XCTAssertEqual(url.lastPathComponent, "Receipts 2026-10.zip")
        XCTAssertEqual(b.moves.first?.kind, .create)
        _ = await sb.library.undo(batch: b.id)
        XCTAssertFalse(sb.exists("Receipts 2026-10.zip"))
        let errs = await sb.library.redo(batch: b.id)
        XCTAssertTrue(errs.isEmpty, "\(errs)")
        XCTAssertEqual(try String(contentsOf: sb.root.appendingPathComponent("Receipts 2026-10.zip"), encoding: .utf8), "zip")
        // Old history (no kind, no trashed) still decodes.
        let hist = await sb.library.history()
        let data = try JSONEncoder().encode(hist)
        XCTAssertEqual(try JSONDecoder().decode([Batch].self, from: data).first?.moves.first?.kind, .create)
    }

    func testFolderNeverMovesIntoItself() async throws {
        let sb = try Sandbox("lib-self")
        let f = try sb.folder("a")
        let (batch, failures) = await sb.library.perform([.move(f, to: f.appendingPathComponent("b/a"))], origin: .tidy)
        XCTAssertNil(batch)
        XCTAssertEqual(failures.count, 1)
    }
}
