import XCTest
@testable import SiftCore

final class TidyTests: XCTestCase {
    func testDesktopFixtureMakesTwoGroupsAndUndoIsExact() async throws {
        let sb = try Sandbox("tidy")
        for name in ["paper-era-web", "paper-era-api", "supahealth-ios", "supahealth-web", "notes"] { try sb.folder(name) }
        // paper-era-api is a git repo with content that must survive byte for byte.
        let api = sb.root.appendingPathComponent("paper-era-api")
        try sb.file(".git/HEAD", "ref: refs/heads/main\n", in: api)
        try sb.file(".git/config", "[core]\n\tbare = false\n", in: api)
        try sb.file("src/server.ts", "export const port = 8080\n", in: api)
        try sb.file("README.md", "# api", in: api)
        try sb.file("todo.txt", "buy milk", in: sb.root.appendingPathComponent("notes"))
        try sb.file("loose.pdf", "%PDF")
        let before = treeDigest(sb.root.appendingPathComponent("paper-era-api"))
        let notesBefore = treeDigest(sb.root.appendingPathComponent("notes"))

        let plan = FolderTidy.plan(sb.root)
        XCTAssertEqual(plan.groups.map(\.name), ["paper-era", "supahealth"])
        XCTAssertEqual(plan.groups[0].members.map(\.name).sorted(), ["paper-era-api", "paper-era-web"])
        XCTAssertEqual(plan.groups[0].members.first { $0.name == "paper-era-api" }?.isRepository, true)
        XCTAssertEqual(plan.groups[0].sentence, "Group 2 folders into paper-era/")
        XCTAssertTrue(plan.groups[0].reason.contains("paper-era"))
        XCTAssertEqual(plan.untouched, ["notes"])

        let r = await FolderTidy.apply(plan, library: sb.library)
        XCTAssertEqual(r.moved, 4)
        XCTAssertTrue(r.skipped.isEmpty)
        XCTAssertEqual(sb.names(), ["paper-era", "supahealth", "notes", "loose.pdf"])
        XCTAssertEqual(treeDigest(sb.root.appendingPathComponent("paper-era/paper-era-api")), before, "repo contents byte-identical after apply")
        XCTAssertEqual(treeDigest(sb.root.appendingPathComponent("notes")), notesBefore)

        let errors = await sb.library.undo(batch: UUID(uuidString: try XCTUnwrap(r.batch?.id))!)
        XCTAssertTrue(errors.isEmpty, "\(errors)")
        XCTAssertEqual(sb.names(), ["paper-era-web", "paper-era-api", "supahealth-ios", "supahealth-web", "notes", "loose.pdf"])
        XCTAssertEqual(treeDigest(sb.root.appendingPathComponent("paper-era-api")), before, "repo contents byte-identical after undo")
    }

    func testExistingGroupFolderAndCamelCase() throws {
        let sb = try Sandbox("tidy2")
        for name in ["supahealth", "supahealth-ios", "supahealth-web", "PaperEraWeb", "PaperEraApi", "new-thing", "new-other", "2024-a", "2024-b"] { try sb.folder(name) }
        let plan = FolderTidy.plan(sb.root)
        let byName = Dictionary(uniqueKeysWithValues: plan.groups.map { ($0.name, $0) })
        XCTAssertEqual(byName["supahealth"]?.existing, true)
        XCTAssertEqual(byName["supahealth"]?.members.count, 2)
        XCTAssertEqual(byName["PaperEra"]?.members.count, 2)
        XCTAssertNil(byName["new"], "vague words never group")
        XCTAssertNil(byName["2024"], "numbers never group")
        XCTAssertEqual(FolderTidy.words("paper-era_webApp v2").map(\.word), ["paper", "era", "web", "app", "v2"])
    }

    func testNeverTidiesInsideARepository() throws {
        let sb = try Sandbox("tidy3")
        let repo = try sb.folder("mono")
        try sb.file(".git/HEAD", "x", in: repo)
        for n in ["pkg-a", "pkg-b"] { try sb.folder(n, in: repo) }
        XCTAssertTrue(FolderTidy.plan(repo).groups.isEmpty)
    }

    func testApplyRefusesMembersOutsideTheFolder() async throws {
        let sb = try Sandbox("tidy4")
        let other = try sb.folder("elsewhere/x-one")
        let plan = TidyPlan(folder: sb.root.path, groups: [TidyGroup(name: "x", members: [TidyMember(path: other.path, name: "x-one", isRepository: false)], reason: "")], untouched: [])
        let r = await FolderTidy.apply(plan, library: sb.library)
        XCTAssertEqual(r.moved, 0)
        XCTAssertEqual(r.skipped.count, 1)
    }
}
