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
        // A payment-app screenshot: the payee is the sender.
        Case(file: "IMG_2041.PNG", lines: [
            L("Payment successful", 44, bold: true, y: 120), L("Paid to Harbour Cafe", 34, y: 220), L("$18.40", 70, bold: true, y: 320),
            L("12 Nov 2026, 3:42 pm", 28, y: 460), L("Transaction ID 88213004", 28, y: 520),
        ], name: "Harbour Cafe Receipt 2026-11-12 $18.40.PNG", category: "Finance", image: true),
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

    /// Five documents per language (es, de, fr, ja, hi, mr), each its own folder. Names stay language-neutral.
    static let languageCases: [String: [Case]] = [
        "es": [
            Case(file: "factura.pdf", lines: [L("Soluciones Nube S.L.", 20, bold: true, y: 50), L("FACTURA", 28, bold: true, y: 76),
                L("Número de factura: F-2026-0412", 10, y: 100), L("Fecha de factura: 5 de noviembre de 2026", 10, y: 116),
                L("Servicio de alojamiento", 11, y: 200), L("1.020,30 €", 11, x: 420, y: 200), L("Total a pagar   1.234,56 €", 12, bold: true, y: 260)],
                name: "Soluciones Nube Invoice 2026-11-05 €1,234.56.pdf", category: "Finance", image: false),
            Case(file: "recibo.pdf", lines: [L("Supermercado Sol", 20, bold: true, y: 50), L("RECIBO", 16, y: 80), L("Fecha: 12 de noviembre de 2026", 10, y: 110),
                L("Pan integral   2,10 €", 11, y: 150), L("Total   23,40 €", 12, bold: true, y: 200), L("Gracias por su compra", 10, y: 240)],
                name: "Supermercado Sol Receipt 2026-11-12 €23.40.pdf", category: "Finance", image: false),
            Case(file: "extracto.pdf", lines: [L("Banco Meridiano", 20, bold: true, y: 50), L("Extracto de cuenta", 14, y: 80), L("Fecha: 1 de noviembre de 2026", 10, y: 110),
                L("Saldo inicial   2.410,22 €", 11, y: 150), L("Saldo final   1.118,90 €", 11, y: 170)],
                name: "Banco Meridiano Statement 2026-11.pdf", category: "Finance", image: false),
            Case(file: "nomina.pdf", lines: [L("Talleres Brisa S.L.", 20, bold: true, y: 50), L("NÓMINA", 16, y: 80), L("Fecha de pago: 31 de octubre de 2026", 10, y: 110),
                L("Salario bruto   2.800,00 €", 11, y: 150), L("Salario neto   2.150,00 €", 12, bold: true, y: 180)],
                name: "Talleres Brisa Payslip 2026-10 €2,150.pdf", category: "Finance", image: false),
            Case(file: "reserva.pdf", lines: [L("Hotel Alameda Sevilla", 20, bold: true, y: 50), L("Confirmación de reserva", 14, y: 80),
                L("Entrada: 18 de diciembre de 2026", 11, y: 110), L("Salida: 21 de diciembre de 2026", 11, y: 128), L("Total   480,00 €", 12, bold: true, y: 170)],
                name: "Hotel Alameda Sevilla Booking 2026-12-18 €480.pdf", category: "Travel", image: false),
        ],
        "de": [
            Case(file: "rechnung.pdf", lines: [L("Wolkenwerk GmbH", 20, bold: true, y: 50), L("RECHNUNG", 28, bold: true, y: 76),
                L("Rechnungsnummer: RE-2026-118", 10, y: 100), L("Rechnungsdatum: 05.11.2026", 10, y: 116), L("Gesamtbetrag   1.234,56 €", 12, bold: true, y: 220)],
                name: "Wolkenwerk Invoice 2026-11-05 €1,234.56.pdf", category: "Finance", image: false),
            Case(file: "kassenbon.pdf", lines: [L("Bäckerei Sonnenschein", 20, bold: true, y: 50), L("Kassenbon", 16, y: 80), L("Datum: 12.11.2026", 10, y: 110),
                L("Brezel   1,20 €", 11, y: 150), L("Summe   8,40 €", 12, bold: true, y: 190), L("Vielen Dank für Ihren Einkauf", 10, y: 230)],
                name: "Bäckerei Sonnenschein Receipt 2026-11-12 €8.40.pdf", category: "Finance", image: false),
            Case(file: "strom.pdf", lines: [L("Stadtwerke Lindenau", 20, bold: true, y: 50), L("Stromrechnung", 16, y: 80), L("Rechnungsdatum: 3. November 2026", 10, y: 110),
                L("Verbrauch: 312 kWh", 11, y: 150), L("Zu zahlen   84,20 €", 12, bold: true, y: 190)],
                name: "Stadtwerke Lindenau Bill 2026-11-03 €84.20.pdf", category: "Finance", image: false),
            Case(file: "gehalt.pdf", lines: [L("Nordlicht Software GmbH", 20, bold: true, y: 50), L("Gehaltsabrechnung", 16, y: 80), L("Auszahlungsdatum: 30.10.2026", 10, y: 110),
                L("Bruttolohn   4.900,00 €", 11, y: 150), L("Auszahlungsbetrag   3.215,40 €", 12, bold: true, y: 190)],
                name: "Nordlicht Software Payslip 2026-10 €3,215.40.pdf", category: "Finance", image: false),
            Case(file: "bordkarte.pdf", lines: [L("Alpenflug", 22, bold: true, y: 50), L("BORDKARTE", 16, y: 80), L("FRA → MUC", 20, bold: true, y: 110),
                L("Datum: 21.11.2026", 11, y: 150), L("Sitz 14C   Gate B7", 11, y: 170)],
                name: "Alpenflug Boarding Pass FRA-MUC 2026-11-21.pdf", category: "Travel", image: false),
        ],
        "fr": [
            Case(file: "facture.pdf", lines: [L("Nuagerie SARL", 20, bold: true, y: 50), L("FACTURE", 28, bold: true, y: 76),
                L("Numéro de facture : F-2026-77", 10, y: 100), L("Date de facture : 5 novembre 2026", 10, y: 116), L("Total TTC   1 234,56 €", 12, bold: true, y: 220)],
                name: "Nuagerie Invoice 2026-11-05 €1,234.56.pdf", category: "Finance", image: false),
            Case(file: "ticket.pdf", lines: [L("Boulangerie Lumière", 20, bold: true, y: 50), L("Ticket de caisse", 16, y: 80), L("Date : 12 novembre 2026", 10, y: 110),
                L("Baguette   1,30 €", 11, y: 150), L("Total   9,80 €", 12, bold: true, y: 190), L("Merci de votre visite", 10, y: 230)],
                name: "Boulangerie Lumière Receipt 2026-11-12 €9.80.pdf", category: "Finance", image: false),
            Case(file: "releve.pdf", lines: [L("Banque Azur", 20, bold: true, y: 50), L("Relevé de compte", 14, y: 80), L("Date : 1 novembre 2026", 10, y: 110),
                L("Solde initial   2 410,22 €", 11, y: 150), L("Solde final   1 118,90 €", 11, y: 170)],
                name: "Banque Azur Statement 2026-11.pdf", category: "Finance", image: false),
            Case(file: "paie.pdf", lines: [L("Atelier Garance SAS", 20, bold: true, y: 50), L("Bulletin de paie", 16, y: 80), L("Date de paiement : 31 octobre 2026", 10, y: 110),
                L("Salaire brut   3 100,00 €", 11, y: 150), L("Net à payer   2 480,00 €", 12, bold: true, y: 190)],
                name: "Atelier Garance Payslip 2026-10 €2,480.pdf", category: "Finance", image: false),
            Case(file: "billet.pdf", lines: [L("Rail Azur", 22, bold: true, y: 50), L("Carte d'embarquement", 16, y: 80), L("Paris to Lyon", 18, bold: true, y: 110),
                L("Date : 21 novembre 2026", 11, y: 150), L("Voiture 7   Place 42", 11, y: 170)],
                name: "Rail Azur Boarding Pass Paris to Lyon 2026-11-21.pdf", category: "Travel", image: false),
        ],
        "ja": [
            Case(file: "seikyu.pdf", lines: [L("株式会社さくら商事", 20, bold: true, y: 50), L("請求書", 28, bold: true, y: 76),
                L("請求番号: INV-2026-311", 10, y: 100), L("発行日: 2026年11月5日", 10, y: 116), L("ご請求金額   ¥128,000", 12, bold: true, y: 220)],
                name: "株式会社さくら商事 Invoice 2026-11-05 ¥128,000.pdf", category: "Finance", image: false),
            Case(file: "ryoshu.pdf", lines: [L("カフェ・モモ", 20, bold: true, y: 50), L("領収書", 16, y: 80), L("2026年11月12日", 10, y: 110),
                L("ブレンドコーヒー   ¥480", 11, y: 150), L("合計   ¥1,480", 12, bold: true, y: 190)],
                name: "カフェ・モモ Receipt 2026-11-12 ¥1,480.pdf", category: "Finance", image: false),
            Case(file: "denki.pdf", lines: [L("東都電力株式会社", 20, bold: true, y: 50), L("電気料金のお知らせ", 16, y: 80), L("ご使用量 312kWh", 10, y: 110),
                L("請求日: 令和8年11月3日", 10, y: 130), L("ご請求金額   8,420円", 12, bold: true, y: 180)],
                name: "東都電力株式会社 Bill 2026-11-03 ¥8,420.pdf", category: "Finance", image: false),
            Case(file: "kyuyo.pdf", lines: [L("株式会社ひかりソフト", 20, bold: true, y: 50), L("給与明細書", 16, y: 80), L("支給日: 2026年10月25日", 10, y: 110),
                L("総支給額   ¥420,000", 11, y: 150), L("差引支給額   ¥312,400", 12, bold: true, y: 190)],
                name: "株式会社ひかりソフト Payslip 2026-10 ¥312,400.pdf", category: "Finance", image: false),
            Case(file: "tojo.pdf", lines: [L("サクラ航空", 22, bold: true, y: 50), L("搭乗券", 16, y: 80), L("HND → KIX", 20, bold: true, y: 110),
                L("搭乗日: 2026年11月20日", 11, y: 150), L("座席 14C", 11, y: 170)],
                name: "サクラ航空 Boarding Pass HND-KIX 2026-11-20.pdf", category: "Travel", image: false),
        ],
        "hi": [
            Case(file: "bijak.pdf", lines: [L("शर्मा इलेक्ट्रिकल्स", 20, bold: true, y: 50), L("कर बीजक", 24, bold: true, y: 76),
                L("बीजक क्रमांक: SE-2026-77", 10, y: 100), L("दिनांक: 05 नवंबर 2026", 10, y: 116), L("कुल देय राशि   ₹12,450.00", 12, bold: true, y: 220)],
                name: "शर्मा इलेक्ट्रिकल्स Invoice 2026-11-05 ₹12,450.pdf", category: "Finance", image: false),
            Case(file: "rasid.pdf", lines: [L("गुप्ता किराना स्टोर", 20, bold: true, y: 50), L("रसीद", 16, y: 80), L("दिनांक: १२ नवंबर २०२६", 10, y: 110),
                L("कुल राशि   ₹१,४८६.००", 12, bold: true, y: 180), L("धन्यवाद", 10, y: 220)],
                name: "गुप्ता किराना स्टोर Receipt 2026-11-12 ₹1,486.pdf", category: "Finance", image: false),
            Case(file: "bijli.pdf", lines: [L("दक्षिण बिजली वितरण निगम", 20, bold: true, y: 50), L("बिजली बिल", 16, y: 80), L("उपभोक्ता संख्या: 4410229108", 10, y: 110),
                L("बिल दिनांक: 04 नवंबर 2026", 10, y: 130), L("कुल देय राशि   ₹2,304.00", 12, bold: true, y: 180)],
                name: "दक्षिण बिजली वितरण निगम Bill 2026-11-04 ₹2,304.pdf", category: "Finance", image: false),
            Case(file: "vetan.pdf", lines: [L("Lumen Studio LLP", 20, bold: true, y: 50), L("वेतन पर्ची", 16, y: 80), L("दिनांक: 31 अक्टूबर 2026", 10, y: 110),
                L("मूल वेतन   ₹1,20,000.00", 11, y: 150), L("शुद्ध वेतन   ₹1,05,600.00", 12, bold: true, y: 190)],
                name: "Lumen Studio Payslip 2026-10 ₹1,05,600.pdf", category: "Finance", image: false),
            Case(file: "khata.pdf", lines: [L("भारतीय सहकारी बैंक", 20, bold: true, y: 50), L("खाता विवरण", 16, y: 80), L("दिनांक: 01 नवंबर 2026", 10, y: 110),
                L("प्रारंभिक शेष   ₹82,410.22", 11, y: 150), L("अंतिम शेष   ₹64,118.90", 11, y: 170)],
                name: "भारतीय सहकारी बैंक Statement 2026-11.pdf", category: "Finance", image: false),
        ],
        "mr": [
            Case(file: "veej.pdf", lines: [L("सह्याद्री वीज वितरण", 20, bold: true, y: 50), L("वीज देयक", 16, y: 80), L("ग्राहक क्रमांक: 1700112233", 10, y: 110),
                L("दिनांक: ०४ नोव्हेंबर २०२६", 10, y: 130), L("एकूण देय रक्कम   रु. २,३०४.००", 12, bold: true, y: 180)],
                name: "सह्याद्री वीज वितरण Bill 2026-11-04 ₹2,304.pdf", category: "Finance", image: false),
            Case(file: "pavti.pdf", lines: [L("पाटील किराणा भांडार", 20, bold: true, y: 50), L("पावती", 16, y: 80), L("दिनांक: 12 नोव्हेंबर 2026", 10, y: 110),
                L("एकूण रक्कम   ₹486.00", 12, bold: true, y: 170), L("धन्यवाद", 10, y: 210)],
                name: "पाटील किराणा भांडार Receipt 2026-11-12 ₹486.pdf", category: "Finance", image: false),
            Case(file: "bijak-mr.pdf", lines: [L("देशमुख ट्रेडर्स", 20, bold: true, y: 50), L("कर बीजक", 24, bold: true, y: 76),
                L("बीजक क्रमांक: DT-2026-19", 10, y: 100), L("दिनांक: 05 नोव्हेंबर 2026", 10, y: 116), L("एकूण देय रक्कम   ₹8,250.00", 12, bold: true, y: 220)],
                name: "देशमुख ट्रेडर्स Invoice 2026-11-05 ₹8,250.pdf", category: "Finance", image: false),
            Case(file: "pagar.pdf", lines: [L("Orbit Analytics Pvt. Ltd.", 20, bold: true, y: 50), L("पगार पावती", 16, y: 80), L("दिनांक: 31 ऑक्टोबर 2026", 10, y: 110),
                L("मूळ वेतन   ₹80,000.00", 11, y: 150), L("निव्वळ वेतन   ₹64,000.00", 12, bold: true, y: 190)],
                name: "Orbit Analytics Payslip 2026-10 ₹64,000.pdf", category: "Finance", image: false),
            Case(file: "utara.pdf", lines: [L("सह्याद्री सहकारी बँक", 20, bold: true, y: 50), L("खाते उतारा", 16, y: 80), L("दिनांक: 01 नोव्हेंबर 2026", 10, y: 110),
                L("सुरुवातीची शिल्लक   ₹82,410.22", 11, y: 150), L("अखेरची शिल्लक   ₹64,118.90", 11, y: 170)],
                name: "सह्याद्री सहकारी बँक Statement 2026-11.pdf", category: "Finance", image: false),
        ],
    ]

    func testLanguages() async throws {
        let sb = try Sandbox("acc-lang")
        var misses: [String] = []
        for (lang, cases) in Self.languageCases.sorted(by: { $0.key < $1.key }) {
            XCTAssertEqual(cases.count, 5, lang)
            let dir = try sb.folder(lang)
            for c in cases { _ = try Samples.pdf(dir.appendingPathComponent(c.file), c.lines) }
            let ps = await Scanner.scan([dir], settings: Settings())
            for c in cases {
                guard let p = ps.first(where: { $0.originalName == c.file }) else { misses.append("\(lang)/\(c.file): missing"); continue }
                if let want = c.name, p.newName.precomposedStringWithCanonicalMapping != want.precomposedStringWithCanonicalMapping {
                    misses.append("\(lang)/\(c.file): got \"\(p.newName)\" want \"\(want)\" [\(p.analysis.kind)]")
                }
                if p.category != c.category { misses.append("\(lang)/\(c.file): category \(p.category) want \(c.category)") }
            }
        }
        XCTAssertTrue(misses.isEmpty, "\n" + misses.joined(separator: "\n"))
    }

    func testLocalizedFormats() {
        XCTAssertEqual(Parse.amount(in: "Gesamtbetrag 1.234,56 €")?.display, "€1,234.56")
        XCTAssertEqual(Parse.amount(in: "€ 1.234,56")?.number, 1234.56)
        XCTAssertEqual(Parse.amount(in: "Total TTC 1 234,56 €")?.number, 1234.56)
        XCTAssertEqual(Parse.amount(in: "ご請求金額 8,420円")?.display, "¥8,420")
        XCTAssertEqual(Parse.amount(in: "कुल ₹१,४८६.००")?.display, "₹1,486")
        XCTAssertEqual(Parse.amount(in: "रु. २,३०४")?.display, "₹2,304")
        XCTAssertEqual(Parse.amount(in: "Amount 1,250.00 EUR")?.display, "€1,250", "English formats unchanged")
        let d = { (s: String) in Parse.dates(in: s).first.map { Format.date($0.0) } }
        XCTAssertEqual(d("5. November 2026"), "2026-11-05")
        XCTAssertEqual(d("Fecha: 5 de noviembre de 2026"), "2026-11-05")
        XCTAssertEqual(d("le 1er décembre 2026"), "2026-12-01")
        XCTAssertEqual(d("05.11.2026"), "2026-11-05")
        XCTAssertEqual(d("令和8年11月3日"), "2026-11-03")
        XCTAssertEqual(d("2026年11月5日"), "2026-11-05")
        XCTAssertEqual(d("दिनांक: १२ नवंबर २०२६"), "2026-11-12")
        XCTAssertEqual(d("०४ नोव्हेंबर २०२६"), "2026-11-04")
        XCTAssertEqual(d("Issued 02 Oct 2026"), "2026-10-02")
        XCTAssertFalse(Lexicon.ocrLanguages().isEmpty, "OCR languages come from Vision at run time")
    }
}
