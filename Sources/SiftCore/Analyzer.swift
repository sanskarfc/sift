import Foundation
import NaturalLanguage
import UniformTypeIdentifiers

/// Turns raw extraction into who / what / when / how much, with evidence, alternatives and doubts.
public enum Analyzer {

    // MARK: Kind signals

    struct Signal { let kind: DocKind; let phrases: [String]; let weight: Double }

    /// English signals plus the other languages' phrases for each kind.
    static let signals: [Signal] = englishSignals.map { Signal(kind: $0.kind, phrases: $0.phrases + (Lexicon.kindPhrases[$0.kind] ?? []), weight: $0.weight) }

    static let englishSignals: [Signal] = [
        Signal(kind: .invoice, phrases: ["invoice no", "invoice number", "invoice #", "invoice date", "bill to", "billed to", "amount due", "tax invoice", "due date", "invoice"], weight: 1),
        Signal(kind: .receipt, phrases: ["receipt", "thank you for your purchase", "thank you for shopping", "cash", "change due", "subtotal", "sub total", "payment method", "order total", "you paid", "visa ****", "transaction id", "your order", "visit again", "cgst", "sgst", "qty"] + paymentPhrases, weight: 0.8),
        Signal(kind: .bill, phrases: ["billing period", "bill date", "bill no", "consumer no", "electricity", "water bill", "gas bill", "broadband", "mobile bill", "previous balance", "units consumed", "bill amount", "total amount payable", "pay before"], weight: 1),
        Signal(kind: .statement, phrases: ["account statement", "bank statement", "statement period", "opening balance", "closing balance", "available balance", "credit card statement", "minimum amount due"], weight: 1.2),
        Signal(kind: .payslip, phrases: ["payslip", "pay slip", "salary slip", "net pay", "gross pay", "earnings", "deductions", "basic salary", "pay period", "employee id", "net salary"], weight: 1.2),
        Signal(kind: .tax, phrases: ["tax return", "form 16", "form w-2", "w-2", "1099", "acknowledgement number", "assessment year", "income tax return", "itr-", "form 1040", "form no. 16", "form no.16", "form 26as", "income-tax act", "certificate under section 203", "tax deducted at source", "wage and tax statement"], weight: 1.3),
        Signal(kind: .boardingPass, phrases: ["boarding pass", "boarding time", "gate", "seat", "zone", "sequence", "boarding"], weight: 1),
        Signal(kind: .ticket, phrases: ["ticket", "e-ticket", "admit one", "admit", "pnr", "booking id", "venue", "show time", "passenger", "coach", "berth", "gates open", "block"], weight: 0.9),
        Signal(kind: .booking, phrases: ["booking confirmation", "reservation", "check-in", "check in", "check-out", "check out", "your stay", "hotel", "guests", "confirmation number", "room type", "nights"], weight: 1),
        Signal(kind: .itinerary, phrases: ["itinerary", "trip details", "departure", "arrival", "layover", "terminal", "flight status", "on time", "delayed", "scheduled"], weight: 0.8),
        Signal(kind: .contract, phrases: ["agreement", "contract", "hereby", "the parties", "terms and conditions", "witness whereof", "effective date", "governing law", "non-disclosure"], weight: 1),
        Signal(kind: .resume, phrases: ["curriculum vitae", "resume", "work experience", "education", "skills", "linkedin.com/in", "professional summary"], weight: 0.9),
        Signal(kind: .letter, phrases: ["dear ", "sincerely", "yours faithfully", "kind regards", "best regards", "to whom it may concern", "we are delighted", "we are pleased"], weight: 0.8),
        Signal(kind: .report, phrases: ["abstract", "introduction", "conclusion", "executive summary", "table of contents", "references", "methodology"], weight: 0.6),
    ]

    /// Payment-app screens (UPI, GPay, PhonePe, Paytm, bank apps, Venmo, PayPal, Revolut): their status lines and IDs.
    static let paymentPhrases = ["payment successful", "paid successfully", "payment complete", "transaction successful", "payment sent", "money sent",
                                 "paid to", "upi transaction id", "upi ref", "utr", "भुगतान सफल", "को भुगतान"]

    static let titleWords: [DocKind: [String]] = englishTitleWords.merging(Lexicon.titleWords) { $0 + $1 }

    static let englishTitleWords: [DocKind: [String]] = [
        .invoice: ["invoice", "tax invoice"], .receipt: ["receipt", "cash memo"], .bill: ["bill", "electricity bill"],
        .statement: ["statement"], .payslip: ["payslip", "pay slip", "salary slip"], .boardingPass: ["boarding pass"],
        .ticket: ["ticket", "e-ticket"], .booking: ["booking confirmation", "reservation"], .itinerary: ["itinerary"],
        .contract: ["agreement", "contract"], .resume: ["resume", "curriculum vitae"], .letter: ["letter", "offer letter"],
    ]

    /// Kinds that a screenshot really is (a boarding pass screenshot belongs in Travel). Weaker kinds stay screenshots.
    static let strongKinds: Set<DocKind> = [.invoice, .receipt, .bill, .statement, .payslip, .tax, .ticket, .boardingPass, .booking]

    // MARK: Entry

