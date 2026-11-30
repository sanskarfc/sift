import XCTest
@testable import SiftCore

/// The background agent's engine half (W3). launchd itself is never touched: SIFT_LAUNCH_AGENTS_DIR points the
/// plist at a temp folder, which also switches off launchctl.
final class BackgroundAgentTests: XCTestCase {
    var dir: URL!, data: URL!, watched: URL!, agents: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("sift-bg-\(UUID().uuidString)")
        data = dir.appendingPathComponent("data"); watched = dir.appendingPathComponent("Downloads"); agents = dir.appendingPathComponent("LaunchAgents")
        for d in [data!, watched!] { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
        setenv("SIFT_DATA_DIR", data.path, 1)
        setenv("SIFT_LAUNCH_AGENTS_DIR", agents.path, 1)
        var s = Settings(); s.addFinderTags = false; s.autoSort = true
        s.watchedFolders = [watched.path]; s.autoSortFolders = [watched.path: true]
        s.save()
    }
    override func tearDown() async throws {
        unsetenv("SIFT_DATA_DIR"); unsetenv("SIFT_LAUNCH_AGENTS_DIR")
        try? FileManager.default.removeItem(at: dir)
    }

    func testLockIsExclusive() throws {
        let a = try XCTUnwrap(WatcherLock.tryAcquire(in: data, role: "app"))
        XCTAssertNil(WatcherLock.tryAcquire(in: data, role: "agent"), "a second sorter can't take the lock")
        XCTAssertEqual(WatcherLock.holder(in: data)?.role, "app")
        a.release()
        XCTAssertNil(WatcherLock.holder(in: data))
        XCTAssertNotNil(WatcherLock.tryAcquire(in: data, role: "agent"))
    }

    func testPlistInstallAndUninstall() throws {
        let exe = dir.appendingPathComponent("Sift.app/Contents/MacOS/Sift")
        try FileManager.default.createDirectory(at: exe.deletingLastPathComponent(), withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: exe.path, contents: Data(), attributes: [.posixPermissions: 0o755])
        let st = try LaunchAgent.install(app: dir.appendingPathComponent("Sift.app").path)
        XCTAssertTrue(st.installed)
        XCTAssertEqual(st.folders, [watched.path])
        XCTAssertEqual(st.executable, exe.path)
        XCTAssertEqual(st.dataDirectory, data.path)
        let plist = try XCTUnwrap(NSDictionary(contentsOf: LaunchAgent.plistURL))
        XCTAssertEqual(plist["ProgramArguments"] as? [String], [exe.path, "--agent"])
        XCTAssertFalse(LaunchAgent.uninstall().installed)
        XCTAssertFalse(FileManager.default.fileExists(atPath: LaunchAgent.plistURL.path))
    }

    func testNoFoldersRefusesInstall() {
        var s = Settings.load(); s.autoSort = false; s.save()
        XCTAssertThrowsError(try LaunchAgent.install(app: "/bin/ls"))
    }

    func testAgentSortsOnlyNewArrivals() async throws {
        let stage = dir.appendingPathComponent("stage")
        _ = try Samples.make(in: stage)
        // Already there when the app quit: not new.
        try FileManager.default.copyItem(at: stage.appendingPathComponent("document.pdf"), to: watched.appendingPathComponent("document.pdf"))
        AgentSeen.snapshot(folders: [watched], settings: .load(), directory: data)
        try FileManager.default.moveItem(at: stage.appendingPathComponent("invoice.pdf"), to: watched.appendingPathComponent("invoice.pdf"))

        let runner = AgentRunner(directory: data, idle: 0.5)
        runner.settle = 0.2
        let outcome = await runner.run()
        XCTAssertEqual(outcome, .finished)
        XCTAssertFalse(FileManager.default.fileExists(atPath: watched.appendingPathComponent("invoice.pdf").path), "the new file was sorted")
        XCTAssertTrue(FileManager.default.fileExists(atPath: watched.appendingPathComponent("document.pdf").path), "the old file stayed")
        let history = await Library.shared.history()
        XCTAssertEqual(history.count, 1)
        XCTAssertEqual(history.first?.origin, .agent)
    }

    func testAgentExitsWhenAppHoldsLock() async {
        let app = WatcherLock.tryAcquire(in: data, role: "app")
        defer { app?.release() }
        let outcome = await AgentRunner(directory: data, idle: 0.5).run()
        XCTAssertEqual(outcome, .busy)
    }
}
