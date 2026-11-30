import XCTest
@testable import SiftCore

final class GroupingTests: XCTestCase {
    func date(_ s: String) -> Date { Parse.dates(in: s).first!.0 }

    func testFinancialYearLabels() {
        XCTAssertEqual(FinancialYear.label(for: date("2026-03-31"), startMonth: 4), "FY 2025-26")
        XCTAssertEqual(FinancialYear.label(for: date("2026-04-01"), startMonth: 4), "FY 2026-27")
        XCTAssertEqual(FinancialYear.label(for: date("2026-03-31"), startMonth: 1), "FY 2026")
        XCTAssertEqual(FinancialYear.label(for: date("2026-06-30"), startMonth: 7), "FY 2025-26")
        XCTAssertEqual(FinancialYear.explicit(in: "Assessment Year 2026-27"), 2025)
        XCTAssertEqual(FinancialYear.explicit(in: "for F.Y. 2024-2025"), 2024)
        XCTAssertEqual(FinancialYear.defaultStart(region: "IN"), 4)
        XCTAssertEqual(FinancialYear.defaultStart(region: "US"), 1)
        XCTAssertEqual(FinancialYear.defaultStart(region: "AU"), 7)
    }

    func testFYTokenAndAllFinanceOption() throws {
        var s = Settings(); s.sorting.financialYearStart = 4
        s.template = "{who} {what} {fy}"
        let a = Analysis(kind: .invoice, who: "Nimbus", date: date("2026-02-10"), category: "Finance", confidence: 0.95)
        XCTAssertEqual(Namer.name(for: a, original: URL(fileURLWithPath: "/tmp/inv1.pdf"), settings: s), "Nimbus Invoice FY 2025-26.pdf")
        s.sorting.financialYearStart = 1
        XCTAssertEqual(Namer.name(for: a, original: URL(fileURLWithPath: "/tmp/inv1.pdf"), settings: s), "Nimbus Invoice FY 2026.pdf")
    }