    public static func analyze(_ x: Extraction, settings: Settings = .init()) -> Analysis {
        var a = Analysis()
        let ext = x.url.pathExtension.lowercased()
        let stem = x.url.deletingPathExtension().lastPathComponent
        let type = x.type
        let lower = x.text.lowercased()
        a.excerpt = String(x.text.prefix(4000))
        a.pageCount = x.pageCount
        a.regions = x.lines.map { Evidence(field: .what, text: $0.text, page: $0.page, box: $0.box) }

        // 1. Kinds decided by type alone.
        if let t = type {
            if t.conforms(to: .diskImage) || ["dmg", "pkg", "mpkg"].contains(ext) { a.kind = .installer }
            else if t.conforms(to: .archive) || ["zip", "rar", "7z", "tar", "gz", "tgz", "xz"].contains(ext) { a.kind = .archive }
            else if ["epub", "mobi", "azw3"].contains(ext) { a.kind = .ebook }
            else if t.conforms(to: .sourceCode) || ["swift", "py", "js", "ts", "go", "rs", "rb", "java", "kt", "sh", "ipynb", "c", "cpp", "h"].contains(ext) { a.kind = .code }
            else if t.conforms(to: .spreadsheet) || ["xlsx", "xls", "numbers", "csv"].contains(ext) { a.kind = .spreadsheet }
            else if t.conforms(to: .presentation) || ["pptx", "ppt", "key"].contains(ext) { a.kind = .presentation }
            else if t.conforms(to: .audio) { a.kind = .audio }
            else if t.conforms(to: .movie) || t.conforms(to: .video) { a.kind = .video }
        }

        // 2. Documents and images: score kinds from the words on the page.
        let isImage = type?.conforms(to: .image) ?? false
        let looksLikeScreenshot = isImage && (x.isScreenCapture || screenshotName(stem) || looksLikeScreen(x))
        var kindHit: String?
        if [.other, .spreadsheet, .presentation].contains(a.kind), x.hasText, let (kind, hit) = scoreKind(x, lower: lower) {
            if !looksLikeScreenshot || strongKinds.contains(kind) {
                a.kind = kind; kindHit = hit
            }
        }

        if a.kind == .other {
            let pageLike = x.imageLabels.contains { ["document", "printed page", "receipt", "paper"].contains($0) } || textDensity(x) > 0.06
            if isImage {
                if looksLikeScreenshot { a.kind = .screenshot }
                else if x.hasText && pageLike && x.lines.count >= 6 { a.kind = x.cameraMake != nil ? .scan : .document }
                else if x.cameraMake != nil || x.captureDate != nil || x.location != nil { a.kind = .photo }
                else { a.kind = .image }   // logos, art, generated images, graphics
            } else if type?.conforms(to: .pdf) ?? false {
                a.kind = x.hasText ? .document : .scan
            } else if x.hasText {
                a.kind = .document
            }
        }

        // 3. Fields.
        switch a.kind {
        case .audio:
            a.who = x.mediaArtist
            a.what = x.mediaTitle ?? x.transcript.map { summarize($0) }
            a.date = x.captureDate ?? fileDate(x.url)
            a.fieldConfidence = ["what": x.transcript != nil || x.mediaTitle != nil ? 0.8 : 0.3, "date": 0.9]
            if let t = x.transcript {
                a.evidence.append(Evidence(field: .what, text: String(t.prefix(160))))
                a.reasons.append("Listened to the recording and used its first words.")
            }
        case .video:
            a.what = x.mediaTitle
            if screenRecordingName(stem) { a.what = "Screen Recording" + (x.mediaTitle.map { " " + $0 } ?? "") }
            a.time = dateFromName(stem) ?? x.captureDate ?? fileDate(x.url)
            a.date = a.time
            a.fieldConfidence = ["date": 0.9]
        case .photo:
            a.what = sceneTitle(x.imageLabels)
            a.date = x.captureDate ?? fileDate(x.url)
            a.fieldConfidence = ["what": a.what == nil ? 0 : 0.7, "date": x.captureDate != nil ? 1 : 0.6]
            if !x.imageLabels.isEmpty { a.reasons.append("Saw " + x.imageLabels.prefix(3).joined(separator: ", ") + ".") }
        case .image:
            a.date = fileDate(x.url)
        case .installer, .archive, .code, .ebook:
            break
        default:
            fillDocumentFields(x, kindHit: kindHit, into: &a)
            if a.kind == .screenshot {
                a.time = x.captureDate ?? dateFromName(stem) ?? fileDate(x.url)
                a.date = a.time
                a.reasons.insert(x.isScreenCapture ? "macOS marked this image as a screen capture." : "It has the shape and name of a screenshot.", at: 0)
            }
        }
        if looksLikeScreenshot && strongKinds.contains(a.kind) {
            a.reasons.append("It's a screenshot, but what's on it is a \(a.kind.label.lowercased()), so it goes with \(a.kind.defaultCategory).")
        }

        a.category = settings.category(for: a, extension: ext, text: lower)
        fileByFinancialYear(&a, text: x.text, settings: settings)
        a.confidence = confidence(&a)
        return a
    }

    // MARK: Kind scoring

