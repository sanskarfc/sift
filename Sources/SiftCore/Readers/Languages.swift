import Foundation
import Vision

/// Words and formats for documents in Spanish, German, French, Japanese, Hindi and Marathi.
/// Names stay language-neutral (ISO dates, English kind words); only the reading is localized.
public enum Lexicon {
    public static let languages = ["en", "es", "de", "fr", "ja", "hi", "mr"]

    /// Kind phrases per language (lowercase; Japanese and Devanagari as written).
    static let kindPhrases: [DocKind: [String]] = [
        .invoice: ["factura", "número de factura", "fecha de factura", "rechnung", "rechnungsnummer", "rechnungsdatum", "facture", "numéro de facture",
                   "date de facture", "請求書", "ご請求書", "請求番号", "चालान", "बीजक", "कर बीजक", "इनवॉइस", "बीजक क्रमांक", "कर बीजक क्रमांक"],
        .receipt: ["recibo", "ticket de compra", "gracias por su compra", "quittung", "kassenbon", "kassenbeleg", "vielen dank für ihren einkauf",
                   "reçu", "ticket de caisse", "merci de votre visite", "領収書", "レシート", "お買上げ", "रसीद", "पावती", "धन्यवाद"],
        .bill: ["factura de luz", "consumo", "stromrechnung", "verbrauch", "facture d'électricité", "consommation", "電気料金", "ご使用量",
                "बिजली बिल", "बिल राशि", "उपभोक्ता संख्या", "वीज बिल", "वीज देयक", "ग्राहक क्रमांक"],
        .statement: ["extracto", "estado de cuenta", "saldo inicial", "saldo final", "kontoauszug", "anfangssaldo", "endsaldo", "relevé de compte",
                     "solde initial", "solde final", "取引明細", "お取引明細", "残高", "खाता विवरण", "प्रारंभिक शेष", "खाते उतारा"],
        .payslip: ["nómina", "salario neto", "gehaltsabrechnung", "lohnabrechnung", "nettolohn", "auszahlungsbetrag", "bulletin de paie", "fiche de paie",
                   "net à payer", "給与明細", "差引支給額", "वेतन पर्ची", "शुद्ध वेतन", "पगार पावती", "निव्वळ वेतन", "पगार पत्रक"],
        .boardingPass: ["tarjeta de embarque", "bordkarte", "carte d'embarquement", "搭乗券", "बोर्डिंग पास"],
        .booking: ["confirmación de reserva", "reserva", "buchungsbestätigung", "buchung", "confirmation de réservation", "réservation",
                   "予約確認", "ご予約", "बुकिंग पुष्टि", "आरक्षण"],
        .contract: ["contrato", "las partes", "vertrag", "die parteien", "contrat", "les parties", "契約書", "अनुबंध", "करार"],
        .ticket: ["entrada", "billete", "eintrittskarte", "fahrkarte", "billet", "チケット", "टिकट", "तिकीट"],
    ]

    /// Heading words that name a kind outright (scored like "INVOICE" at the top).
    static let titleWords: [DocKind: [String]] = [
        .invoice: ["factura", "rechnung", "facture", "請求書", "ご請求書", "चालान", "बीजक", "कर बीजक", "इनवॉइस"],
        .receipt: ["recibo", "quittung", "kassenbon", "reçu", "ticket de caisse", "領収書", "レシート", "रसीद", "पावती"],
        .bill: ["stromrechnung", "factura de luz", "facture d'électricité", "電気料金のお知らせ", "बिजली बिल", "वीज बिल", "वीज देयक"],
        .statement: ["kontoauszug", "extracto", "estado de cuenta", "relevé de compte", "取引明細書", "खाता विवरण", "खाते उतारा"],
        .payslip: ["nómina", "gehaltsabrechnung", "lohnabrechnung", "bulletin de paie", "fiche de paie", "給与明細書", "給与明細", "वेतन पर्ची", "पगार पावती", "पगार पत्रक"],
        .boardingPass: ["tarjeta de embarque", "bordkarte", "carte d'embarquement", "搭乗券", "बोर्डिंग पास"],
        .contract: ["contrato", "vertrag", "contrat", "契約書", "अनुबंध", "करार"],
    ]

