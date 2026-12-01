import Foundation

public struct Money: Hashable, Sendable {
    public var number: Double
    public var display: String
}

public enum Parse {
    static let symbols: [String: String] = ["$": "$", "€": "€", "£": "£", "₹": "₹", "¥": "¥", "usd": "$", "eur": "€", "gbp": "£", "inr": "₹", "rs": "₹", "rs.": "₹", "jpy": "¥", "aud": "A$", "cad": "C$", "sgd": "S$", "aed": "AED "]

    static let moneyRegex = try! NSRegularExpression(pattern:
        #"(?i)(?:(US\$|A\$|C\$|S\$|[$€£₹¥]|USD|EUR|GBP|INR|JPY|AUD|CAD|SGD|AED|Rs\.?)\s?(-?(?:\d{1,3}(?:,\d{2,3})+|\d+)(?:\.\d{1,2})?))|(?:(-?\d{1,3}(?:,\d{3})*(?:\.\d{2})|\d+\.\d{2})\s?(USD|EUR|GBP|INR|JPY|AUD|CAD|SGD|AED)\b)"#)

    static let bareRegex = try! NSRegularExpression(pattern: #"(?<![\d.,%])(\d{1,3}(?:,\d{2,3})+(?:\.\d{2})?|\d+\.\d{2})(?![\d%])"#)

    /// Currency a document is written in, from symbols, codes and tax words.
    public static func documentCurrency(_ text: String) -> String { currencyEvidence(text) ?? "$" }

    /// The currency the document itself points to, or nil when nothing on it does (then "$" is only a guess).
    public static func currencyEvidence(_ text: String) -> String? {
        let t = Lexicon.normalize(text).lowercased()
        // Devanagari text without another currency is Indian.
        if t.unicodeScalars.contains(where: { (0x0900...0x097F).contains($0.value) }), !t.contains("€"), !t.contains("$") { return "₹" }
        if t.contains("円") || t.contains("¥") || t.contains("消費税") || t.contains("税込") { if !t.contains("₹") { return "¥" } }
        if t.contains("₹") || t.contains("inr") || t.contains("rs.") || t.contains("gst") || t.contains("+91") || t.range(of: #"\bupi\b"#, options: .regularExpression) != nil { return "₹" }
        if ["india", "mumbai", "delhi", "bengaluru", "bangalore", "chennai", "kolkata", "hyderabad", "pune", "ahmedabad", "jaipur", "goa", "gurugram", "noida"].contains(where: { t.contains($0) }) { return "₹" }
        if t.contains("€") || t.contains("eur") { return "€" }
        if t.contains("£") || t.contains("gbp") { return "£" }
        if t.contains("¥") || t.contains("jpy") { return "¥" }
        if t.contains("$") || t.contains("usd") { return "$" }
        return nil
    }

    /// Lakh grouping ("1,36,243.65", "12,40,000"): only Indian rupees are written this way.
    static let lakhRegex = try! NSRegularExpression(pattern: #"^\d{1,2}(?:,\d{2})+,\d{3}(?:\.\d{1,2})?$"#)

    static func isLakhGrouped(_ number: String) -> Bool {
        lakhRegex.firstMatch(in: number, range: NSRange(location: 0, length: (number as NSString).length)) != nil
    }

    // MARK: Currency signs OCR misreads

    /// An amount at the end of an OCR line: what stands before the digits, and the number.
    struct ReadAmount: Equatable {
        var glyph: String
        var number: String
        var digits: String { number.filter(\.isNumber) }
        var hasDecimals: Bool { number.range(of: #"\.\d{1,2}$"#, options: .regularExpression) != nil }
    }

    static let readAmountRegex = try! NSRegularExpression(pattern: #"(?:^|\s|(?<=[^\d\s,.]))(Rs\.?|[^\d\s,.])?\s?(\d{1,3}(?:,\d{2,3})+(?:\.\d{1,2})?|\d+\.\d{2}|\d{2,}(?:\.\d{2})?|\d+,\d{2,3}(?:\.\d{2})?)\s*$"#)

    static func readAmount(_ s: String) -> ReadAmount? { trailingAmount(s).map { ReadAmount(glyph: $0.glyph, number: $0.number) } }

    /// The trailing amount and where it starts. A letter glued to a word ("TOTAL") is part of the word, not a sign.
    static func trailingAmount(_ s: String) -> (glyph: String, number: String, start: Int, text: String)? {
        let t = s.trimmingCharacters(in: .whitespaces)
        let ns = t as NSString
        guard let m = readAmountRegex.firstMatch(in: t, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var glyph = m.range(at: 1).location != NSNotFound ? ns.substring(with: m.range(at: 1)) : ""
        var start = m.range.location
        func latin(_ u: Unicode.Scalar?) -> Bool { u.map { $0.isASCII && CharacterSet.letters.contains($0) } ?? false }
        if latin(glyph.unicodeScalars.first), m.range(at: 1).location > 0,
           latin(ns.substring(with: NSRange(location: m.range(at: 1).location - 1, length: 1)).unicodeScalars.first) {
            glyph = ""; start = m.range(at: 2).location
        }
        return (glyph, ns.substring(with: m.range(at: 2)), start, t)
    }

    /// Signs Vision reads in place of ₹ (and the digits it turns it into), and in place of ¥.
    static let rupeeGlyphs: Set<String> = ["₹", "₴", "₽", "Rs", "Rs.", "{", "7", "2"]
    static let yenGlyphs: Set<String> = ["¥", "￥", "Y", "V", "円"]
    /// What the Japanese-tuned re-read shows for a sign shaped like ¥ or ₹.
    static let yenLikeGlyphs: Set<String> = ["¥", "￥", "Y", "マ", "き", "そ", "半"]

    /// Repairs an amount OCR read with a mangled currency sign, from the line as read, the same crop read again
    /// without language correction (`plain`) and read again tuned to Japanese (`japanese`, which shows ¥ and ₹ as a sign
    /// instead of a digit). `evidence` is the currency the rest of the document points to.
    /// Returns the amount to put back ("₹1,36,243.65", "¥78,785", "¤9,081.97" when the sign can't be named), or nil.
    static func repairAmount(read: String, plain: String?, japanese: String?, evidence: String?) -> String? {
        guard let p = readAmount(read) else { return nil }
        let rereads = [plain, japanese].map { $0.flatMap(readAmount) }
        if p.glyph == "$", !isLakhGrouped(p.number) { return repairDollar(p, rereads: rereads, evidence: evidence) }
        if ["€", "£", "¥", "₹"].contains(p.glyph), !isLakhGrouped(p.number) { return nil }
        var number = p.number
        var glyphs: [String] = p.glyph.isEmpty ? [] : [p.glyph]
        var signSeen = !p.glyph.isEmpty
        // "71,36,243.65": the 7 is ₹ when a re-read sees the same number without it.
        if p.glyph.isEmpty, let first = p.number.first, first == "7" || first == "2",
           rereads.contains(where: { $0 != nil && $0!.digits == String(p.digits.dropFirst()) }) {
            let rest = String(p.number.dropFirst())
            if rest.first?.isNumber == true { number = rest; glyphs.append(String(first)); signSeen = true }
        }
        // A sign the first read dropped but a re-read saw.
        for r in rereads.compactMap({ $0 }) where !r.glyph.isEmpty && r.digits == digitsOf(number) {
            signSeen = true
        }
        if let pr = rereads[0], !pr.glyph.isEmpty, pr.digits == digitsOf(number) { glyphs.append(pr.glyph) }
        let japaneseGlyph = rereads[1].flatMap { $0.digits == digitsOf(number) ? $0.glyph : nil } ?? ""
        let decimals = number.range(of: #"\.\d{1,2}$"#, options: .regularExpression) != nil
        let symbol: String?
        if isLakhGrouped(number) || glyphs.contains(where: rupeeGlyphs.contains) { symbol = "₹" }
        else if let e = evidence, signSeen { symbol = e }
        else if glyphs.contains(where: yenGlyphs.contains) { symbol = "¥" }
        // Yen has no minor unit; a ¥-shaped sign before paise is ₹.
        else if yenLikeGlyphs.contains(japaneseGlyph) { symbol = decimals ? "₹" : "¥" }
        else if signSeen { symbol = "¤" }
        else { symbol = nil }
        guard let sym = symbol else { return nil }
        if sym == "₹", p.glyph == "₹", number == p.number { return nil }
        return sym + number
    }

    static func digitsOf(_ s: String) -> String { s.filter(\.isNumber) }

    /// A clean "$" stays unless a re-read contradicts it: the plain re-read turns the sign into a 7 or 2 ("$1,486.00" →
    /// "21,486.00") or a ₹/¥ look-alike, or the Japanese re-read shows a ¥-shaped sign. On the accuracy set neither re-read
    /// ever did that for a real $.
    static func repairDollar(_ p: ReadAmount, rereads: [ReadAmount?], evidence: String?) -> String? {
        var glyphs: [String] = []
        if let r = rereads[0] {
            if r.glyph.isEmpty, let f = r.digits.first, f == "7" || f == "2", String(r.digits.dropFirst()) == p.digits { glyphs.append(String(f)) }
            if r.digits == p.digits, rupeeGlyphs.contains(r.glyph) || yenGlyphs.contains(r.glyph) { glyphs.append(r.glyph) }
        }
        let japanese = rereads[1].flatMap { $0.digits == p.digits ? $0.glyph : nil } ?? ""
        let yenShaped = yenLikeGlyphs.contains(japanese)
        guard !glyphs.isEmpty || yenShaped else { return nil }
        let symbol: String
        if glyphs.contains(where: rupeeGlyphs.contains) { symbol = "₹" }
        else if glyphs.contains(where: yenGlyphs.contains) { symbol = "¥" }
        else if let e = evidence, e != "$" { symbol = e }
        else { symbol = p.hasDecimals ? "₹" : "¥" }
        return symbol + p.number
    }

    /// The line with its trailing amount (and the sign OCR made of it) replaced by `token`.
    static func replacingTrailingAmount(in text: String, with token: String) -> String? {
        guard let a = trailingAmount(text) else { return nil }
        let head = (a.text as NSString).substring(to: a.start).trimmingCharacters(in: .whitespaces)
        return head.isEmpty ? token : head + " " + token
    }

    /// "71,486.00" read from "₹1,486.00" → ₹1,486.
    static func dropLeadingDigit(_ m: Money, symbol: String) -> Money? {
        let digits = m.display.filter { $0.isNumber || $0 == "." }
        guard digits.count > 2, let v = Double(String(digits.dropFirst())) else { return nil }
        return Money(number: v, display: Format.money(v, symbol: symbol))
    }

    /// First currency amount in a string, normalized for a file name ("$138.80", "₹1,486").
    /// With `defaultSymbol`, a bare number ("1,415.00") also counts, in that currency.
    public static func amount(in raw: String, defaultSymbol: String? = nil) -> Money? {
        let s = Lexicon.normalize(raw)
        // Comma decimals first ("1.234,56 €"), so "€ 1.234,56" isn't read as €1.23.
        let es = s as NSString
        if let m = Lexicon.euroAmount.matches(in: s, range: NSRange(location: 0, length: es.length)).last {
            let num = m.range(at: 2).location != NSNotFound ? es.substring(with: m.range(at: 2)) : es.substring(with: m.range(at: 3))
            if let v = Lexicon.euroNumber(num) { return Money(number: v, display: Format.money(v, symbol: "€")) }
        }
        if defaultSymbol == "€", moneyRegex.firstMatch(in: s, range: NSRange(location: 0, length: es.length)) == nil,
           let b = Lexicon.euroBare.matches(in: s, range: NSRange(location: 0, length: es.length)).last, let v = Lexicon.euroNumber(es.substring(with: b.range(at: 1))) {
            return Money(number: v, display: Format.money(v, symbol: "€"))
        }
        let ns = s as NSString
        let matches = moneyRegex.matches(in: s, range: NSRange(location: 0, length: ns.length))
        // Prefer the last amount on a row ("Total ... $138.80" puts the value at the end).
        // ¤ marks a currency sign OCR saw but couldn't name: use the document's currency.
        if s.contains("¤"), let sym = defaultSymbol,
           let r = s.range(of: #"¤\s?\d[\d,]*(\.\d{1,2})?"#, options: .regularExpression),
           let v = Double(s[r].filter { $0.isNumber || $0 == "." }) {
            let n = String(s[r].drop { !$0.isNumber })
            return Money(number: v, display: Format.money(v, symbol: isLakhGrouped(n) ? "₹" : sym))
        }
        guard let m = matches.last else {
            guard let sym = defaultSymbol, let b = bareRegex.matches(in: s, range: NSRange(location: 0, length: ns.length)).last else { return nil }
            let raw = ns.substring(with: b.range(at: 1))
            guard let v = Double(raw.replacingOccurrences(of: ",", with: "")) else { return nil }
            return Money(number: v, display: Format.money(v, symbol: isLakhGrouped(raw) ? "₹" : sym))
        }
        var sym: String, num: String
        if m.range(at: 1).location != NSNotFound {
            sym = ns.substring(with: m.range(at: 1)); num = ns.substring(with: m.range(at: 2))
        } else {
            num = ns.substring(with: m.range(at: 3)); sym = ns.substring(with: m.range(at: 4))
        }
        let key = sym.lowercased().replacingOccurrences(of: "us$", with: "$")
        var symbol = symbols[key] ?? (sym.hasSuffix("$") ? sym : sym)
        // "$1,36,243.65" / "€ 1,07,597.05": the grouping says rupees whatever OCR made of the sign.
        if isLakhGrouped(num) { symbol = "₹" }
        let clean = num.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
        guard let value = Double(clean) else { return nil }
        return Money(number: value, display: Format.money(value, symbol: symbol))
    }

    static let detector = try! NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
    static let isoRegex = try! NSRegularExpression(pattern: #"(20\d{2}|19\d{2})[-_.](\d{2})[-_.](\d{2})"#)

    /// Dates mentioned in a string, with the exact text that matched.
    public static func dates(in raw: String) -> [(Date, String)] {
        let s = Lexicon.normalize(raw)
        let ns = s as NSString
        var out: [(Date, String)] = []
        // Other languages' written dates ("5. November 2026", "2026年11月5日") before the English data detector.
        if s.unicodeScalars.contains(where: { $0.value > 0x7F }) || s.range(of: #"\d\.\d{1,2}\.\d{4}|[a-z]{3,}\s+(?:de\s+)?\d{4}"#, options: [.regularExpression, .caseInsensitive]) != nil {
            let local = Lexicon.dates(in: s)
            if !local.isEmpty, isoRegex.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) == nil { return local }
        }
        for m in isoRegex.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            var c = DateComponents()
            c.year = Int(ns.substring(with: m.range(at: 1))); c.month = Int(ns.substring(with: m.range(at: 2))); c.day = Int(ns.substring(with: m.range(at: 3)))
            if let d = Calendar(identifier: .gregorian).date(from: c), (1...12).contains(c.month ?? 0), (1...31).contains(c.day ?? 0) {
                out.append((d, ns.substring(with: m.range)))
            }
        }
        if !out.isEmpty { return out }
        for m in detector.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            guard let d = m.date else { continue }
            let text = ns.substring(with: m.range)
            // Ignore bare times ("10:45") and weekday-only matches: they resolve to today.
            let hasYearOrMonth = text.range(of: #"\d{4}|\d{1,2}[/.-]\d{1,2}|jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec"#, options: [.regularExpression, .caseInsensitive]) != nil
            if hasYearOrMonth { out.append((d, text)) }
        }
        if out.isEmpty { out = writtenDates(in: s) }
        if out.isEmpty { out = dayFirstDates(in: s) }
        return out
    }

    static let slashDate = try! NSRegularExpression(pattern: #"(?<![\d/.-])(\d{1,2})[/.-](\d{1,2})[/.-]((?:19|20)\d{2})(?![\d/.-])"#)

    /// "25/02/2026": the data detector reads slashes month first and drops a day over 12.
    static func dayFirstDates(in s: String) -> [(Date, String)] {
        let ns = s as NSString
        return slashDate.matches(in: s, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            guard let d = Int(ns.substring(with: m.range(at: 1))), let mo = Int(ns.substring(with: m.range(at: 2))), let y = Int(ns.substring(with: m.range(at: 3))),
                  (13...31).contains(d), (1...12).contains(mo),
                  let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: y, month: mo, day: d)) else { return nil }
            return (date, ns.substring(with: m.range))
        }
    }

    static let monthNumbers: [String: Int] = {
        var m: [String: Int] = [:]
        let names = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
        for (i, n) in names.enumerated() { m[n] = i + 1 }
        for (i, n) in ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"].enumerated() { m[n] = i + 1 }
        m["sept"] = 9
        return m
    }()

    static let writtenRegex = try! NSRegularExpression(pattern: #"(?i)\b(\d{1,2})(?:st|nd|rd|th)?\s+([a-z]{3,9})\.?,?\s+((?:19|20)\d{2})\b|\b([a-z]{3,9})\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+((?:19|20)\d{2})\b"#)

    /// "16 Oct 2026", "October 16, 2026": the data detector misses these next to some words ("Due 16 Oct 2026").
    static func writtenDates(in s: String) -> [(Date, String)] {
        let ns = s as NSString
        var out: [(Date, String)] = []
        for m in writtenRegex.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            let dayFirst = m.range(at: 1).location != NSNotFound
            let day = Int(ns.substring(with: m.range(at: dayFirst ? 1 : 5)))
            let month = monthNumbers[ns.substring(with: m.range(at: dayFirst ? 2 : 4)).lowercased()]
            let year = Int(ns.substring(with: m.range(at: dayFirst ? 3 : 6)))
            guard let d = day, let mo = month, let y = year, (1...31).contains(d),
                  let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: y, month: mo, day: d)) else { continue }
            out.append((date, ns.substring(with: m.range)))
        }
        return out
    }
}

public enum Format {
    public static func money(_ v: Double, symbol: String) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = symbol == "₹" ? Locale(identifier: "en_IN") : Locale(identifier: "en_US")
        let whole = v.rounded() == v
        f.minimumFractionDigits = whole ? 0 : 2
        f.maximumFractionDigits = 2
        return symbol + (f.string(from: NSNumber(value: v)) ?? String(v))
    }

    public static func date(_ d: Date, format: String = "yyyy-MM-dd") -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f.string(from: d)
    }

    public static func duration(_ s: Double) -> String {
        let m = Int(s) / 60, sec = Int(s) % 60
        return m > 0 ? "\(m)m\(sec > 0 ? " \(sec)s" : "")" : "\(sec)s"
    }

    static let legal = #"(?i)[,\s]+(inc|llc|l\.l\.c|ltd|limited|llp|gmbh|pvt\.? ltd|pvt|private limited|corp|corporation|co|plc|s\.a|ag|bv|pte\.? ltd|s\.l|s\.l\.u|sarl|sas|s\.a\.s|kg|e\.k)\.?$"#

    /// "NIMBUS CLOUD SERVICES, INC." → "Nimbus Cloud Services"; "HDFC Bank Ltd" → "HDFC Bank".
    public static func cleanName(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ",.;:•·|")))
        var prev = ""
        while prev != t { prev = t; t = t.replacingOccurrences(of: legal, with: "", options: .regularExpression) }
        t = fixCaps(t)
        return t.trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
    }

    /// ALL CAPS runs longer than 4 letters become Title Case ("DAILY BASKET" → "Daily Basket"); "HDFC", "IRS" stay.
    public static func fixCaps(_ s: String) -> String {
        var words = s.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        func isCaps(_ w: String) -> Bool { let l = w.filter(\.isLetter); return l.count >= 2 && l == l.uppercased() }
        var i = 0
        while i < words.count {
            guard isCaps(words[i]) else { i += 1; continue }
            var j = i
            while j < words.count && isCaps(words[j]) { j += 1 }
            let letters = words[i..<j].reduce(0) { $0 + $1.filter(\.isLetter).count }
            if letters > 4 { for k in i..<j { words[k] = words[k].lowercased().capitalized } }
            i = j
        }
        return words.joined(separator: " ")
    }

    static let minor: Set<String> = ["a", "an", "and", "the", "of", "to", "in", "on", "for", "at", "by", "or", "with", "from", "vs"]

    /// Title Case for lowercase words only, so "iPhone" and "HDFC" keep their shape.
    public static func headline(_ s: String) -> String {
        s.split(separator: " ").enumerated().map { i, w in
            let word = String(w)
            guard word == word.lowercased(), word.first?.isLetter == true else { return word }
            return i > 0 && minor.contains(word) ? word : word.capitalizedFirst
        }.joined(separator: " ")
    }

    /// Keep a title readable inside a file name.
    public static func titleTrim(_ s: String, maxWords: Int = 7) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters.subtracting(CharacterSet(charactersIn: "$₹€£)"))))
        let words = t.split(separator: " ")
        if words.count > maxWords { t = words.prefix(maxWords).joined(separator: " ") }
        return t
    }

    /// Make a string safe for an APFS file name.
    public static func sanitize(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        t = t.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\t", with: " ")
        while t.contains("  ") { t = t.replacingOccurrences(of: "  ", with: " ") }
        t = t.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".-·•")))
        if t.count > 120 { t = String(t.prefix(120)).trimmingCharacters(in: .whitespaces) }
        return t
    }
}
