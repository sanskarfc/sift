import XCTest
@testable import SiftCore

/// Amounts whose currency sign OCR mangled, and payment-app screenshots. Lines are as Vision read them on the
/// OCR accuracy set (docs/accuracy/2026-12-01-money.md).
final class MoneyTests: XCTestCase {

    // MARK: Sign repair

    func testRupeeReadAsDigitIsRepairedWhenARereadSeesTheSign() {
        // ₹1,36,243.65 → "71,36,243.65"; the plain re-read shows ₴ before 1,36,243.65.
        XCTAssertEqual(Parse.repairAmount(read: "Fare total 71,36,243.65", plain: "Fare total ₴1,36,243.65", japanese: "Fare total ¥1,36,243.65", evidence: nil), "₹1,36,243.65")
        // ₹95,406 → "295,406.00"; only the Japanese re-read sees a sign (マ).
        XCTAssertEqual(Parse.repairAmount(read: "TOTAL 295,406.00", plain: "TOTAL 295,406.00", japanese: "TOTAL マ95,406.00", evidence: nil), "₹95,406.00")
        // ₹89,555 → "789,555.00"; a re-read without the 7 is enough.
        XCTAssertEqual(Parse.repairAmount(read: "Fare total 789,555.00", plain: "Fare total #89,555.00", japanese: nil, evidence: nil), "₹89,555.00")
    }

    func testLeadingSevenStaysWithoutEvidence() {
        // Nothing says the 7 is a sign: keep the number.
        XCTAssertNil(Parse.repairAmount(read: "TOTAL 789,555.00", plain: "TOTAL 789,555.00", japanese: "TOTAL 789,555.00", evidence: nil))
        XCTAssertNil(Parse.repairAmount(read: "Total $7,136.20", plain: nil, japanese: nil, evidence: nil))
    }

    func testRupeeLookalikeSigns() {
        XCTAssertEqual(Parse.repairAmount(read: "TOTAL ₴50,983.00", plain: nil, japanese: nil, evidence: nil), "₹50,983.00")
        XCTAssertEqual(Parse.repairAmount(read: "TOTAL {1,34,734.00", plain: nil, japanese: nil, evidence: nil), "₹1,34,734.00")
        XCTAssertEqual(Parse.repairAmount(read: "71,42,729.00", plain: "₽1,42,729.00", japanese: "¥1,42,729.00", evidence: nil), "₹1,42,729.00")
    }

    func testYenSigns() {
        XCTAssertEqual(Parse.repairAmount(read: "TOTAL Y248,184", plain: "TOTAL Y248,184", japanese: "TOTAL ¥248,184", evidence: nil), "¥248,184")
        XCTAssertEqual(Parse.repairAmount(read: "TOTAL ·78,785", plain: "TOTAL ·78,785", japanese: "TOTAL ¥78,785", evidence: nil), "¥78,785")
        // A ¥-shaped sign before paise is ₹: yen has no minor unit.
        XCTAssertEqual(Parse.repairAmount(read: "Fare total ?52,177.77", plain: "Fare total 752,177.77", japanese: "Fare total ¥52,177.77", evidence: nil), "₹52,177.77")
    }

    func testDocumentCurrencyNamesAnUnreadableSign() {
        XCTAssertEqual(Parse.repairAmount(read: "Total *80,048", plain: "Total *80,048", japanese: "Total *80,048", evidence: "¥"), "¥80,048")
        XCTAssertEqual(Parse.repairAmount(read: ":9,081.97", plain: ":9,081.97", japanese: "：9,081.97", evidence: nil), "¤9,081.97")
        XCTAssertNil(Parse.currencyEvidence("Receipt\nTOTAL 9,081.97"))
        XCTAssertEqual(Parse.currencyEvidence("Paid via UPI\n500.00"), "₹")
        XCTAssertNil(Parse.currencyEvidence("Room occupied by Cupid"))
    }

