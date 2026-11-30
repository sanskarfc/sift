import XCTest
@testable import SiftCore

final class AgentTests: XCTestCase {
    var dir: URL!
    var data: URL!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("sift-agent-\(UUID().uuidString)")
        data = dir.appendingPathComponent(".data")
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        _ = try Samples.make(in: dir)
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    func testTwoProcessesShareHistory() async throws {
        // Two Library instances stand in for the app and the CLI.
        let app = Library(directory: data), cli = Library(directory: data)
        var s = Settings(); s.addFinderTags = false
        let ps = await Scanner.scan(files: [dir.appendingPathComponent("invoice.pdf")], settings: s)
        let applied = await cli.apply(ps, settings: s, origin: .cli)
        let b = try XCTUnwrap(applied.batch)
        let seen = await app.history()
        XCTAssertEqual(seen.first?.id, b.id, "the app sees the CLI's batch")
        _ = await app.undo(batch: b.id)
        let after = await cli.history()
        XCTAssertEqual(after.first?.isUndone, true, "the CLI sees the app's undo")
        let ps2 = await Scanner.scan(files: [dir.appendingPathComponent("document.pdf")], settings: s)
        _ = await app.apply(ps2, settings: s, origin: .manual)
        let both = await cli.history()
        XCTAssertEqual(both.count, 2, "neither process drops the other's batches")
    }

    func testPlanSkipsFilesChangedSinceScan() async throws {
        setenv("SIFT_DATA_DIR", data.path, 1); defer { unsetenv("SIFT_DATA_DIR") }
        var s = Settings(); s.addFinderTags = false
        let plan = try await AgentAPI.scan([dir.path], settings: s)
        try "changed".write(to: dir.appendingPathComponent("invoice.pdf"), atomically: true, encoding: .utf8)
        let r = try await AgentAPI.apply(plan, settings: s)
        XCTAssertTrue(r.skipped.contains { $0.path.hasSuffix("invoice.pdf") && $0.reason == "File changed since the scan" })
        XCTAssertTrue(r.moved > 0)
    }

    func testMCPHandshakeScanApplyUndo() async throws {
        setenv("SIFT_DATA_DIR", data.path, 1); defer { unsetenv("SIFT_DATA_DIR") }
        let server = MCPServer(output: { _ in })
        func call(_ id: Int, _ method: String, _ params: [String: Any]) async throws -> [String: Any] {
            let line = String(decoding: try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": id, "method": method, "params": params]), as: UTF8.self)
            let replyLine = await server.handle(line)
            let reply = try XCTUnwrap(replyLine)
            return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: Any])
        }
        func tool(_ id: Int, _ name: String, _ args: [String: Any]) async throws -> [String: Any] {
            let r = try await call(id, "tools/call", ["name": name, "arguments": args])["result"] as! [String: Any]
            XCTAssertEqual(r["isError"] as? Bool, false, "\(r)")
            return r["structuredContent"] as! [String: Any]
        }
        let initR = try await call(1, "initialize", ["protocolVersion": "2025-06-18", "capabilities": [:], "clientInfo": ["name": "t", "version": "1"]])
        XCTAssertNotNil((initR["result"] as? [String: Any])?["instructions"])
        let tools = ((try await call(2, "tools/list", [:])["result"] as! [String: Any])["tools"] as! [[String: Any]]).map { $0["name"] as! String }
        XCTAssertTrue(Set(tools).isSuperset(of: ["sift_scan", "sift_apply", "sift_undo", "sift_why", "sift_search"]))
        let scan = try await tool(3, "sift_scan", ["paths": [dir.path]])
        let planID = scan["plan_id"] as! String
        let applied = try await tool(4, "sift_apply", ["plan_id": planID, "changes": [["path": "invoice.pdf", "new_name": "Nimbus Oct", "category": "Clients/Nimbus"]]])
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("Clients/Nimbus/Nimbus Oct.pdf").path))
        XCTAssertGreaterThan(applied["moved"] as! Int, 3)
        _ = try await tool(5, "sift_undo", [:])
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("invoice.pdf").path))
        let note = await server.handle(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#)
        XCTAssertNil(note)
    }
}

final class AutoSortUndoTests: XCTestCase {
    func testUndoneFilesAreNotAutoSortedAgain() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sift-au-\(UUID().uuidString)")
        let data = dir.appendingPathComponent(".data")
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        setenv("SIFT_DATA_DIR", data.path, 1); defer { unsetenv("SIFT_DATA_DIR") }
        _ = try Samples.make(in: dir)
        var s = Settings(); s.addFinderTags = false
        let invoice = dir.appendingPathComponent("invoice.pdf")
        let first = await AutoSorter.handle([invoice], settings: s)
        let b = try XCTUnwrap(first.batch)
        _ = await Library.shared.undo(batch: b.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: invoice.path))
        let again = await AutoSorter.handle([invoice], settings: s)
        XCTAssertNil(again.batch, "a file the user put back must stay put")
        XCTAssertTrue(FileManager.default.fileExists(atPath: invoice.path))
    }

    func testApplyChangeAcceptsSymlinkedPaths() async throws {
        let dir = URL(fileURLWithPath: "/tmp/sift-sym-\(UUID().uuidString)")
        let data = dir.appendingPathComponent(".data")
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        setenv("SIFT_DATA_DIR", data.path, 1); defer { unsetenv("SIFT_DATA_DIR") }
        _ = try Samples.make(in: dir)
        let plan = try await AgentAPI.scan([dir.path], settings: Settings())
        let edited = try AgentAPI.plan(id: plan.id, changes: [["path": "/private" + dir.appendingPathComponent("invoice.pdf").path, "include": false]])
        XCTAssertEqual(edited.items.first { $0.path.hasSuffix("invoice.pdf") }?.include, false)
    }
}