    static func scoreKind(_ x: Extraction, lower: String) -> (DocKind, String)? {
        let topLines = x.lines.prefix(12).map { $0.text.lowercased() }
        let big = largestLines(x, count: 4).map { $0.text.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)) }
        var best: (DocKind, Double, String)?
        for s in signals {
            var score = 0.0
            var hit = ""
            for p in s.phrases where lower.contains(p) {
                score += s.weight
                if hit.isEmpty { hit = p }
            }
            for w in titleWords[s.kind] ?? [] {
                if big.contains(where: { $0 == w || $0.hasPrefix(w + " ") || $0.hasSuffix(" " + w) }) { score += 4; hit = w }
                else if topLines.contains(where: { $0.contains(w) }) { score += 1.2 }
            }
            // Notes and markdown mention "gate", "seat", "total" in passing; trust them only with a heading.
            if isPlainText(x), !(titleWords[s.kind] ?? []).contains(where: { w in topLines.prefix(3).contains { $0.contains(w) } }) { continue }
            if score > (best?.1 ?? 1.5) { best = (s.kind, score, hit) }
        }
        guard let b = best else { return nil }
        return (b.0, b.2)
    }

    static let uiWords: Set<String> = ["back", "done", "cancel", "next", "skip", "ok", "edit", "share", "search", "settings", "menu", "close", "sign out", "log out", "5g", "lte", "4g", "wi-fi", "ll"]

    static func isCleanScreenTitle(_ t: String) -> Bool {
        let words = t.split(separator: " ").map(String.init)
        guard (2...5).contains(words.count) else { return false }
        let letters = t.filter(\.isLetter)
        guard letters.count >= 6, Double(letters.count) / Double(t.count) > 0.8 else { return false }
        // Latin script only, so we don't name files with mis-read glyphs.
        guard letters.unicodeScalars.allSatisfy({ $0.value < 0x250 }) else { return false }
        if words.contains(where: { uiWords.contains($0.lowercased()) || $0.count == 1 && !["a", "I"].contains($0) }) { return false }
        if t.contains("?") || t.hasSuffix(",") { return false }
        return true
    }

    static func isPlainText(_ x: Extraction) -> Bool {
        ["md", "markdown", "txt", "text", "rtf", "org", "rst", "csv", "json", "yaml", "yml", "log", "sql", "html", "htm"].contains(x.url.pathExtension.lowercased())
    }

    static func largestLines(_ x: Extraction, count: Int) -> [TextLine] {
        x.lines.filter { $0.page == 0 && $0.text.count > 1 }
            .sorted { $0.box.height > $1.box.height }
            .prefix(count).map { $0 }
    }

    static func screenRecordingName(_ name: String) -> Bool {
        let n = name.lowercased().replacingOccurrences(of: " ", with: "")
        return n.hasPrefix("screenrecording") || n.hasPrefix("screencapture") || n.hasPrefix("cleanshot")
    }

    static func screenshotName(_ name: String) -> Bool {
        let n = name.lowercased()
        return n.hasPrefix("screenshot") || n.hasPrefix("screen shot") || n.hasPrefix("cleanshot") || n.hasPrefix("scr-") || n.hasPrefix("simulator screen")
    }

    /// Exact pixel sizes of phone, tablet and Mac screens (portrait or landscape).
    static let screenSizes: Set<String> = {
        let sizes = [(640, 1136), (750, 1334), (828, 1792), (1080, 1920), (1125, 2436), (1170, 2532), (1179, 2556), (1206, 2622),
                     (1242, 2208), (1242, 2688), (1284, 2778), (1290, 2796), (1320, 2868), (1080, 2340), (1080, 2400), (1080, 2412),
                     (1440, 3200), (1440, 3120), (1536, 2048), (1620, 2160), (1640, 2360), (1668, 2224), (1668, 2388), (2048, 2732),
                     (1488, 2266), (800, 1280), (900, 1440), (1050, 1680), (1080, 1920), (1200, 1920), (1440, 2560), (1600, 2560),
                     (1800, 2880), (1912, 2940), (1964, 3024), (2234, 3456), (2160, 3840), (2880, 5120), (1664, 2560), (1864, 2880),
                     (956, 1470), (982, 1512), (1117, 1728), (1112, 1710), (1080, 1350)]
        return Set(sizes.flatMap { ["\($0.0)x\($0.1)", "\($0.1)x\($0.0)"] })
    }()

    /// A screen capture: macOS flagged it, it's named like one, or it's exactly a device's screen size.
    static func looksLikeScreen(_ x: Extraction) -> Bool {
        guard x.cameraMake == nil, let s = x.pixelSize, s.width > 0 else { return false }
        return screenSizes.contains("\(Int(s.width))x\(Int(s.height))")
    }

    static func textDensity(_ x: Extraction) -> Double {
        x.lines.reduce(0) { $0 + Double($1.box.width * $1.box.height) }
    }

    // MARK: Fields for documents

    static func fillDocumentFields(_ x: Extraction, kindHit: String?, into a: inout Analysis) {
        let kind = a.kind
        let whoCands = whoCandidates(x, kind: kind)
        if let w = whoCands.first, kind != .screenshot, kind != .image {
            a.who = w.text
            a.evidence.append(Evidence(field: .who, text: w.raw, page: w.line.page, box: w.line.box))
            a.fieldConfidence["who"] = min(1, w.score / 6)
            a.reasons.append(whoReason(w))
        }
        a.alternatives += whoCands.dropFirst().prefix(3).map { Evidence(field: .who, text: $0.text, page: $0.line.page, box: $0.line.box) }

        if let first = kindHit {
            // Several phrases can say what a page is. The box goes on the line that reads most like words: a kind box on
            // "Sub total 1,415.00" looks like it is pointing at the amount. The first hit wins ties, so a heading stays.
            let phrases = [first] + (signals.first { $0.kind == a.kind }?.phrases ?? []).filter { $0 != first }
            let found = phrases.compactMap { p in x.lines.first { $0.text.lowercased().contains(p) }.map { (phrase: p, line: $0) } }
            func digits(_ t: String) -> Int { t.reduce(0) { $0 + ($1.isNumber ? 1 : 0) } }
            if let pick = found.min(by: { digits($0.line.text) < digits($1.line.text) }) {
                let l = pick.line
                a.evidence.append(Evidence(field: .kind, text: l.text, page: l.page, box: l.box))
                let isTitle = largestLines(x, count: 4).contains(l)
                a.reasons.append(isTitle ? "The word \(l.text.trimmingCharacters(in: .whitespaces).uppercased()) is a heading on the page." : "It mentions \u{201C}\(pick.phrase)\u{201D}.")
            }
        }

        let needsTitle: Set<DocKind> = [.document, .scan, .screenshot, .report, .letter, .contract, .itinerary, .resume, .spreadsheet, .presentation, .tax]
        if needsTitle.contains(kind) {
            var titles = titleCandidates(x, excluding: a.who, kind: kind)
            // Screens are full of status bars, buttons and other languages: keep only a clean, short heading.
            if kind == .screenshot { titles = titles.filter { isCleanScreenTitle($0.text) && $0.line.box.minY < 0.45 } }
            if let t = titles.first {
                a.what = t.text
                a.evidence.append(Evidence(field: .what, text: t.line.text, page: t.line.page, box: t.line.box))
                a.fieldConfidence["what"] = 0.7
            }
            a.alternatives += titles.dropFirst().prefix(3).map { Evidence(field: .what, text: $0.text, page: $0.line.page, box: $0.line.box) }
        }

        let moneyKinds: Set<DocKind> = [.invoice, .receipt, .bill, .statement, .payslip, .ticket, .boardingPass, .booking]
        if moneyKinds.contains(kind) {
            let amounts = amountCandidates(x, kind: kind)
            if let m = amounts.first {
                a.amount = m.money.display
                a.evidence.append(Evidence(field: .amount, text: m.line.text, page: m.line.page, box: m.line.box))
                a.fieldConfidence["amount"] = min(1, m.score / 9)
                a.reasons.append(m.label.map { "The amount is next to \u{201C}\($0)\u{201D}." } ?? "It's the largest amount on the page.")
                if let second = amounts.dropFirst().first(where: { $0.money.number != m.money.number && $0.score > m.score - 1.5 && $0.money.number > 0 }) {
                    a.doubts.append("Two totals found")
                    _ = second
                }
                let raw = m.line.text
                if Parse.documentCurrency(x.text) == "₹", !x.text.contains("₹"), !raw.lowercased().contains("rs"), !raw.uppercased().contains("INR"),
                   let first = m.money.display.dropFirst().first, first == "2" || first == "7", !m.corrected {
                    a.doubts.append("Amount may be misread")
                    if let alt = Parse.dropLeadingDigit(m.money, symbol: "₹") { a.alternatives.append(Evidence(field: .amount, text: alt.display, page: m.line.page, box: m.line.box)) }
                }
                // ¤: OCR saw a sign it couldn't name. With nothing on the page naming the currency, the symbol is a guess.
                if raw.contains("¤"), Parse.currencyEvidence(x.text) == nil { a.doubts.append("Currency unclear") }
                if m.corrected { a.reasons.append("The currency sign was misread; the total matches the subtotal plus tax.") }
                if let zero = amounts.first(where: { $0.money.number == 0 && $0.label != nil }), zero.label != m.label {
                    a.reasons.append("\u{201C}\(zero.label!.capitalizedFirst)\u{201D} is \(zero.money.display) because it was paid, so Sift used the total.")
                    a.alternatives.append(Evidence(field: .amount, text: zero.money.display, page: zero.line.page, box: zero.line.box))
                }
            } else if [.invoice, .receipt, .bill, .payslip].contains(kind) {
                a.doubts.append("No total found")
            }
            a.alternatives += amounts.dropFirst().filter { $0.money.number > 0 }.prefix(3).map { Evidence(field: .amount, text: $0.money.display, page: $0.line.page, box: $0.line.box) }
        }

        if kind != .screenshot {
            let dates = dateCandidates(x)
            if let d = dates.first {
                a.date = d.date
                a.evidence.append(Evidence(field: .date, text: d.line.text, page: d.line.page, box: d.line.box))
                a.fieldConfidence["date"] = d.label != nil ? 0.95 : 0.6
                if let l = d.label { a.reasons.append("The date is the one labelled \u{201C}\(l.capitalizedFirst)\u{201D}.") }
                let distinct = Set(dates.prefix(3).map { Calendar.current.startOfDay(for: $0.date) })
                if d.label == nil && distinct.count > 1 { a.doubts.append("Several dates, none labelled") }
            }
            a.alternatives += dates.dropFirst().prefix(3).map { Evidence(field: .date, text: Format.date($0.date), page: $0.line.page, box: $0.line.box) }
        }

        // Tax forms and résumés are named by year: "Form 1040 2025".
        if [.tax, .resume].contains(kind), a.date == nil {
            // Tax: the year printed near the top. Résumé: the latest year mentioned.
            var best: (Int, TextLine)?
            for l in x.lines.prefix(kind == .tax ? 8 : 40) {
                let ns = l.text as NSString
                for m in try! NSRegularExpression(pattern: #"\b(19|20)\d{2}\b"#).matches(in: l.text, range: NSRange(location: 0, length: ns.length)) {
                    guard let y = Int(ns.substring(with: m.range)), y <= Calendar.current.component(.year, from: Date()) + 1 else { continue }
                    if best == nil || (kind == .resume && y > best!.0) { best = (y, l) }
                }
                if kind == .tax, best != nil { break }
            }
            if let (y, l) = best, let d = Calendar(identifier: .gregorian).date(from: DateComponents(year: y, month: 1, day: 1)) {
                a.date = d
                a.evidence.append(Evidence(field: .date, text: l.text, page: l.page, box: l.box))
                a.fieldConfidence["date"] = 0.7
            }
        }
        if [.invoice, .bill, .statement].contains(kind) { a.due = dueDate(x) }
        if [.ticket, .boardingPass, .booking, .itinerary].contains(kind), let p = findRoute(x) {
            a.place = p.text
            a.evidence.append(Evidence(field: .place, text: p.line.text, page: p.line.page, box: p.line.box))
            a.fieldConfidence["place"] = 0.85
        }
    }

    // MARK: Due date and financial year

    static let dueLabels = ["due date", "payment due", "due on", "due by", "pay before", "pay by", "last date", "due", "fecha de vencimiento", "vencimiento", "fällig", "zahlbar bis", "échéance", "date limite", "支払期限", "お支払期限", "देय तिथि", "अंतिम तिथि", "देय दिनांक"]

    /// "Due 16 Oct 2026" / "Pay before 18 Nov 2026" on a bill, invoice or statement.
    static func dueDate(_ x: Extraction) -> Date? {
        for (i, line) in x.lines.enumerated() {
            let low = line.text.lowercased()
            guard dueLabels.contains(where: { low.contains($0) }), !low.contains("amount due") || Parse.dates(in: line.text).count > 0 else { continue }
            if let d = Parse.dates(in: line.text).first?.0 { return d }
            if i + 1 < x.lines.count, dueLabels.contains(where: { low.hasSuffix($0) || low.hasSuffix($0 + ":") }), let d = Parse.dates(in: x.lines[i + 1].text).first?.0 { return d }
        }
        return nil
    }

    static func fileByFinancialYear(_ a: inout Analysis, text: String, settings: Settings) {
        let finance: Set<DocKind> = [.invoice, .receipt, .bill, .statement, .payslip, .tax]
        guard finance.contains(a.kind) else { return }
        let start = FinancialYear.startMonth(forDocument: text, fallback: settings.sorting.financialYearStart)
        if let y = FinancialYear.explicit(in: text) { a.financialYear = FinancialYear.label(startYear: y, startMonth: max(start, 2)) }
        else if let d = a.date { a.financialYear = FinancialYear.label(for: d, startMonth: start) }
        guard let fy = a.financialYear, !a.category.isEmpty, !a.category.contains("/") else { return }
        if (a.kind == .tax && settings.sorting.financialYearFolders) || settings.sorting.financialYearAllFinance {
            a.category += "/" + fy
            a.reasons.append("Filed under \(fy), the financial year it belongs to.")
        }
    }

    // MARK: Who

    static let legalSuffixes = ["inc", "llc", "ltd", "limited", "llp", "gmbh", "pvt", "private", "corp", "co", "plc", "s.a", "sa", "ag", "bv", "pte", "s.l", "sl", "sarl", "sas", "kg", "e.k", "株式会社", "有限会社", "प्रा", "लि"]
    static let orgWords = ["airways", "airlines", "air", "bank", "telecom", "hotels", "hotel", "resorts", "railways", "rail", "services", "technologies", "store", "mart", "market", "foods", "cafe", "restaurant", "pharmacy", "insurance", "energy", "power", "broadband", "studio", "labs", "university", "school", "college", "hospital", "clinic", "basket"]
    static let notWho = Lexicon.notWho + ["invoice", "receipt", "bill to", "billed to", "ship to", "date", "total", "amount", "tax", "statement", "page", "description", "qty", "quantity", "rate", "price", "payment", "due", "paid", "subtotal", "sub total", "number", "no.", "address", "phone", "email", "www", "http", "attn", "dear", "boarding", "ticket", "booking", "flight", "seat", "gate", "order", "thank", "customer", "account", "summary", "details", "welcome", "hello", "home", "search", "menu", "sign in", "log in", "settings", "passenger", "e-ticket", "admit", "fresh", "on time", "departure", "arrival", "offer letter", "letter"]

    struct WhoHit { let text: String; let raw: String; let line: TextLine; let score: Double; let why: String }

    static func whoCandidates(_ x: Extraction, kind: DocKind) -> [WhoHit] {
        let lines = x.lines.filter { $0.page == 0 }
        guard !lines.isEmpty else { return [] }
        let heights = lines.map(\.box.height).sorted()
        let median = heights[heights.count / 2]
        let orgs = organizationNames(in: lines.prefix(40).map(\.text).joined(separator: "\n"))
        let billTo = lines.firstIndex { $0.text.lowercased().hasPrefix("bill to") || $0.text.lowercased().hasPrefix("billed to") || $0.text.lowercased().hasPrefix("ship to") }
        var hits: [WhoHit] = []

        for (i, line) in lines.prefix(40).enumerated() {
            // The recipient sits right under "Bill to"; never pick it.
            if let b = billTo, i == b + 1 || i == b + 2 { continue }
            for raw in fragments(line.text) {
                let t = cleanWho(raw)
                let l = t.lowercased()
                guard t.count >= 3, t.count <= 48, t.rangeOfCharacter(from: .letters) != nil else { continue }
                let digits = t.filter(\.isNumber).count
                if Double(digits) / Double(t.count) > 0.2 { continue }
                if notWho.contains(where: { l == $0 || l.hasPrefix($0 + " ") || l.hasPrefix($0 + ":") || ($0.count > 4 && l.hasPrefix($0)) }) { continue }
                if Parse.amount(in: t) != nil || !Parse.dates(in: t).isEmpty || t.contains("@") || t.contains("→") { continue }
                if isOwner(t) { continue }
                // A heading that names the document type ("MASTER SERVICES AGREEMENT") is the what, not the who.
                if titleWords.values.joined().contains(where: { l.contains($0) }) { continue }
                let words = l.split(separator: " ").map { String($0).trimmingCharacters(in: .punctuationCharacters) }
                var s = 0.0
                var why = "position"
                if words.contains(where: { legalSuffixes.contains($0) }) || t.contains("株式会社") || t.contains("有限会社") { s += 3.5; why = "legal" }
                else if words.contains(where: { orgWords.contains($0) }) { s += 2.5; why = "org" }
                if orgs.contains(where: { t.localizedCaseInsensitiveContains($0) && $0.count > 2 }) { s += 2; if why == "position" { why = "ner" } }
                if i < 3 { s += 2 - Double(i) * 0.5 }
                if line.box.minY < 0.2 { s += 1 }
                if line.box.height > median * 1.35 { s += 1.5; if why == "position" { why = "heading" } }
                if t == t.uppercased() && words.count <= 4 { s += 0.5 }
                if words.count > 5 { s -= 2.5 }
                if t.hasSuffix(":") { s -= 3 }
                if ["street", "st,", "road", "suite", "floor", "avenue", "lane", "nagar", "sector"].contains(where: { l.contains($0) }) { s -= 4 }
                guard s > 1.5 else { continue }
                hits.append(WhoHit(text: Format.cleanName(t), raw: line.text, line: line, score: s, why: why))
            }
            // Org names inside a sentence ("…at Lumen Studio LLP.").
            for org in embeddedOrgs(line.text) where !hits.contains(where: { $0.text == Format.cleanName(org) }) {
                hits.append(WhoHit(text: Format.cleanName(org), raw: line.text, line: line, score: 3.2 - Double(i) * 0.01 - Double(hits.count) * 0.001, why: "legal"))
            }
        }
        // Fallback: a billing email's domain ("billing@nimbus.example" → "Nimbus").
        if hits.isEmpty {
            for line in lines {
                guard let r = line.text.range(of: #"@([A-Za-z0-9-]+)\."#, options: .regularExpression) else { continue }
                let domain = line.text[r].dropFirst().dropLast()
                if ["gmail", "yahoo", "outlook", "hotmail", "icloud", "proton"].contains(domain.lowercased()) { continue }
                hits.append(WhoHit(text: String(domain).capitalizedFirst, raw: line.text, line: line, score: 2, why: "email"))
            }
        }
        if kind == .receipt, let p = payee(in: lines) { hits.append(p) }
        var seen = Set<String>()
        return hits.sorted { $0.score > $1.score }.filter { seen.insert($0.text.lowercased()).inserted }
    }

    // MARK: Payments

    static let payeePrefixes = ["money received from", "payment received from", "received from", "money sent to", "payment to", "paid to", "sent to",
                                "transferred to", "transfer to", "paying"]
    /// Status words that make a bare "To X" the other party of a payment. A bare "From X" there is usually the owner's own account.
    static let paymentStatus = ["payment successful", "paid successfully", "payment complete", "transaction successful", "payment sent", "money sent",
                                "sent successfully", "received successfully", "you paid", "you sent", "you received", "upi", "transaction id", "utr", "भुगतान सफल"]
    static let hindiPayee = [try! NSRegularExpression(pattern: #"^(.+?)\s+को\s+(?:(?:₹|Rs\.?)?\s?[\d,.]+\s+)?(?:का\s+)?(?:भुगतान|भेजे|भेजा)"#),
                             try! NSRegularExpression(pattern: #"^(.+?)\s+से\s+(?:(?:₹|Rs\.?)?\s?[\d,.]+\s+)?(?:प्राप्त|मिले)"#)]

    /// The other party on a payment screen: "Paid to Daily Basket", "To Daily Basket" under "Payment successful",
    /// "Received from …", "Daily Basket को भुगतान किया". Never the Mac's owner.
    static func payee(in lines: [TextLine]) -> WhoHit? {
        let top = Array(lines.prefix(20))
        let lowAll = top.map { $0.text.lowercased() }.joined(separator: "\n")
        let context = paymentStatus.contains { lowAll.contains($0) }
        let prefixes = payeePrefixes + (context ? ["to"] : [])
        for (i, line) in top.enumerated() {
            let text = line.text.trimmingCharacters(in: .whitespaces)
            let low = text.lowercased()
            var name: String?
            for p in prefixes {
                if low == p || low == p + ":" {
                    // The label on its own line, the name under it.
                    if i + 1 < top.count { name = top[i + 1].text }
                } else if low.hasPrefix(p + " ") || low.hasPrefix(p + ":") {
                    name = String(text.dropFirst(p.count))
                }
                if name != nil { break }
            }
            if name == nil {
                let ns = text as NSString
                for r in hindiPayee {
                    if let m = r.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) { name = ns.substring(with: m.range(at: 1)); break }
                }
            }
            guard var n = name else { continue }
            // "Daily Basket   ₹500", "daily.basket@okaxis", "Aarav Mehta (UPI)": keep the name.
            n = fragments(n).first ?? n
            n = n.replacingOccurrences(of: #"\s*\(.*\)\s*$"#, with: "", options: .regularExpression)
            n = n.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ":-–—•·|")))
            guard n.count >= 3, n.count <= 48, !n.contains("@"), n.rangeOfCharacter(from: .letters) != nil,
                  Double(n.filter(\.isNumber).count) / Double(n.count) <= 0.2, Parse.amount(in: n) == nil, !isOwner(n) else { continue }
            let l = n.lowercased()
            if notWho.contains(where: { l == $0 || l.hasPrefix($0 + " ") }) || ["you", "me", "self", "your account", "bank account"].contains(l) { continue }
            return WhoHit(text: Format.cleanName(n), raw: line.text, line: line, score: 9, why: "payee")
        }
        return nil
    }

    static let embeddedOrgRegex = try! NSRegularExpression(pattern: #"((?:[A-Z][A-Za-z&'.-]+\s){1,4}(?:Inc|LLC|LLP|Ltd|Limited|GmbH|Pvt\.? Ltd|Corp|PLC)\b\.?)"#)

    /// The Mac's owner is the recipient, never the sender: "Sanskar Sharma Statement" is wrong.
    nonisolated(unsafe) static var ownerTokens: Set<String> = {
        Set(NSFullUserName().lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count >= 3 })
    }()

    static func isOwner(_ t: String) -> Bool {
        guard !ownerTokens.isEmpty else { return false }
        let words = Set(t.lowercased().split { !$0.isLetter }.map(String.init))
        return ownerTokens.count >= 2 ? words.intersection(ownerTokens).count >= 2 : words.isSuperset(of: ownerTokens)
    }

    static func embeddedOrgs(_ s: String) -> [String] {
        let ns = s as NSString
        return embeddedOrgRegex.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range(at: 1)) }
            .map { $0.replacingOccurrences(of: #"^(?:At|With|From|By|To|Of|The)\s"#, with: "", options: .regularExpression) }
    }

    static func whoReason(_ w: WhoHit) -> String {
        switch w.why {
        case "legal": "\u{201C}\(w.text)\u{201D} is a company name on the page."
        case "org": "\u{201C}\(w.text)\u{201D} reads like the business that issued it."
        case "ner": "\u{201C}\(w.text)\u{201D} is an organisation named at the top."
        case "heading": "\u{201C}\(w.text)\u{201D} is the biggest name at the top of the page."
        case "email": "The sender's email address is at \(w.text)."
        case "payee": "It's a payment to or from \u{201C}\(w.text)\u{201D}."
        default: "\u{201C}\(w.text)\u{201D} is printed at the top of the page."
        }
    }

    static func fragments(_ s: String) -> [String] {
        s.components(separatedBy: "   ").flatMap { $0.components(separatedBy: " • ") }.flatMap { $0.components(separatedBy: " · ") }
    }

    static func cleanWho(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "|•·-–—:,")))
        for p in ["from ", "billed by ", "sold by ", "issued by ", "merchant: ", "seller: ", "employer: ", "employer ", "issuer: ", "vendor: ", "supplier: "] where t.lowercased().hasPrefix(p) {
            t = String(t.dropFirst(p.count))
        }
        return t
    }

    static func organizationNames(in text: String) -> [String] {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        var out: [String] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
                             options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
            if tag == .organizationName { out.append(String(text[range])) }
            return true
        }
        return out
    }

    // MARK: What (title)

    struct TitleHit { let text: String; let line: TextLine; let score: Double }

    static func titleCandidates(_ x: Extraction, excluding who: String?, kind: DocKind) -> [TitleHit] {
        let lines = x.lines.filter { $0.page == 0 }
        let kindWord = kind.nameWord.lowercased()
        var out: [TitleHit] = []
        for (i, l) in lines.prefix(30).enumerated() {
            for frag in fragments(l.text) {
                if !Parse.dates(in: frag).isEmpty && frag.split(separator: " ").count > 6 { continue }
                if frag.split(separator: " ").count > 9 { continue }
                var t = Format.titleTrim(frag, maxWords: 6)
                let low = t.lowercased()
                guard t.count >= 3, t.count <= 60, t.rangeOfCharacter(from: .letters) != nil else { continue }
                if let w = who, low.contains(w.lowercased()) || w.lowercased().contains(low) { continue }
                if Parse.amount(in: t) != nil || !Parse.dates(in: t).isEmpty { continue }
                if t.filter(\.isNumber).count > t.count / 3 && !low.hasPrefix("form ") { continue }
                if low.hasPrefix("http") || t.contains("@") || low.hasPrefix("dear") { continue }
                if ["invoice", "receipt", "tax invoice", "bill", "statement", "e-ticket", "ticket", "boarding pass"].contains(low) || Lexicon.titleWords.values.contains(where: { $0.contains(low) }) { continue }
                if !kindWord.isEmpty, low == kindWord { continue }
                t = Format.cleanName(t)
                let words = t.split(separator: " ").count
                var s = Double(l.box.height) * 60 - Double(i) * 0.2
                if words >= 2 && words <= 6 { s += 1 }
                if words == 1 { s -= 0.8 }
                if l.box.minY < 0.3 { s += 0.6 }
                if frag.count < l.text.count { s -= 0.3 }
                out.append(TitleHit(text: t, line: l, score: s))
            }
        }
        var seen = Set<String>()
        return out.sorted { $0.score > $1.score }.filter { seen.insert($0.text.lowercased()).inserted }
    }

    // MARK: Amount

    static let totalLabels: [(String, Double)] = Lexicon.totalLabels.filter { $0.0.count > 4 } + englishTotalLabels + Lexicon.totalLabels.filter { $0.0.count <= 4 }

    static let englishTotalLabels: [(String, Double)] = [
        ("grand total", 10), ("total amount payable", 10), ("total amount", 9), ("amount paid", 8.5), ("total paid", 8.5), ("you paid", 8.5),
        ("net pay", 9), ("net salary", 9), ("total due", 8), ("balance due", 7.5), ("amount due", 7), ("amount payable", 8), ("total", 7.5),
        ("fare", 5), ("ticket price", 6), ("amount", 4), ("price", 3), ("paid", 3),
    ]

    struct AmountHit { let money: Money; let line: TextLine; let score: Double; let label: String?; let corrected: Bool }

    static func amountCandidates(_ x: Extraction, kind: DocKind) -> [AmountHit] {
        var hits: [AmountHit] = []
        let lines = x.lines
        let currency = Parse.documentCurrency(x.text)
        var subtotal: Double?
        var taxes = 0.0
        for l in lines {
            let low = l.text.lowercased()
            if low.contains("subtotal") || low.contains("sub total"), let m = Parse.amount(in: l.text, defaultSymbol: currency) { subtotal = m.number }
            if (low.contains("gst") || low.contains("tax") || low.contains("vat")) && !low.contains("total"), let m = Parse.amount(in: l.text, defaultSymbol: currency) { taxes += m.number }
        }
        for (i, line) in lines.enumerated() {
            let low = line.text.lowercased()
            var label = totalLabels.first { low.contains($0.0) && !($0.0 == "total" && (low.contains("subtotal") || low.contains("sub total"))) }
            var labelBonus = label?.1 ?? 0
            if label == nil, i > 0 {
                let prev = lines[i - 1].text.lowercased().trimmingCharacters(in: .whitespaces)
                if let l = totalLabels.first(where: { prev.hasSuffix($0.0) || prev == $0.0 }) { label = l; labelBonus = l.1 - 1 }
            }
            // Bare numbers only count on labelled lines.
            guard var money = Parse.amount(in: line.text, defaultSymbol: label != nil ? currency : nil) else { continue }
            var corrected = false
            // OCR often reads ₹ as 2 or 7: check against subtotal + tax.
            if let sub = subtotal, money.number > (sub + taxes) * 1.5, let fixed = Parse.dropLeadingDigit(money, symbol: currency),
               abs(fixed.number - (sub + taxes)) <= max(2, (sub + taxes) * 0.02) {
                money = fixed; corrected = true
            }
            var score = 1.0 + labelBonus
            if low.contains("subtotal") || low.contains("sub total") { score -= 3 }
            if (low.contains("tax") || low.contains("gst") || low.contains("vat")) && !low.contains("total") { score -= 3 }
            if money.number == 0 { score -= 6 }
            if label == nil && money.number > 0 { score += min(money.number / 10_000, 1) }
            if let sub = subtotal, abs(money.number - (sub + taxes)) < max(1, sub * 0.02), taxes > 0 { score += 1.5 }
            hits.append(AmountHit(money: money, line: line, score: score, label: label?.0, corrected: corrected))
        }
        if !hits.contains(where: { $0.label != nil && $0.money.number > 0 }), ![.invoice, .receipt, .bill, .payslip].contains(kind) {
            hits.removeAll { $0.label == nil }
        }
        var seen = Set<Double>()
        return hits.sorted { $0.score > $1.score }.filter { seen.insert($0.money.number).inserted || $0.money.number == 0 }
    }

    // MARK: Date

    static let dateLabels: [(String, Double)] = Lexicon.dateLabels.filter { $0.1 > 4 } + englishDateLabels + Lexicon.dateLabels.filter { $0.1 <= 4 }

    static let englishDateLabels: [(String, Double)] = [
        ("invoice date", 6), ("issued", 6), ("date of issue", 6), ("bill date", 6), ("statement date", 6), ("pay date", 5), ("dated", 5),
        ("travel date", 7), ("date of journey", 7), ("departure", 6), ("departs", 6), ("check-in", 6), ("check in", 6), ("show date", 7), ("event date", 7),
        ("start date", 4), ("date", 4), ("due", -2), ("pay before", -3), ("valid until", -3), ("expires", -3), ("generated", -1), ("printed", -1), ("billing period", -1),
    ]

    struct DateHit { let date: Date; let line: TextLine; let score: Double; let label: String? }

    static func dateCandidates(_ x: Extraction) -> [DateHit] {
        var hits: [DateHit] = []
        let now = Date()
        for (i, line) in x.lines.enumerated() {
            let low = line.text.lowercased()
            for (d, _) in Parse.dates(in: line.text) {
                guard d.timeIntervalSince(now) < 3 * 365 * 86400, d > Date(timeIntervalSince1970: 631_152_000) else { continue }
                var s = 1.0 - Double(i) * 0.02
                var label = dateLabels.first { low.contains($0.0) }
                if label == nil, i > 0 { label = dateLabels.first { x.lines[i - 1].text.lowercased().hasSuffix($0.0) } }
                s += label?.1 ?? 0
                hits.append(DateHit(date: d, line: line, score: s, label: (label?.1 ?? 0) > 0 ? label?.0 : nil))
            }
        }
        var seen = Set<Date>()
        return hits.sorted { $0.score > $1.score }.filter { seen.insert(Calendar.current.startOfDay(for: $0.date)).inserted }
    }

    static func dateFromName(_ name: String) -> Date? {
        // "Screenshot 2026-11-13 at 09.41.22"
        if let r = name.range(of: #"(\d{4}-\d{2}-\d{2})(?: at |[ _T-])(\d{1,2})[.:](\d{2})(?:[.:](\d{2}))?"#, options: .regularExpression) {
            let s = String(name[r])
            let digits = s.split { !$0.isNumber }.compactMap { Int($0) }
            if digits.count >= 5 {
                var c = DateComponents(); c.year = digits[0]; c.month = digits[1]; c.day = digits[2]; c.hour = digits[3]; c.minute = digits[4]
                // "at 12.28.46 AM" / "at 5.26.13 PM"
                let after = name[r.upperBound...].trimmingCharacters(in: .whitespaces).uppercased()
                if after.hasPrefix("PM"), let h = c.hour, h < 12 { c.hour = h + 12 }
                if after.hasPrefix("AM"), c.hour == 12 { c.hour = 0 }
                if let d = Calendar.current.date(from: c) { return d }
            }
        }
        // "ScreenRecording_02-09-2026 10-54-28"
        if let r = name.range(of: #"(\d{2})-(\d{2})-(\d{4})[ _](\d{2})-(\d{2})"#, options: .regularExpression) {
            let d = String(name[r]).split { !$0.isNumber }.compactMap { Int($0) }
            var c = DateComponents(); c.month = d[0]; c.day = d[1]; c.year = d[2]; c.hour = d[3]; c.minute = d[4]
            if let date = Calendar.current.date(from: c) { return date }
        }
        return Parse.dates(in: name).first?.0
    }

    static func fileDate(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.creationDateKey]))?.creationDate
    }

    // MARK: Route

    struct RouteHit { let text: String; let line: TextLine }

    static func findRoute(_ x: Extraction) -> RouteHit? {
        for line in x.lines {
            if let r = line.text.range(of: #"\b([A-Z]{3})\s*(?:→|->|–|—|-|to|✈)\s*([A-Z]{3})\b"#, options: .regularExpression) {
                let codes = String(line.text[r]).components(separatedBy: CharacterSet.uppercaseLetters.inverted).filter { $0.count == 3 }
                if codes.count == 2 { return RouteHit(text: "\(codes[0])-\(codes[1])", line: line) }
            }
            if let r = line.text.range(of: #"\b([A-Z][a-z]+(?: [A-Z][a-z]+)?) to ([A-Z][a-z]+(?: [A-Z][a-z]+)?)\b"#, options: .regularExpression) {
                return RouteHit(text: String(line.text[r]), line: line)
            }
        }
        return nil
    }

    // MARK: Photos & audio

    /// Labels too generic to name a photo by ("People Adult", "Raw Glass").
    static let boringLabels: Set<String> = ["structure", "material", "textile", "document", "paper", "text", "screenshot", "consumer electronics", "machine", "indoor", "outdoor", "wood processed", "liquid", "water body", "printed page", "sky", "blue sky", "people", "adult", "child", "raw glass", "glass", "land", "foliage", "plant", "cloudy", "decoration", "art", "illustrations", "wheel", "tire", "computer", "laptop", "furniture", "wall", "floor", "ceiling", "room", "clothing", "hand", "arm", "head", "face", "portrait", "selfie", "light", "lamp", "window", "door", "road", "vehicle", "conveyance", "people adult", "screen", "display", "monitor", "electronics", "device", "container", "box", "fabric", "wood", "metal", "plastic", "stone", "grass", "tree", "shrub", "branch", "leaf"]

    static func sceneTitle(_ labels: [String]) -> String? {
        let useful = labels.filter { !boringLabels.contains($0) }.prefix(2).map { $0.capitalized }
        guard !useful.isEmpty else { return nil }
        return useful.joined(separator: " ")
    }

    static func summarize(_ transcript: String) -> String {
        Format.titleTrim(transcript.split(separator: " ").prefix(5).joined(separator: " ")).capitalized
    }

    // MARK: Confidence

    static func confidence(_ a: inout Analysis) -> Double {
        switch a.kind {
        case .installer, .archive, .ebook, .video: return 0.95
        case .code, .other: return 0
        case .audio: return a.what != nil ? 0.88 : 0.7
        case .photo: return a.what != nil ? 0.86 : 0.7
        case .screenshot: return 0.9
        default: break
        }
        var c = 0.0
        let strong: Set<DocKind> = [.invoice, .receipt, .bill, .statement, .payslip, .tax, .ticket, .boardingPass, .booking]
        c += strong.contains(a.kind) ? 0.4 : (a.kind == .document || a.kind == .scan ? 0.2 : 0.3)
        if a.who != nil { c += 0.15 + 0.15 * a.confidence(for: .who) }
        if a.date != nil { c += 0.1 + 0.1 * a.confidence(for: .date) }
        if a.amount != nil { c += 0.1 }
        if a.what != nil { c += 0.1 }
        if a.who == nil && strong.contains(a.kind) { a.doubts.append("Couldn't tell who it's from") }
        return min(1, c)
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
