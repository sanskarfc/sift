import XCTest
@testable import SiftCore

final class RuleParserTests: XCTestCase {
    typealias C = Rule.Condition
    struct Fixture { let text: String; let section: Rule.Section; let subject: Rule.Subject; let value: String; let action: Rule.Action; let also: [C] }
    static func f(_ t: String, _ sec: Rule.Section, _ sub: Rule.Subject, _ v: String, _ a: Rule.Action, _ also: [C] = []) -> Fixture {
        Fixture(text: t, section: sec, subject: sub, value: v, action: a, also: also)
    }

    static let understood: [Fixture] = [
        f("anything from Lumen over $500 goes in Work/Big invoices", .routes, .from, "Lumen", .fileUnder("Work/Big invoices"), [C(.amountOver, "500")]),
        f("invoices from Nimbus go to Work/Nimbus", .routes, .kind, "invoice", .fileUnder("Work/Nimbus"), [C(.from, "Nimbus")]),
        f("put receipts in Finance/Receipts", .routes, .kind, "receipt", .fileUnder("Finance/Receipts")),
        f("file bills under Home/Utilities", .routes, .kind, "bill", .fileUnder("Home/Utilities")),
        f("screenshots go to the Screenshots/Old folder", .routes, .kind, "screenshot", .fileUnder("Screenshots/Old")),
        f("call Nimbus Cloud Services as Nimbus", .names, .from, "Nimbus Cloud Services", .callAs("Nimbus")),
        f("rename HDFC Bank Limited to HDFC", .names, .from, "HDFC Bank Limited", .callAs("HDFC")),
        f("treat ACME Corporation as Acme", .names, .from, "ACME Corporation", .callAs("Acme")),
        f("never touch files named budget", .ignore, .nameContains, "budget", .leaveAlone),
        f("leave anything containing 'draft' alone", .ignore, .textContains, "draft", .leaveAlone),
        f("don't rename screenshots", .ignore, .kind, "screenshot", .neverRename),
        f("keep the names of photos", .ignore, .kind, "photo", .neverRename),
        f("move receipts older than 90 days to the trash", .routes, .kind, "receipt", .moveToTrash, [C(.olderThanDays, "90")]),
        f("trash installers older than 2 weeks", .routes, .kind, "installer", .moveToTrash, [C(.olderThanDays, "14")]),
        f("anything mentioning project apollo goes to Work/Apollo", .routes, .textContains, "project apollo", .fileUnder("Work/Apollo")),
        f("bills under ₹1000 go to Finance/Small bills", .routes, .kind, "bill", .fileUnder("Finance/Small bills"), [C(.amountUnder, "1000")]),
        f("files in ~/Downloads/Clients go to Work/Clients", .routes, .inFolder, "~/Downloads/Clients", .fileUnder("Work/Clients")),
        f("name invoices as {date} {who} {amount}", .routes, .kind, "invoice", .nameWith("{date} {who} {amount}")),
        f("statements from HDFC Bank go in Finance/Bank", .routes, .kind, "statement", .fileUnder("Finance/Bank"), [C(.from, "HDFC Bank")]),
        f("payslips go to Finance/Salary.", .routes, .kind, "payslip", .fileUnder("Finance/Salary")),
        f("tickets over $100 go to Travel/Expensive", .routes, .kind, "ticket", .fileUnder("Travel/Expensive"), [C(.amountOver, "100")]),
        f("ignore files named node_modules", .ignore, .nameContains, "node_modules", .leaveAlone),
        f("don't touch anything from Mom", .ignore, .from, "Mom", .leaveAlone),
        f("photos should go in Pictures/Phone", .routes, .kind, "photo", .fileUnder("Pictures/Phone")),
        f("anything with \u{201C}tax\u{201D} in the name goes to Finance/Tax", .routes, .nameContains, "tax", .fileUnder("Finance/Tax")),
        f("contracts from Orbit Analytics over $10,000 go to Work/Contracts/Big", .routes, .kind, "contract", .fileUnder("Work/Contracts/Big"), [C(.from, "Orbit Analytics"), C(.amountOver, "10000")]),
        f("documents older than 1 year go to Archive", .routes, .kind, "document", .fileUnder("Archive"), [C(.olderThanDays, "365")]),
    ]

    static let unclear = ["make my files nice", "from Lumen", "go to Work/Stuff", "everything goes to /etc/secret"]

    func testThirtySentences() {
        XCTAssertEqual(Self.understood.count + Self.unclear.count, 31)
        for fx in Self.understood {
            let p = RuleParser.parse(fx.text)
            guard p.understood, let r = p.rule else { XCTFail("\(fx.text): \(p.message)"); continue }
            XCTAssertEqual(r.section, fx.section, fx.text)
            XCTAssertEqual(r.subject, fx.subject, fx.text)
            XCTAssertEqual(r.value, fx.value, fx.text)
            XCTAssertEqual(r.action, fx.action, fx.text)
            XCTAssertEqual(r.also, fx.also, fx.text)
            XCTAssertEqual(p.message, r.sentence)
        }
        for t in Self.unclear {
            let p = RuleParser.parse(t)
            XCTAssertFalse(p.understood, t)
            XCTAssertNil(p.rule, t)
            XCTAssertNotNil(p.nearest, "\(t) still gets the nearest rule")
            XCTAssertTrue(p.message.hasPrefix("Couldn't understand"), p.message)
        }
        XCTAssertEqual(RuleParser.parse("from Lumen").nearest?.value, "Lumen")
        XCTAssertTrue(RuleParser.parse("receipts go to /etc/secret").message.contains("isn't a folder inside"), "absolute folders are refused")
    }

    func testAndConditionsMatchAndOldRulesDecode() throws {
        let r = RuleParser.parse("anything from Lumen over $500 goes in Work/Big invoices").rule!
        var a = Analysis(kind: .invoice, who: "Lumen Studio", amount: "$800", category: "Finance")
        let u = URL(fileURLWithPath: "/tmp/x.pdf")
        XCTAssertTrue(r.matches(a, url: u, text: ""))
        a.amount = "$200"
        XCTAssertFalse(r.matches(a, url: u, text: ""), "every condition must match")
        XCTAssertEqual(r.sentence, "When from is \u{201C}Lumen\u{201D} and amount over 500, file under Work/Big invoices.")
        // Rules saved before `also` existed still load.
        let old = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","section":"routes","subject":"from","value":"Lumen","action":{"fileUnder":{"_0":"Work"}},"enabled":true}"#
        let decoded = try JSONDecoder().decode(Rule.self, from: Data(old.utf8))
        XCTAssertEqual(decoded.also, [])
        XCTAssertEqual(decoded.folder, "Work")
        let round = try JSONDecoder().decode(Rule.self, from: JSONEncoder().encode(r))
        XCTAssertEqual(round, r)
    }

    func testRuleEngineAppliesAndRule() async throws {
        let sb = try Sandbox("rules-and")
        _ = try Samples.make(in: sb.root)
        var s = Settings()
        s.rules = [RuleParser.parse("bills from Brightwave over ₹2000 go to Home/Power").rule!, RuleParser.parse("invoices from Nimbus over $1000 go to Work/Big").rule!]
        let ps = await Scanner.scan(files: [sb.root.appendingPathComponent("document.pdf"), sb.root.appendingPathComponent("invoice.pdf")], settings: s)
        let by = Dictionary(uniqueKeysWithValues: ps.map { ($0.originalName, $0) })
        XCTAssertEqual(by["document.pdf"]?.category, "Home/Power")
        XCTAssertEqual(by["invoice.pdf"]?.category, "Finance", "$138.80 is not over $1000")
    }
}