    func testCleanSignsAreLeftAlone() {
        XCTAssertNil(Parse.repairAmount(read: "TOTAL $3,333.19", plain: nil, japanese: nil, evidence: nil))
        XCTAssertNil(Parse.repairAmount(read: "TOTAL 4.955,57 €", plain: nil, japanese: nil, evidence: nil))
        XCTAssertNil(Parse.repairAmount(read: "TOTAL £1,553.17", plain: "TOTAL £1,553.17", japanese: "TOTAL E1,553.17", evidence: nil))
    }

    func testDollarContradictedByRereadsIsRepaired() {
        // QA P1: "₹1,486.00" read as a clean "$1,486.00"; the plain re-read shows a 2 for the sign, the Japanese one ¥.
        XCTAssertEqual(Parse.repairAmount(read: "Total paid: $1,486.00", plain: "Total paid: 21,486.00", japanese: "Total paid： ¥1,486.00", evidence: "$"), "₹1,486.00")
        XCTAssertEqual(Parse.repairAmount(read: "$1,486.00", plain: "$1,486.00", japanese: "¥1,486.00", evidence: "$"), "₹1,486.00")
        XCTAssertEqual(Parse.repairAmount(read: "Total $4,800", plain: "Total $4,800", japanese: "Total ¥4,800", evidence: "$"), "¥4,800")
        // Re-reads that agree with $ keep it.
        XCTAssertNil(Parse.repairAmount(read: "Total $1,486.00", plain: "Total $1,486.00", japanese: "Total $1,486.00", evidence: "$"))
        XCTAssertNil(Parse.repairAmount(read: "Total $71.20", plain: "Total 71.20", japanese: "Total 71.20", evidence: "$"))
        XCTAssertTrue(Extractor.isPayableDollarLine("Total paid: $1,486.00"))
        XCTAssertTrue(Extractor.isPayableDollarLine("$1,486.00"))
        XCTAssertFalse(Extractor.isPayableDollarLine("Subtotal $1,200.00"))
        XCTAssertFalse(Extractor.isPayableDollarLine("Total paid: ₹1,486.00"))
    }

    /// The QA repro end to end: a receipt image whose ₹ Vision reads as "$".
    func testRupeeReadAsDollarOnAReceiptImage() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("sift-rupee-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let lines = ["MAPLE MARKET", "RECEIPT", "Date: 09/11/2026", "Receipt No: 1234", "Total paid: ₹1,486.00"].enumerated()
            .map { Samples.Line($0.element, 84, x: 80, y: 116 + CGFloat($0.offset) * 184) }
        let u = dir.appendingPathComponent("IMG_1001.png")
        try AccuracySet.writePNG(AccuracySet.render(lines, size: CGSize(width: 1920, height: 1400), ink: 0), to: u)
        let x = Extractor.readSync(u)
        let a = Analyzer.analyze(x)
        XCTAssertEqual(a.amount, "₹1,486", x.text)
        XCTAssertFalse(a.amount?.hasPrefix("$") == true && a.band == .sure, "an invented $ must not be sure")
    }

    func testUnnamedSignIsNotSure() {
        let a = analyze(["Harbour Cafe", "Receipt", "Date: 19/11/2026", "Total ¤9,081.97"], screenshot: false)
        XCTAssertEqual(a.kind, .receipt)
        XCTAssertTrue(a.doubts.contains("Currency unclear"), "\(a.doubts)")
        XCTAssertNotEqual(a.band, .sure)
    }

    func testWordBeforeAmountIsNotASign() {
        XCTAssertEqual(Parse.readAmount("TOTAL 295,406.00"), Parse.ReadAmount(glyph: "", number: "295,406.00"))
        XCTAssertEqual(Parse.readAmount("Totalマ1,69,956.95"), Parse.ReadAmount(glyph: "マ", number: "1,69,956.95"))
        XCTAssertEqual(Parse.replacingTrailingAmount(in: "Fare total 71,36,243.65", with: "₹1,36,243.65"), "Fare total ₹1,36,243.65")
    }