    func testDueDateAndFinanceByYear() async throws {
        let sb = try Sandbox("due")
        _ = try Samples.make(in: sb.root.appendingPathComponent("in"))
        var s = Settings(); s.sorting.financialYearAllFinance = true; s.sorting.financialYearStart = 1
        let ps = await Scanner.scan(files: [sb.root.appendingPathComponent("in/invoice.pdf"), sb.root.appendingPathComponent("in/document.pdf")], settings: s)
        let by = Dictionary(uniqueKeysWithValues: ps.map { ($0.originalName, $0) })
        XCTAssertEqual(by["invoice.pdf"]?.analysis.due.map { Format.date($0) }, "2026-10-16")
        XCTAssertEqual(by["document.pdf"]?.analysis.due.map { Format.date($0) }, "2026-11-18", "Pay before 18 Nov 2026")
        XCTAssertEqual(by["invoice.pdf"]?.category, "Finance/FY 2026")
        XCTAssertEqual(by["document.pdf"]?.category, "Finance/FY 2026-27", "₹ bills follow India's April year")
        // The old shape still decodes.
        let a = try JSONDecoder().decode(Analysis.self, from: Data(#"{"kind":"bill"}"#.utf8))
        XCTAssertNil(a.due)
    }

    func proposal(_ name: String, _ kind: DocKind, date d: String, place: String? = nil, who: String? = nil, category: String) -> Proposal {
        var a = Analysis(kind: kind, who: who, date: date(d), place: place, category: category, confidence: 0.9)
        a.fieldConfidence = ["who": 1]
        return Proposal(source: URL(fileURLWithPath: "/tmp/\(name)"), newName: name, category: category, analysis: a)
    }

    func testTripsGroupByDateWindowAndDestination() {
        var ps = [
            proposal("t1.pdf", .ticket, date: "2026-11-16", place: "DEL-NRT", category: "Travel"),
            proposal("h1.pdf", .booking, date: "2026-11-18", who: "Hotel Kanra Kyoto", category: "Travel"),
            proposal("t2.pdf", .ticket, date: "2026-11-24", place: "KIX-DEL", category: "Travel"),
            proposal("goa.pdf", .ticket, date: "2027-01-10", place: "BOM-GOI", category: "Travel"),
            proposal("ruled.pdf", .ticket, date: "2026-11-17", place: "DEL-NRT", category: "Work/Trips"),
        ]
        Grouping.apply(&ps, settings: Settings())
        XCTAssertEqual(ps.map(\.category), ["Travel/Tokyo 2026-11", "Travel/Tokyo 2026-11", "Travel/Tokyo 2026-11", "Travel", "Work/Trips"])
        XCTAssertTrue(ps[0].analysis.reasons.last!.contains("trip to Tokyo"))
    }

    func testPhotosByDayNeedSix() {
        var ps = (1...6).map { proposal("IMG_\($0).HEIC", .photo, date: "2026-01-04", place: $0 < 5 ? "Goa" : nil, category: "Photos") }
        ps += (1...3).map { proposal("IMG_9\($0).HEIC", .photo, date: "2026-01-05", category: "Photos") }
        Grouping.apply(&ps, settings: Settings())
        XCTAssertEqual(Set(ps.prefix(6).map(\.category)), ["Photos/2026-01-04 Goa"])
        XCTAssertEqual(Set(ps.suffix(3).map(\.category)), ["Photos"])
        var off = Settings(); off.sorting.photosByDay = false
        var again = (1...6).map { proposal("IMG_\($0).HEIC", .photo, date: "2026-01-04", category: "Photos") }
        Grouping.apply(&again, settings: off)
        XCTAssertEqual(Set(again.map(\.category)), ["Photos"])
    }

    func testReceiptBundleCSVTotalEqualsSumOfNames() async throws {
        let sb = try Sandbox("bundle")
        let names = ["Daily Basket Receipt 2026-10-03 ₹1,486.pdf", "ZipRide Receipt 2026-10-11 ₹215.50.pdf",
                     "Smith, Jones Partners Invoice 2026-10-20 ₹2,304.pdf", "Daily Basket Receipt 2026-11-02 ₹999.pdf"]
        var files: [(url: URL, analysis: Analysis)] = []
        for n in names {
            let u = try sb.file("Finance/\(n)", "%PDF " + n)
            let parts = n.split(separator: " ")
            let amount = String(parts.last!.dropLast(4))
            let kind: DocKind = n.contains("Invoice") ? .invoice : .receipt
            files.append((u, Analysis(kind: kind, who: parts.prefix { !["Receipt", "Invoice"].contains(String($0)) }.joined(separator: " "),
                                      amount: amount, date: date(String(parts[parts.count - 2])), category: "Finance", confidence: 0.9)))
        }
        files.append((try sb.file("Finance/statement.pdf"), Analysis(kind: .statement, amount: "₹5", date: date("2026-10-05"), category: "Finance")))
        let r = try await ReceiptBundler.bundle(files, period: "2026-10", into: sb.root, library: sb.library)
        XCTAssertEqual(URL(fileURLWithPath: r.path).lastPathComponent, "Receipts 2026-10.zip")
        XCTAssertEqual(r.rows.count, 3)
        let fromNames = names.prefix(3).map { n -> Double in Parse.amount(in: String(n.split(separator: " ").last!.dropLast(4)))!.number }.reduce(0, +)
        // The ZIP holds the three files and a summary whose Total row equals the sum read from the names.
        let zip = URL(fileURLWithPath: r.path)
        XCTAssertEqual(Set(Zip.names(in: zip)), Set(names.prefix(3) + ["summary.csv"]))
        let csv = String(decoding: try XCTUnwrap(Zip.read("summary.csv", in: zip)), as: UTF8.self)
        let total = try XCTUnwrap(csv.split(separator: "\n").first { $0.hasPrefix("Total,") })
        XCTAssertEqual(Double(total.split(separator: ",", omittingEmptySubsequences: false)[2]), fromNames)
        XCTAssertEqual(r.totals["₹"], fromNames, csv)
        XCTAssertTrue(csv.contains("\"Smith, Jones Partners\""), "commas are quoted")
        XCTAssertEqual(Zip.read(names[0], in: zip), Data(("%PDF " + names[0]).utf8))
        // The system unzip agrees the archive is valid.
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/unzip"); p.arguments = ["-tq", zip.path]
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        try p.run(); p.waitUntilExit()
        XCTAssertEqual(p.terminationStatus, 0)
        // Originals stay; undo trashes the ZIP.
        XCTAssertEqual(sb.names("Finance").count, 5)
        _ = await sb.library.undo(batch: UUID(uuidString: r.batch!.id)!)
        XCTAssertFalse(FileManager.default.fileExists(atPath: zip.path))
        XCTAssertEqual(sb.names(".trash"), ["Receipts 2026-10.zip"])
    }
}