    /// Labels next to the total, with the same weights as English ones.
    static let totalLabels: [(String, Double)] = [
        ("total a pagar", 10), ("importe total", 9), ("gesamtbetrag", 10), ("rechnungsbetrag", 9.5), ("zu zahlen", 8.5), ("summe", 7.5), ("gesamt", 7),
        ("montant total", 9), ("total ttc", 10), ("net à payer", 9), ("ご請求金額", 10), ("お支払金額", 9.5), ("合計金額", 9.5), ("差引支給額", 9),
        ("合計", 7.5), ("कुल देय राशि", 10), ("कुल राशि", 9), ("शुद्ध वेतन", 9), ("कुल", 7), ("एकूण देय रक्कम", 10), ("एकूण रक्कम", 9),
        ("निव्वळ वेतन", 9), ("देय रक्कम", 8), ("एकूण", 7), ("salario neto", 9), ("nettolohn", 9), ("auszahlungsbetrag", 9.5),
    ]

    static let dateLabels: [(String, Double)] = [
        ("fecha de factura", 6), ("fecha de emisión", 6), ("rechnungsdatum", 6), ("ausstellungsdatum", 6), ("date de facture", 6), ("date d'émission", 6),
        ("発行日", 6), ("請求日", 6), ("ご利用日", 5), ("चालान दिनांक", 6), ("बीजक दिनांक", 6), ("दिनांक", 4), ("तारीख", 4), ("fecha", 4), ("datum", 4),
        ("vencimiento", -2), ("fällig", -2), ("échéance", -2), ("支払期限", -2), ("देय तिथि", -2), ("अंतिम तिथि", -2),
    ]

    /// Labels and kind words that are never the sender.
    static var notWho: [String] {
        let labels = totalLabels.map(\.0) + dateLabels.map(\.0) + ["cliente", "kunde", "client", "facturar a", "rechnungsempfänger", "factureé à", "お客様", "ग्राहक", "प्रति", "fecha", "datum", "date"]
        return Array(Set(kindPhrases.values.joined() + labels))
    }

    // MARK: Dates

    static let months: [String: Int] = {
        var m: [String: Int] = [:]
        let lists: [[String]] = [
            ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"],
            ["januar", "februar", "märz", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "dezember"],
            ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"],
            ["जनवरी", "फ़रवरी", "मार्च", "अप्रैल", "मई", "जून", "जुलाई", "अगस्त", "सितंबर", "अक्टूबर", "नवंबर", "दिसंबर"],
            ["जानेवारी", "फेब्रुवारी", "मार्च", "एप्रिल", "मे", "जून", "जुलै", "ऑगस्ट", "सप्टेंबर", "ऑक्टोबर", "नोव्हेंबर", "डिसेंबर"],
        ]
        for l in lists { for (i, n) in l.enumerated() { m[n] = i + 1 } }
        for (k, v) in ["फरवरी": 2, "सितम्बर": 9, "अक्तूबर": 10, "नवम्बर": 11, "दिसम्बर": 12, "jänner": 1, "sept": 9, "févr": 2, "déc": 12, "dic": 12, "okt": 10, "dez": 12] { m[k] = v }
        return m
    }()

    static let monthPattern = months.keys.sorted { $0.count > $1.count }.map(NSRegularExpression.escapedPattern).joined(separator: "|")

