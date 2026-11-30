import XCTest
import AppKit
@testable import SiftCore

/// A stand-in model: returns canned text so tests can inject hallucinations.
struct StubWriter: AnswerWriter {
    var reply: String
    var label: String { "Stub Model" }
    func answer(question: String, passages: [String]) async -> String? { reply }
    func summarize(_ text: String, sentences: Int) async -> String? { reply }
}

final class GeneratedRouteTests: IntelligenceTestCase {
    func seed() async throws {
        let notes = try write("notes-sync.txt", """
            Meeting notes, product sync
            The team agreed to move the launch of the Otter app to 12 January 2027.
            Budget for the launch campaign stays at $12,000.
            Priya will own the onboarding redesign.
            """)
        await observe(notes, into: SearchIndex.shared)
    }

    func testHallucinatedNumberFallsBackToQuoted() async throws {
        try await seed()
        let a = await Ask.answer("what is the budget for the launch campaign", writer: StubWriter(reply: "The launch campaign budget is $15,500."))
        XCTAssertEqual(a.route, .quoted)
        XCTAssertTrue(a.text.contains("$12,000"), a.text)
        XCTAssertTrue(a.notes.joined().contains("15500"), "\(a.notes)")
        XCTAssertFalse(a.citations.isEmpty)
    }

    func testHallucinatedNameAndDateAreRejected() async throws {
        try await seed()
        let name = await Ask.answer("who owns the onboarding redesign", writer: StubWriter(reply: "Marcus owns the onboarding redesign."))
        XCTAssertEqual(name.route, .quoted)
        let date = await Ask.answer("when is the launch of the Otter app", writer: StubWriter(reply: "The Otter app launches on 3 March 2027."))
        XCTAssertNotEqual(date.route, .generated)
    }

    func testVerifiedAnswerIsGeneratedWithCitations() async throws {
        try await seed()
        let a = await Ask.answer("what is the budget for the launch campaign", writer: StubWriter(reply: "The launch campaign budget stays at $12,000."))
        XCTAssertEqual(a.route, .generated)
        XCTAssertEqual(a.routeLabel, "Written by Stub Model")
        XCTAssertTrue(a.answered)
        XCTAssertEqual(a.citations.first?.name, "notes-sync.txt")
    }

    func testModelSayingNotFoundFallsBackToQuoted() async throws {
        try await seed()
        let a = await Ask.answer("what is the budget for the launch campaign", writer: StubWriter(reply: "NOT FOUND"))
        XCTAssertEqual(a.route, .quoted)
    }

    func testVerifier() {
        let src = ["Total amount payable ₹2,304.00", "Bill date: 04 Nov 2026", "BRIGHTWAVE ENERGY LTD"]
        XCTAssertEqual(Verifier.unsupported("Brightwave asked for ₹2,304 on 4 Nov 2026.", sources: src), [])
        XCTAssertFalse(Verifier.unsupported("Brightwave asked for ₹2,450.", sources: src).isEmpty)
        XCTAssertFalse(Verifier.unsupported("It was due on 9 Dec 2026.", sources: src).isEmpty)
        XCTAssertFalse(Verifier.unsupported("You paid Northwind for it.", sources: src).isEmpty)
    }
}

final class SummarizeTests: IntelligenceTestCase {
    let memo = """
        Quarterly operations review

        Warehouse throughput rose by 14 percent in the third quarter after the new sorting line opened in Pune.
        Returns processing still takes four days on average, which is the main source of customer complaints.
        The team proposes hiring six more staff for the returns desk before the holiday season.
        Freight costs fell slightly because two carriers renegotiated their rates.
        The canteen menu will change next month.
        Next review is scheduled for 15 January 2027.
        """

