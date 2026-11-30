import Foundation

/// Financial years: India and the UK start in April, Australia in July, the US in January.
public enum FinancialYear {
    /// Month (1–12) a financial year starts in for a region code ("IN", "US").
    public static func defaultStart(region: String? = Locale.current.region?.identifier) -> Int {
        switch region?.uppercased() {
        case "IN", "GB", "NZ", "JP", "CA_QC": 4
        case "AU", "PK", "EG", "BD": 7
        default: 1
        }
    }

    /// The calendar year a date's financial year starts in.
    public static func startYear(for date: Date, startMonth: Int) -> Int {
        let c = Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "UTC")!, from: date.addingTimeInterval(12 * 3600))
        let y = c.year ?? 2000, m = c.month ?? 1
        return startMonth <= 1 || m >= startMonth ? y : y - 1
    }

    /// "FY 2025-26" (April or July start) or "FY 2025" (January start).
    public static func label(startYear y: Int, startMonth: Int) -> String {
        startMonth <= 1 ? "FY \(y)" : String(format: "FY %d-%02d", y, (y + 1) % 100)
    }

    public static func label(for date: Date, startMonth: Int) -> String { label(startYear: startYear(for: date, startMonth: startMonth), startMonth: startMonth) }

    static let fyRegex = try! NSRegularExpression(pattern: #"(?i)\b(?:f\.?\s?y\.?|financial year|fiscal year|previous year|वित्तीय वर्ष|वित्त वर्ष|आर्थिक वर्ष)\s*:?\s*((?:19|20)\d{2})\s*[-–/]\s*(\d{2,4})\b"#)
    static let ayRegex = try! NSRegularExpression(pattern: #"(?i)\b(?:a\.?\s?y\.?|assessment year|निर्धारण वर्ष|कर निर्धारण वर्ष)\s*:?\s*((?:19|20)\d{2})\s*[-–/]\s*(\d{2,4})\b"#)

    /// A financial year printed on the page: "FY 2025-26", "Assessment Year 2026-27" (→ FY 2025-26). Returns its start year.
    public static func explicit(in text: String) -> Int? {
        let ns = text as NSString
        let r = NSRange(location: 0, length: ns.length)
        if let m = fyRegex.firstMatch(in: text, range: r), let y = Int(ns.substring(with: m.range(at: 1))) { return y }
        if let m = ayRegex.firstMatch(in: text, range: r), let y = Int(ns.substring(with: m.range(at: 1))) { return y - 1 }
        return nil
    }

    /// Which start month a document follows: its own country's when it says (₹/assessment year → April, IRS → January),
    /// otherwise the user's setting.
    public static func startMonth(forDocument text: String, fallback: Int) -> Int {
        let t = text.lowercased()
        if t.contains("assessment year") || t.contains("form 16") || t.contains("income tax department") || t.contains("₹") || t.contains("hmrc") || t.contains("p60") { return 4 }
        if t.contains("internal revenue service") || t.contains("form 1040") || t.contains("form w-2") || t.contains("1099") { return 1 }
        if t.contains("australian taxation office") || t.contains("ato ") { return 7 }
        return fallback
    }
}
