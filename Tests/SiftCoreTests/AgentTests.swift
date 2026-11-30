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

final class AgentJSONTests: XCTestCase {
    func testAgentFileCarriesDueAndFinancialYear() throws {
        var a = Analysis(kind: .bill, who: "Airtel", category: "Bills")
        a.due = Parse.dates(in: "2026-12-15").first?.0
        a.financialYear = "FY 2026-27"
        let p = Proposal(source: URL(fileURLWithPath: "/tmp/sift-none/bill.pdf"), newName: "Airtel Bill.pdf", category: "Bills", analysis: a)
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(AgentFile(p, settings: Settings()))) as? [String: Any])
        XCTAssertEqual(obj["due"] as? String, "2026-12-15")
        XCTAssertEqual(obj["financial_year"] as? String, "FY 2026-27")
        // Older plans without the new keys still decode.
        var old = obj; old["due"] = nil; old["financial_year"] = nil
        let back = try JSONDecoder().decode(AgentFile.self, from: JSONSerialization.data(withJSONObject: old))
        XCTAssertNil(back.due)
    }

    func testAgentRuleRoundTripsAlsoConditions() throws {
        let r = Rule(section: .routes, subject: .from, value: "Lumen", action: .fileUnder("Work/Big"), also: [.init(.amountOver, "500")])
        let ar = AgentRule(r)
        XCTAssertEqual(ar.also?.first?.subject, "amountOver")
        let back = try JSONDecoder().decode(AgentRule.self, from: JSONEncoder().encode(ar)).rule()
        XCTAssertEqual(back.also, r.also)
        // A flat rule without `also` still decodes, and encodes without the key.
        let flat = try JSONDecoder().decode(AgentRule.self, from: Data(#"{"id":"x","section":"names","subject":"from","value":"HDFC Bank","action":"callAs","argument":"HDFC","enabled":true}"#.utf8))
        XCTAssertEqual(try flat.rule().also, [])
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(flat), as: UTF8.self).contains("also"))
        let bad = AgentRule.Condition(subject: "colour", value: "red")
        var withBad = ar; withBad.also = [bad]
        XCTAssertThrowsError(try withBad.rule())
    }
}