    /// "5 de noviembre de 2026", "5. November 2026", "5 novembre 2026", "5 नवंबर 2026".
    static let wordDate = try! NSRegularExpression(pattern: #"(?i)(?<![\p{L}\d])(\d{1,2})(?:\.|er)?\s*(?:de\s+)?("# + monthPattern + #")\.?,?\s*(?:de\s+)?((?:19|20)\d{2})(?!\d)"#)
    /// "2026年11月5日" and Japanese eras ("令和8年11月5日").
    static let jaDate = try! NSRegularExpression(pattern: #"(令和|平成)?\s*(\d{1,4}|元)\s*年\s*(\d{1,2})\s*月\s*(\d{1,2})\s*日"#)
    /// "05.11.2026" (day first, as in German and French).
    static let dottedDate = try! NSRegularExpression(pattern: #"(?<![\d.])(\d{1,2})\.(\d{1,2})\.((?:19|20)\d{2})(?![\d.])"#)

    static func dates(in s: String) -> [(Date, String)] {
        let ns = s as NSString
        let all = NSRange(location: 0, length: ns.length)
        var out: [(Date, String)] = []
        let cal = Calendar(identifier: .gregorian)
        func add(_ y: Int?, _ m: Int?, _ d: Int?, _ r: NSRange) {
            guard let y, let m, let d, (1...12).contains(m), (1...31).contains(d), let date = cal.date(from: DateComponents(year: y, month: m, day: d)) else { return }
            out.append((date, ns.substring(with: r)))
        }
        for m in wordDate.matches(in: s, range: all) {
            add(Int(ns.substring(with: m.range(at: 3))), months[ns.substring(with: m.range(at: 2)).lowercased()], Int(ns.substring(with: m.range(at: 1))), m.range)
        }
        for m in jaDate.matches(in: s, range: all) {
            let yText = ns.substring(with: m.range(at: 2))
            var y = yText == "元" ? 1 : Int(yText)
            if m.range(at: 1).location != NSNotFound, let n = y { y = (ns.substring(with: m.range(at: 1)) == "令和" ? 2018 : 1988) + n }
            add(y, Int(ns.substring(with: m.range(at: 3))), Int(ns.substring(with: m.range(at: 4))), m.range)
        }
        for m in dottedDate.matches(in: s, range: all) {
            add(Int(ns.substring(with: m.range(at: 3))), Int(ns.substring(with: m.range(at: 2))), Int(ns.substring(with: m.range(at: 1))), m.range)
        }
        return out
    }

    // MARK: Numbers

    /// Devanagari and full-width digits to ASCII; ￥ to ¥; 円 and रु./रू. to a currency sign.
    public static func normalize(_ s: String) -> String {
        guard s.unicodeScalars.contains(where: { $0.value > 0x7F }) else { return s }
        var out = String.UnicodeScalarView()
        for u in s.unicodeScalars {
            switch u.value {
            case 0x0966...0x096F: out.append(UnicodeScalar(u.value - 0x0966 + 0x30)!)
            case 0xFF10...0xFF19: out.append(UnicodeScalar(u.value - 0xFF10 + 0x30)!)
            case 0xFFE5: out.append("¥")
            case 0x00A0, 0x202F: out.append(" ")
            default: out.append(u)
            }
        }
        var t = String(out)
        if t.contains("円"), let r = t.range(of: #"(\d[\d,]*)\s*円"#, options: .regularExpression) {
            t.replaceSubrange(r, with: "¥" + t[r].replacingOccurrences(of: "円", with: "").trimmingCharacters(in: .whitespaces))
        }
        for rs in ["रु.", "रू.", "रु", "रू", "₨"] where t.contains(rs) { t = t.replacingOccurrences(of: rs, with: "Rs.") }
        return t
    }

    /// "1.234,56 €", "€ 1.234,56", "1 234,56 €", "12,50 EUR": comma decimals.
    static let euroAmount = try! NSRegularExpression(pattern: #"(?i)(?:(€|EUR)\s?(\d{1,3}(?:[. ]\d{3})*,\d{2})(?![\d,]))|(?:(?<![\d.,])(\d{1,3}(?:[. ]\d{3})*,\d{2})\s?(€|EUR))"#)
    static let euroBare = try! NSRegularExpression(pattern: #"(?<![\d.,])(\d{1,3}(?:[. ]\d{3})+,\d{2}|\d+,\d{2})(?![\d,])"#)

    static func euroNumber(_ s: String) -> Double? {
        Double(s.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: " ", with: "").replacingOccurrences(of: ",", with: "."))
    }

    // MARK: OCR languages

    /// Languages Vision can read on this Mac, asked at run time so a macOS that adds Devanagari is picked up with no release.
    public static func ocrLanguages() -> [String] {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        return (try? req.supportedRecognitionLanguages()) ?? []
    }

    /// Hindi or Marathi OCR is available.
    public static var hasDevanagariOCR: Bool { ocrLanguages().contains { $0.hasPrefix("hi") || $0.hasPrefix("mr") } }
}