    func testExtractiveSummaryWithBuiltInEngine() async throws {
        let f = try write("ops-review.txt", memo)
        var s = Settings(); s.engine = "builtIn"
        let writer = await Writers.available(settings: s)
        XCTAssertNil(writer, "the built-in engine has no writer")
        let sum = await Summarizer.summarize(f, sentences: 3, writer: writer)
        XCTAssertEqual(sum.route, "extractive")
        XCTAssertEqual(sum.sentences.count, 3)
        let passages = await SearchIndex.shared.passages(for: f)
        for sentence in sum.sentences {
            // Each sentence is verbatim from a passage, and its source points at that page with a box.
            XCTAssertTrue(passages.contains { $0.page == sentence.source.page && $0.text.contains(sentence.text) }, sentence.text)
            XCTAssertEqual(sentence.source.path, f.path)
            XCTAssertNotNil(sentence.source.box)
        }
        XCTAssertFalse(sum.text.contains("canteen"), sum.text)
    }

    func testWrittenSummaryKeepsOnlyTraceableSentences() async throws {
        let f = try write("ops-review.txt", memo)
        let good = "Warehouse throughput rose by 14 percent after the new sorting line opened in Pune. The team proposes hiring six more staff for the returns desk."
        let sum = await Summarizer.summarize(f, writer: StubWriter(reply: good + " Profits doubled to $4 million."))
        XCTAssertEqual(sum.route, "generated")
        XCTAssertEqual(sum.sentences.count, 2, "\(sum.sentences.map(\.text))")
        XCTAssertTrue(sum.sentences.allSatisfy { !$0.source.quote.isEmpty })
        XCTAssertFalse(sum.notes.isEmpty)
        let bad = await Summarizer.summarize(f, writer: StubWriter(reply: "Revenue grew 40 percent in Berlin."))
        XCTAssertEqual(bad.route, "extractive")
    }

    func testSummarizeAFileSiftHasNotReadYet() async throws {
        _ = try Samples.make(in: dir)
        let sum = await Summarizer.summarize(dir.appendingPathComponent("untitled.txt"), sentences: 2)
        XCTAssertFalse(sum.sentences.isEmpty)
        let indexed = await SearchIndex.shared.entry(for: dir.appendingPathComponent("untitled.txt"))
        XCTAssertNotNil(indexed, "reading it to summarise also indexes it")
    }
}

final class VisualSearchTests: IntelligenceTestCase {
    func picture(_ name: String, _ color: NSColor, labels: [String], index: SearchIndex) async throws -> URL {
        let u = try Samples.image(dir.appendingPathComponent(name), size: CGSize(width: 64, height: 64), background: color, [])
        var x = Extraction(url: u)
        x.imageLabels = labels
        x.pageCount = 1
        var a = Analysis(kind: .photo, category: "Photos")
        a.sceneLabels = labels
        await index.observe(x, a, at: u)
        return u
    }

    func testLabelVocabularySearch() async throws {
        let index = SearchIndex(directory: data)
        let beach = try await picture("IMG_0001.jpg", .systemTeal, labels: ["shore", "sand", "sky", "ocean"], index: index)
        let board = try await picture("IMG_0002.jpg", .white, labels: ["whiteboard", "office supplies"], index: index)
        _ = try await picture("IMG_0003.jpg", .systemGreen, labels: ["mountain", "hill", "sky"], index: index)
        _ = try Samples.make(in: dir)
        for n in ["IMG_4100.JPG", "invoice.pdf", "document.pdf"] { await observe(dir.appendingPathComponent(n), into: index) }

        let b = await index.search("beach")
        XCTAssertEqual(b.first?.file.path, beach.path, "beach finds a photo labelled shore/sand/ocean: \(b.map(\.file.url.lastPathComponent))")
        let w = await index.search("whiteboard")
        XCTAssertEqual(w.first?.file.path, board.path)
        let r = await index.search("receipt photo")
        XCTAssertEqual(r.first?.file.url.lastPathComponent, "IMG_4100.JPG", "\(r.map(\.file.url.lastPathComponent))")
        XCTAssertTrue(Visual.labels(for: "beach").contains { $0.label == "shore" })
    }

