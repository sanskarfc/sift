import XCTest
@testable import SiftCore

final class AskTests: IntelligenceTestCase {
    static let now = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 11, day: 30))!

    struct Case {
        var q: String
        /// Text the answer must contain; nil means it must say it couldn't find it.
        var expect: String?
        /// A file the citations must include.
        var cites: String?
        init(_ q: String, _ expect: String?, _ cites: String? = nil) { self.q = q; self.expect = expect; self.cites = cites }
    }

    static let cases: [Case] = [
        Case("how much did I spend at Daily Basket in November", "2,696.50", "scan0043.pdf"),
        Case("How much did I spend at Daily Basket in October?", "842", "scan0042.pdf"),
        Case("how much have I spent at Daily Basket", "3,538.50", "IMG_4100.JPG"),
        Case("how much did I spend on groceries", "3,538.50", "scan0042.pdf"),
        Case("how much did I spend in November", "5,000.50", "document.pdf"),
        Case("when is my flight to Tokyo", "14 Dec 2026", "eticket-8841.pdf"),
        Case("what is my PNR", "K7XQ2M", "IMG_5019.PNG"),
        Case("what gate does my Delhi flight board from", "B7", "IMG_5019.PNG"),
        Case("which seat do I have on the Tokyo flight", "32A", "eticket-8841.pdf"),
        Case("what's the booking reference for my Tokyo flight", "QX4L9P", "eticket-8841.pdf"),
        Case("how much was the Tokyo flight", "62,400", "eticket-8841.pdf"),
        Case("how much was my electricity bill", "2,304", "document.pdf"),
        Case("what was the total on the Nimbus invoice", "138.80", "invoice.pdf"),
        Case("how much do I owe Nimbus", "138.80", "invoice.pdf"),
        Case("when was the Nimbus invoice issued", "2 Oct 2026", "invoice.pdf"),
        Case("what's my latest invoice", "Nimbus", "invoice.pdf"),
        Case("what was my most recent bill", "1,210.50", "scan0043.pdf"),
        Case("what's my oldest bill", "Skyline", "statement_oct.pdf"),
        Case("how many bills did I get in October", "2 bills", "statement_oct.pdf"),
        Case("how many receipts do I have", "1 receipt", "IMG_4100.JPG"),
        Case("list my bills", "4 bills", "document.pdf"),
        Case("how much is my phone bill", "45.20", "statement_oct.pdf"),
        Case("when is my phone bill due", "2 Nov 2026", "statement_oct.pdf"),
        Case("when is my electricity bill due", "18 Nov 2026", "document.pdf"),
        Case("when is the Nimbus invoice due", "16 Oct 2026", "invoice.pdf"),
        Case("how much did I pay Skyline Mobile in October", "45.20", "statement_oct.pdf"),
        Case("how much was the hotel in Tokyo", "88,000", "confirmation.pdf"),
        Case("when do I check in at the hotel", "15 Dec 2026", "confirmation.pdf"),
        Case("what's the confirmation number for the hotel", "HV-55102", "confirmation.pdf"),
        Case("when is the Arijit concert", "6 Dec 2026", "download (28).png"),
        Case("what is the booking ID for the Arijit concert", "BMS-88213904", "download (28).png"),
        Case("how much was the basmati rice", "1,090.00", "IMG_4100.JPG"),
        Case("what is the consumer number on my electricity bill", "4410 2291 08", "document.pdf"),
        Case("what position was I offered", "Product Designer", "untitled.txt"),
        Case("when do I start at Lumen Studio", "5 Jan 2027", "untitled.txt"),
        Case("what is the launch date for the Otter app", "12 January 2027", "notes-sync.txt"),
        Case("what is the budget for the launch campaign", "$12,000", "notes-sync.txt"),
        Case("who owns the onboarding redesign", "Priya", "notes-sync.txt"),
        Case("what did the beta testers ask for", "offline mode", "notes-sync.txt"),
        // Unanswerable: must say so.
        Case("what is my passport number", nil),
        Case("how much did I spend at Starbucks", nil),
        Case("when is my flight to Paris", nil),
        Case("how much was my rent in October", nil),
        Case("what is my blood type", nil),
    ]

    func testFixtureQuestions() async throws {
        try AskFixtures.make(in: dir)
        var s = Settings(); s.addFinderTags = false
        _ = await Scanner.scan([dir], settings: s)
        var correct = 0
        var failures: [String] = []
        for c in Self.cases {
            let a = await Ask.answer(c.q, now: Self.now)
            // The contract: an answer without a citation is never given.
            XCTAssertEqual(a.answered, !a.citations.isEmpty, c.q)
            if a.answered { XCTAssertNotEqual(a.route, .none, c.q) } else { XCTAssertEqual(a.text, Answer.notFound, c.q) }
            for cite in a.citations {
                XCTAssertFalse(cite.quote.isEmpty, c.q)
                XCTAssertTrue(FileManager.default.fileExists(atPath: cite.path), c.q)
            }
            let ok: Bool
            if let e = c.expect {
                ok = a.answered && a.text.contains(e) && (c.cites.map { n in a.citations.contains { $0.name == n } } ?? true)
            } else {
                ok = !a.answered
            }
            if ok { correct += 1 } else { failures.append("\(c.q) → [\(a.route.rawValue)] \(a.text) \(a.citations.map(\.name))") }
        }
        let rate = Double(correct) / Double(Self.cases.count)
        print("Ask fixtures: \(correct)/\(Self.cases.count)\n" + failures.joined(separator: "\n"))
        XCTAssertGreaterThanOrEqual(Self.cases.count, 40)
        XCTAssertGreaterThanOrEqual(rate, 0.9, failures.joined(separator: "\n"))
    }

    func testComputedAnswerShowsItsRowsAndTotals() async throws {
        try AskFixtures.make(in: dir)
        var s = Settings(); s.addFinderTags = false
        let files = ["scan0042.pdf", "scan0043.pdf", "statement_oct.pdf"].map { dir.appendingPathComponent($0) }
        _ = await Scanner.scan(files: files, settings: s)
        let a = await Ask.answer("how much did I spend at Daily Basket", now: Self.now)
        XCTAssertEqual(a.route, .computed)
        XCTAssertEqual(a.routeLabel, "Computed")
        XCTAssertEqual(Set(a.rows.map(\.name)), ["scan0042.pdf", "scan0043.pdf"])
        XCTAssertEqual(a.totals["₹"] ?? 0, 2052.5, accuracy: 0.001)
        XCTAssertTrue(a.citations.allSatisfy { $0.field == "amount" && $0.box != nil })
        // JSON for agents is snake_case.
        let json = String(decoding: try JSONEncoder().encode(a), as: UTF8.self)
        XCTAssertTrue(json.contains("\"route_label\""))
    }

    func testParserReadsIntentFiltersAndDates() {
        let q = QuestionParser.parse("How much did I spend at Daily Basket last month?", senders: ["Daily Basket", "Nimbus Cloud Services"], now: Self.now)
        XCTAssertEqual(q.intent, .total)
        XCTAssertEqual(q.who, "Daily Basket")
        XCTAssertEqual(q.period, "last month")
        XCTAssertEqual(q.from.map { Format.date($0) }, "2026-10-01")
        XCTAssertTrue(q.terms.isEmpty, "\(q.terms)")
        let w = QuestionParser.parse("when is my next flight to Tokyo", now: Self.now)
        XCTAssertEqual(w.intent, .when)
        XCTAssertTrue(w.upcoming)
        XCTAssertEqual(w.terms, ["flight", "tokyo"])
        let c = QuestionParser.parse("how many receipts in December", now: Self.now)
        XCTAssertEqual(c.intent, .count)
        XCTAssertEqual(c.kinds, [.receipt])
        XCTAssertEqual(c.period, "December 2026")
    }

    func testDueQuestionsAnswerWithTheDueDate() async throws {
        typealias L = Samples.Line
        // The due date sits on the line under its label, well after the bill date.
        let bill = try Samples.pdf(dir.appendingPathComponent("kestrel-nov.pdf"), [
            L("KESTREL BROADBAND", 20, bold: true, y: 60),
            L("Broadband bill", 14, y: 92),
            L("Bill date 20 Nov 2026", 11, y: 130),
            L("Total payable $59.00", 12, bold: true, y: 160),
            L("Payment due date", 11, y: 190),
            L("12 Dec 2026", 11, y: 205),
        ])
        var s = Settings(); s.addFinderTags = false
        _ = await Scanner.scan(files: [bill], settings: s)
        XCTAssertTrue(QuestionParser.parse("when is my broadband bill due", now: Self.now).asksDue)
        let a = await Ask.answer("when is my broadband bill due", now: Self.now)
        XCTAssertEqual(a.route, .computed)
        XCTAssertTrue(a.text.contains("12 Dec 2026"), a.text)
        XCTAssertEqual(a.citations.first?.field, "due")
        XCTAssertEqual(a.citations.first?.quote, "12 Dec 2026")
        XCTAssertNotNil(a.citations.first?.box)
        // Without "due" it is still the bill's own date.
        let issued = await Ask.answer("when was my broadband bill", now: Self.now)
        XCTAssertTrue(issued.text.contains("20 Nov 2026"), issued.text)
    }

    func testEmptyIndexSaysItCouldNotFind() async throws {
        let a = await Ask.answer("how much did I spend on coffee", now: Self.now)
        XCTAssertFalse(a.answered)
        XCTAssertEqual(a.route, .none)
        XCTAssertTrue(a.citations.isEmpty)
        XCTAssertEqual(a.text, "I couldn't find that in your files.")
    }
}
