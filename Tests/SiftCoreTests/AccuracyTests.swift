import XCTest
@testable import SiftCore

/// A wider set of realistic documents. Each case states the name a careful person would give it.
final class AccuracyTests: XCTestCase {
    typealias L = Samples.Line

    struct Case { let file: String; let lines: [L]; let name: String?; let category: String; let image: Bool }

    static let cases: [Case] = [
        Case(file: "payslip_oct.pdf", lines: [
            L("LUMEN STUDIO LLP", 18, bold: true, y: 50), L("Payslip for the month of October 2026", 12, y: 80),
            L("Employee: Aarav Mehta", 10, y: 110), L("Pay date: 31 Oct 2026", 10, y: 126),
            L("Basic salary", 11, y: 170), L("₹1,20,000.00", 11, x: 420, y: 170),
            L("Deductions", 11, y: 192), L("₹14,400.00", 11, x: 420, y: 192),
            L("Net pay", 12, bold: true, y: 230), L("₹1,05,600.00", 12, bold: true, x: 420, y: 230),
        ], name: "Lumen Studio Payslip 2026-10 ₹1,05,600.pdf", category: "Finance", image: false),
        Case(file: "Statement_8812.pdf", lines: [
            L("HDFC Bank", 20, bold: true, y: 50), L("Account Statement", 14, y: 80),
            L("Statement period: 01 Oct 2026 to 31 Oct 2026", 10, y: 110), L("Statement date: 01 Nov 2026", 10, y: 126),
            L("Opening balance", 11, y: 170), L("₹82,410.22", 11, x: 420, y: 170),
            L("Closing balance", 11, y: 192), L("₹64,118.90", 11, x: 420, y: 192),
        ], name: "HDFC Bank Statement 2026-11.pdf", category: "Finance", image: false),
        Case(file: "booking-confirmation.pdf", lines: [
            L("Hotel Kanra Kyoto", 20, bold: true, y: 50), L("Booking confirmation", 14, y: 80),
            L("Confirmation number: KX-55120", 10, y: 110), L("Check-in: 18 Nov 2026", 11, y: 140), L("Check-out: 21 Nov 2026", 11, y: 158),
            L("Guests: 2   Room type: Deluxe Twin", 11, y: 176), L("Total paid", 12, bold: true, y: 220), L("¥96,000", 12, bold: true, x: 420, y: 220),
        ], name: "Hotel Kanra Kyoto Booking 2026-11-18 ¥96,000.pdf", category: "Travel/Tokyo 2026-11", image: false),
        Case(file: "MSA_final_v3.pdf", lines: [
            L("MASTER SERVICES AGREEMENT", 18, bold: true, y: 50),
            L("This Agreement is made on 01 Sep 2026 (the Effective Date) between", 10, y: 90),
            L("Orbit Analytics Pvt. Ltd. and Lumen Studio LLP (the parties).", 10, y: 106),
            L("1. Services. The parties hereby agree to the terms and conditions below.", 10, y: 140),
            L("2. Governing law. This agreement is governed by the laws of India.", 10, y: 160),
        ], name: "Orbit Analytics Master Services Agreement 2026-09-01.pdf", category: "Work", image: false),
        Case(file: "receipt-1029.pdf", lines: [
            L("ZipRide", 20, bold: true, y: 50), L("Receipt", 14, y: 80), L("Thanks for riding, Aarav", 10, y: 110),
            L("Trip on 03 Nov 2026", 10, y: 126), L("Fare", 11, y: 170), L("$13.40", 11, x: 420, y: 170),
            L("Booking fee", 11, y: 190), L("$1.80", 11, x: 420, y: 190), L("Total", 12, bold: true, y: 220), L("$15.20", 12, bold: true, x: 420, y: 220),
            L("Paid with Visa ****4417", 10, y: 250),
        ], name: "ZipRide Receipt 2026-11-03 $15.20.pdf", category: "Finance", image: false),
        Case(file: "IMG_7781.PNG", lines: [
            L("Messages", 40, bold: true, y: 60), L("Mom", 34, y: 140), L("Did you eat?", 30, y: 260), L("Yes! Dal and rice", 30, x: 300, y: 340),
        ], name: nil, category: "Screenshots", image: true),
        Case(file: "scan0001.pdf", lines: [
            L("Indus Airways", 20, bold: true, y: 50), L("E-Ticket / Itinerary Receipt", 14, y: 80),
            L("PNR: K7XQ2M", 10, y: 110), L("DEL → NRT   IA 7  Departure 16 Nov 2026 22:40", 11, y: 140),
            L("Passenger: MEHTA/AARAV", 10, y: 160), L("Total fare", 12, bold: true, y: 200), L("₹48,250", 12, bold: true, x: 420, y: 200),
        ], name: "Indus Airways Ticket DEL-NRT 2026-11-16 ₹48,250.pdf", category: "Travel/Tokyo 2026-11", image: false),
        Case(file: "CV-2026.pdf", lines: [
            L("Rohan Mehta", 22, bold: true, y: 50), L("Product Designer · Mumbai · linkedin.com/in/rohanmehta", 10, y: 82),
            L("Professional summary", 13, bold: true, y: 120), L("Designer with 8 years of experience in fintech.", 10, y: 140),
            L("Work experience", 13, bold: true, y: 180), L("Lumen Studio LLP — Lead Designer, 2022–2026", 10, y: 200),
            L("Education", 13, bold: true, y: 240), L("NID Ahmedabad, 2014", 10, y: 260), L("Skills", 13, bold: true, y: 300),
        ], name: "Rohan Mehta Resume 2026.pdf", category: "Work", image: false),
        Case(file: "f1040.pdf", lines: [
            L("Form 1040", 22, bold: true, y: 50), L("U.S. Individual Income Tax Return 2025", 13, y: 82),
            L("Department of the Treasury — Internal Revenue Service", 10, y: 104),
            L("Filing status: Single", 10, y: 140), L("Total tax", 11, y: 180), L("$8,214", 11, x: 420, y: 180),
        ], name: "Form 1040 2025.pdf", category: "Finance/FY 2025", image: false),
        // Financial year folders: India runs April–March (assessment year 2026-27 is FY 2025-26), the US January–December.
        Case(file: "form16.pdf", lines: [
            L("FORM NO. 16", 22, bold: true, y: 50), L("Certificate under section 203 of the Income-tax Act, 1961", 10, y: 82),
            L("Employer: Lumen Studio LLP", 11, y: 110), L("Assessment Year 2026-27", 11, y: 130),
            L("Period with the employer: 01 Apr 2025 to 31 Mar 2026", 10, y: 150), L("Total tax deducted", 11, y: 190), L("₹1,82,400", 11, x: 420, y: 190),
        ], name: "Lumen Studio Form No. 16 FY 2025-26.pdf", category: "Finance/FY 2025-26", image: false),
        Case(file: "w2_2025.pdf", lines: [
            L("Form W-2 Wage and Tax Statement 2025", 20, bold: true, y: 50), L("Department of the Treasury — Internal Revenue Service", 10, y: 82),
            L("Employer: Orbit Analytics Inc.", 11, y: 110), L("Wages, tips, other compensation", 10, y: 140), L("$96,000.00", 11, x: 420, y: 140),
        ], name: "Orbit Analytics Form W-2 Wage and Tax Statement 2025.pdf", category: "Finance/FY 2025", image: false),
    ]