    func testLakhGroupingIsRupees() {
        XCTAssertEqual(Parse.amount(in: "Total € 1,07,597.05")?.display, "₹1,07,597.05")
        XCTAssertEqual(Parse.amount(in: "Total $2,18,743.00")?.display, "₹2,18,743")
        XCTAssertEqual(Parse.amount(in: "Total 2 1,69,956.95", defaultSymbol: "$")?.display, "₹1,69,956.95")
        XCTAssertEqual(Parse.amount(in: "Total $218,743.00")?.display, "$218,743")
        XCTAssertEqual(Parse.amount(in: "Summe 1.234,56 €")?.display, "€1,234.56")
    }

    // MARK: Dates

    func testDayFirstSlashDates() {
        let f = { (s: String) in Parse.dates(in: s).first.map { Format.date($0.0) } }
        XCTAssertEqual(f("Invoice date 25/02/2026"), "2026-02-25")
        XCTAssertEqual(f("Date 19/11/2025"), "2025-11-19")
        XCTAssertEqual(f("12 Nov 2026, 3:42 pm"), "2026-11-12")
        XCTAssertEqual(f("Nov 12, 2026 at 3:42 PM"), "2026-11-12")
        XCTAssertEqual(f("23/09/2026, 10:42"), "2026-09-23")
    }

    // MARK: Payment screenshots

    func analyze(_ lines: [String], screenshot: Bool = true) -> Analysis {
        var x = Extraction(url: URL(fileURLWithPath: "/tmp/IMG_2041.PNG"))
        x.isScreenCapture = screenshot
        x.pixelSize = CGSize(width: 1179, height: 2556)
        x.lines = lines.enumerated().map { i, t in TextLine(text: t, box: CGRect(x: 0.1, y: 0.05 + Double(i) * 0.05, width: 0.6, height: 0.03), page: 0) }
        return Analyzer.analyze(x)
    }

    func testPaidToIsTheSender() {
        let a = analyze(["Payment successful", "Paid to DAILY BASKET", "₹72,578.00", "12 Nov 2026, 3:42 pm", "UPI transaction ID 6312 0045 1187"])
        XCTAssertEqual(a.kind, .receipt)
        XCTAssertEqual(a.who, "Daily Basket")
        XCTAssertEqual(a.amount, "₹72,578")
        XCTAssertEqual(a.date.map { Format.date($0) }, "2026-11-12")
    }

    func testBareToUnderAPaymentStatus() {
        let a = analyze(["9:41", "Payment successful", "To", "Harbour Cafe", "$18.40", "Transaction ID 88213", "Done"])
        XCTAssertEqual(a.kind, .receipt)
        XCTAssertEqual(a.who, "Harbour Cafe")
        XCTAssertEqual(a.amount, "$18.40")
    }

    func testSentToAndReceivedFrom() {
        XCTAssertEqual(analyze(["Money sent", "Sent to Kestrel Books", "£42.00", "Receipt"]).who, "Kestrel Books")
        XCTAssertEqual(analyze(["Payment received", "Received from Juniper Market", "€12,50", "Transaction ID 1182", "Receipt"]).who, "Juniper Market")
    }

    func testHindiPayee() {
        let a = analyze(["भुगतान सफल", "डेली बास्केट को भुगतान किया", "₹500", "UPI Ref 6312004511"])
        XCTAssertEqual(a.kind, .receipt)
        XCTAssertEqual(a.who, "डेली बास्केट")
    }

    func testOwnerIsNeverThePayee() {
        let saved = Analyzer.ownerTokens
        Analyzer.ownerTokens = ["aarav", "mehta"]
        defer { Analyzer.ownerTokens = saved }
        let a = analyze(["Payment successful", "Received from Aarav Mehta", "₹500.00", "UPI transaction ID 6312", "Receipt"])
        XCTAssertNotEqual(a.who, "Aarav Mehta")
    }

    func testToInALetterIsNotAPayee() {
        // No payment status: a bare "To" is an address line.
        XCTAssertNil(Analyzer.payee(in: ["To Whom It May Concern", "Receipt", "Total $18.40"].map { TextLine(text: $0, box: .zero, page: 0) }))
    }
}