    func testFindSimilar() async throws {
        let index = SearchIndex(directory: data)
        let a = try Samples.image(dir.appendingPathComponent("a.png"), size: CGSize(width: 600, height: 800), background: .white, [
            .init("BOARDING PASS", 40, bold: true, y: 100), .init("BOM → DEL", 60, y: 200), .init("Gate B7", 30, y: 320)])
        let a2 = try Samples.image(dir.appendingPathComponent("a2.png"), size: CGSize(width: 600, height: 800), background: .white, [
            .init("BOARDING PASS", 40, bold: true, y: 100), .init("BOM → DEL", 60, y: 200), .init("Gate C3", 30, y: 320)])
        let b = try Samples.image(dir.appendingPathComponent("b.png"), size: CGSize(width: 600, height: 800), background: .systemOrange, [
            .init("SALE", 120, bold: true, y: 400)])
        for u in [a, a2, b] { await observe(u, into: index) }
        let hits = await index.similar(to: a)
        XCTAssertEqual(hits.first?.file.path, a2.path, "\(hits.map(\.file.url.lastPathComponent))")
        XCTAssertFalse(hits.contains { $0.file.path == a.path })
    }
}

final class IntelligenceCommandTests: IntelligenceTestCase {
    func testAskAndSummarizeAreCLIAndMCPCommands() async throws {
        let f = try write("notes.txt", "Budget for the launch campaign stays at $12,000.\nThe Otter app launches on 12 January 2027.")
        await observe(f, into: SearchIndex.shared)
        XCTAssertNotNil(AgentCommands.named("ask"))
        XCTAssertNotNil(AgentCommands.tool("sift_ask"))
        XCTAssertNotNil(AgentCommands.tool("sift_summarize"))
        let server = MCPServer(output: { _ in })
        let list = await server.handle(#"{"jsonrpc":"2.0","id":1,"method":"tools/list","params":{}}"#) ?? ""
        XCTAssertTrue(list.contains("sift_ask") && list.contains("sift_summarize") && list.contains("sift_index_crawl"))
        let call = #"{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"sift_ask","arguments":{"question":"what is the budget for the launch campaign"}}}"#
        let replyLine = await server.handle(call)
        let reply = try XCTUnwrap(replyLine)
        let obj = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: Any])
        let content = try XCTUnwrap((obj["result"] as? [String: Any])?["structuredContent"] as? [String: Any])
        XCTAssertEqual(content["answered"] as? Bool, true)
        XCTAssertEqual(content["route"] as? String, "quoted")
        XCTAssertTrue((content["text"] as? String ?? "").contains("$12,000"))
        // CLI words become the question.
        let cli = try await AgentCommands.named("ask")!.run(AgentCommands.arguments(fromCLI: ["when", "does", "the", "Otter", "app", "launch"]))
        XCTAssertTrue((cli as? Answer)?.answered ?? false)
    }

    func testAgentAccessSwitch() async throws {
        var s = Settings(); s.intelligence.agentIndexAccess = false; s.save()
        do {
            _ = try await AgentCommands.named("ask")!.run(["question": "anything"])
            XCTFail("ask must refuse when agent access is off")
        } catch let e as AgentError { XCTAssertEqual(e.code, "index_access_off") }
        // The core MCP search and read tools honour the same switch.
        let f = try write("note.txt", "Budget for the launch campaign stays at $12,000.")
        let server = MCPServer(output: { _ in })
        for (tool, args) in [("sift_search", #"{"query":"budget"}"#), ("sift_read", #"{"path":"\#(f.path)"}"#)] {
            let reply = await server.handle(#"{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"\#(tool)","arguments":\#(args)}}"#) ?? ""
            XCTAssertTrue(reply.contains("index_access_off") && reply.contains(#""isError":true"#), "\(tool): \(reply)")
        }
    }

    func testSettingsDecodeOldFiles() throws {
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"template":"{who}"}"#.utf8))
        XCTAssertTrue(old.intelligence.agentIndexAccess)
        XCTAssertFalse(old.intelligence.crawlFolders)
        let partial = try JSONDecoder().decode(Settings.self, from: Data(#"{"intelligence":{"crawlFolders":true}}"#.utf8))
        XCTAssertTrue(partial.intelligence.crawlFolders)
        XCTAssertEqual(partial.intelligence.summarySentences, 3)
    }
}