    func testWiderSet() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sift-acc-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        for c in Self.cases {
            let u = dir.appendingPathComponent(c.file)
            if c.image { _ = try Samples.image(u, size: CGSize(width: 1179, height: 2556), background: .white, c.lines) }
            else { _ = try Samples.pdf(u, c.lines) }
        }
        if ProcessInfo.processInfo.environment["SIFT_DUMP_ACC"] != nil {
            for c in Self.cases { let x = await Extractor.extract(dir.appendingPathComponent(c.file)); print("##", c.file); x.lines.forEach { print(String(format: "%.3f %.3f", $0.box.minY, $0.box.height), $0.text) } }
        }
        let ps = await Scanner.scan([dir], settings: Settings())
        var misses: [String] = []
        for c in Self.cases {
            guard let p = ps.first(where: { $0.originalName == c.file }) else { misses.append("\(c.file): missing"); continue }
            if let want = c.name, p.newName != want { misses.append("\(c.file): got \"\(p.newName)\" want \"\(want)\" [\(p.analysis.kind)]") }
            if c.name == nil, c.image, !p.newName.hasPrefix("Screenshot") { misses.append("\(c.file): got \"\(p.newName)\"") }
            if c.name == nil, !c.image { print("·", c.file, "→", p.newName, p.analysis.kind) }
            if p.category != c.category { misses.append("\(c.file): category \(p.category) want \(c.category)") }
        }
        XCTAssertTrue(misses.isEmpty, "\n" + misses.joined(separator: "\n"))
    }

    /// Office and iWork documents are read and named like PDFs.
    func testOfficeAndIWork() async throws {
        let sb = try Sandbox("acc-office")
        try OfficeFixtures.xlsx(sb.root.appendingPathComponent("Book1.xlsx"), rows: [
            ["Nimbus Cloud Services, Inc."], ["INVOICE"], ["Invoice no.", "NIM-2026-8811"], ["Invoice date", "02 Nov 2026"],
            ["Description", "Amount"], ["Managed PostgreSQL", "$107.88"], ["Total", "$219.40"],
        ])
        try OfficeFixtures.pptx(sb.root.appendingPathComponent("Presentation1.pptx"), slides: [
            ["Q3 Roadmap Review", "Lumen Studio LLP", "14 Oct 2026"], ["Goals", "Ship search"],
        ])
        try OfficeFixtures.docx(sb.root.appendingPathComponent("Document1.docx"), paragraphs: [
            "Orbit Analytics Pvt. Ltd.", "Offer Letter", "Dear Aarav,", "We are delighted to offer you the role of Data Analyst.",
            "Your start date will be 05 Jan 2027.", "Kind regards,", "Meera Iyer",
        ])
        try OfficeFixtures.iwork(sb.root.appendingPathComponent("Untitled.pages"), preview: [
            L("BRIGHTWAVE ENERGY LTD", 48, bold: true, y: 80), L("Electricity Bill", 36, y: 160), L("Andheri East, Mumbai 400069", 24, y: 200),
            L("Bill date: 04 Nov 2026", 28, y: 240), L("Total amount payable   Rs. 2,304.00", 30, bold: true, y: 320),
        ])
        let ps = await Scanner.scan([sb.root], settings: Settings())
        let got = Dictionary(uniqueKeysWithValues: ps.map { ($0.originalName, $0.newName) })
        XCTAssertEqual(got["Book1.xlsx"], "Nimbus Cloud Services Invoice 2026-11-02 $219.40.xlsx")
        XCTAssertEqual(got["Presentation1.pptx"], "Lumen Studio Q3 Roadmap Review 2026-10-14.pptx")
        XCTAssertEqual(got["Document1.docx"], "Orbit Analytics Offer Letter 2027-01-05.docx")
        XCTAssertEqual(got["Untitled.pages"], "Brightwave Energy Bill 2026-11-04 ₹2,304.pages")
    }
}
