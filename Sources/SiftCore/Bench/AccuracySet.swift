import Foundation
import AppKit
import CoreImage
import ImageIO
import UniformTypeIdentifiers

/// A labelled OCR accuracy set: receipts, invoices, tickets and payment screenshots rendered as photos, scans
/// and screenshots, clean and degraded (blur, skew, low resolution, faint ink, heavy JPEG, photo of paper),
/// in ₹ € ¥ $ £. Each file has its true sender, date, amount and kind. Plus photos with faint signs, to check
/// that the "no text detected" rule keeps real text. All names and amounts are made up.
public enum AccuracySet {
    public struct Label: Codable, Sendable {
        public var file: String
        public var template: String
        public var degradation: String
        public var who: String
        public var date: String
        public var amount: Double
        public var currency: String
        public var kind: String
        /// Faint-sign photos: the sign's text.
        public var sign: String?
    }

    /// Senders per template, chosen so the name itself doesn't suggest another kind (no "Energy" on a receipt).
    static let vendors: [String: [String]] = [
        "receipt": ["Daily Basket", "Harbour Cafe", "Kestrel Books", "Juniper Market", "Coho Winery", "Maple Bakery", "Saffron Kitchen", "Fern Florist"],
        "invoice": ["Nimbus Cloud", "Lumen Studio", "Northwind Traders", "Fabrikam Design", "Contoso Labs", "Proseware", "Tidewater Legal", "Orbit Analytics"],
        "ticket": ["Sakura Air", "Indus Airways", "Alpine Rail", "Blue Yonder Airlines", "Coastal Ferries", "Tailspin Air", "Meridian Express", "Kite Airways"],
        "payment": ["Daily Basket", "Harbour Cafe", "Kestrel Books", "Juniper Market", "Maple Bakery", "Saffron Kitchen", "Fern Florist", "Coho Winery"],
    ]
    static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    public static let degradations = ["clean", "blur", "skew", "lowres", "faint", "jpeg", "photo"]
    static let templates = ["receipt", "invoice", "ticket", "payment"]

    typealias L = Samples.Line

    public static func make(in folder: URL, variants: Int = 6) throws -> [Label] {
        let manifest = folder.appendingPathComponent("labels.json")
        if let d = try? Data(contentsOf: manifest), let l = try? JSONDecoder().decode([Label].self, from: d) { return l }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // SIFT_ACC_SEED builds a held-out set from the same generator (to check a fix isn't tuned to these files).
        var rng = BenchCorpus.RNG(s: ProcessInfo.processInfo.environment["SIFT_ACC_SEED"].flatMap { UInt64($0) } ?? 0xACC)
        var labels: [Label] = []
        var n = 0
        for t in templates {
            for deg in degradations {
                for v in 0..<variants {
                    n += 1
                    let cur = ["₹", "€", "¥", "$", "£"][(n + v) % 5]
                    let vendor = rng.pick(vendors[t]!)
                    let (d, m, y) = (rng.int(13...28), rng.int(1...12), rng.pick([2025, 2026]))
                    let dateText: String = switch n % 4 {
                    case 0: "\(d) \(months[m - 1]) \(y)"
                    case 1: String(format: "%02d/%02d/%d", d, m, y)
                    case 2: "\(months[m - 1]) \(d), \(y)"
                    default: String(format: "%d-%02d-%02d", y, m, d)
                    }
                    let (value, amountText) = amount(cur, &rng)
                    let shown = rng.int(0...1) == 0 ? vendor.uppercased() : vendor
                    let ink: CGFloat = deg == "faint" ? 0.68 : 0.1
                    let (lines, size, kind) = template(t, vendor: shown, date: dateText, amount: amountText, rng: &rng)
                    var img = render(lines, size: size, ink: ink)
                    img = degrade(img, deg, rng: &rng)
                    let file: String
                    switch (t, deg) {
                    case (_, "photo"): file = "IMG_\(1000 + n).JPG"; try writeJPEG(img, to: folder.appendingPathComponent(file), quality: 0.85, camera: true)
                    case ("invoice", _): file = "scan_\(1000 + n).pdf"; try writePDF(img, to: folder.appendingPathComponent(file))
                    case (_, "jpeg"): file = "IMG_\(1000 + n).JPG"; try writeJPEG(img, to: folder.appendingPathComponent(file), quality: 0.15, camera: false)
                    case ("receipt", _): file = "IMG_\(1000 + n).JPG"; try writeJPEG(img, to: folder.appendingPathComponent(file), quality: 0.85, camera: false)
                    default:
                        file = "IMG_\(1000 + n).PNG"; try writePNG(img, to: folder.appendingPathComponent(file))
                        if t == "payment" { _ = "1".withCString { setxattr(folder.appendingPathComponent(file).path, "com.apple.metadata:kMDItemIsScreenCapture", $0, 1, 0, 0) } }
                    }
                    labels.append(Label(file: file, template: t, degradation: deg, who: vendor, date: String(format: "%d-%02d-%02d", y, m, d),
                                        amount: value, currency: cur, kind: kind.rawValue))
                }
            }
        }
        // Photos with a faint sign: contrast 4–35 %, small and medium text.
        let signs = ["PLATFORM 4", "OPEN 9 TO 5", "CAFE LUMEN", "EXIT", "GATE B7", "NO PARKING"]
        var i = 0
        for contrast in [0.04, 0.08, 0.15, 0.25, 0.35] {
            for size in [48.0, 110.0] {
                for _ in 0..<3 {
                    i += 1
                    let sign = signs[i % signs.count]
                    let img = faintSignPhoto(sign, contrast: contrast, size: size, rng: &rng)
                    let file = "SIGN_\(1000 + i).JPG"
                    try writeJPEG(img, to: folder.appendingPathComponent(file), quality: 0.85, camera: true)
                    labels.append(Label(file: file, template: "sign", degradation: String(format: "contrast %.2f, %.0f px", contrast, size),
                                        who: "", date: "", amount: 0, currency: "", kind: DocKind.photo.rawValue, sign: sign))
                }
            }
        }
        try JSONEncoder().encode(labels).write(to: manifest)
        return labels
    }

    static func amount(_ cur: String, _ rng: inout BenchCorpus.RNG) -> (Double, String) {
        func group(_ n: Int, indian: Bool) -> String {
            let s = String(n)
            guard s.count > 3 else { return s }
            let last3 = s.suffix(3), head = String(s.dropLast(3))
            if indian {
                var parts: [String] = [], h = head
                while h.count > 2 { parts.insert(String(h.suffix(2)), at: 0); h = String(h.dropLast(2)) }
                if !h.isEmpty { parts.insert(h, at: 0) }
                return parts.joined(separator: ",") + "," + last3
            }
            var parts: [String] = [], h = head
            while h.count > 3 { parts.insert(String(h.suffix(3)), at: 0); h = String(h.dropLast(3)) }
            if !h.isEmpty { parts.insert(h, at: 0) }
            return parts.joined(separator: ",") + "," + last3
        }
        switch cur {
        case "¥":
            let v = rng.int(300...250_000)
            return (Double(v), "¥" + group(v, indian: false))
        case "₹":
            let v = rng.int(120...250_000), c = rng.int(0...1) == 0 ? 0 : rng.int(1...99)
            return (Double(v) + Double(c) / 100, "₹" + group(v, indian: v >= 100_000) + String(format: ".%02d", c))
        case "€":
            // European style: 4.955,57 €
            let v = rng.int(2...9_999), c = rng.int(0...99)
            return (Double(v) + Double(c) / 100, group(v, indian: false).replacingOccurrences(of: ",", with: ".") + String(format: ",%02d €", c))
        default:
            let v = rng.int(2...9_999), c = rng.int(0...99)
            return (Double(v) + Double(c) / 100, cur + group(v, indian: false) + String(format: ".%02d", c))
        }
    }

    static func template(_ t: String, vendor: String, date: String, amount: String, rng: inout BenchCorpus.RNG) -> ([L], CGSize, DocKind) {
        switch t {
        case "receipt":
            return ([L(vendor, 54, bold: true, x: 60, y: 80), L("\(rng.int(10...999)) Market Road", 26, x: 60, y: 160),
                     L("Receipt No: \(rng.int(1000...9999))   Date: \(date)", 28, y: 240),
                     L("Item one            \(rng.int(10...99)).00", 28, y: 340), L("Item two            \(rng.int(10...99)).50", 28, y: 390),
                     L("Item three          \(rng.int(10...99)).00", 28, y: 440), L("Sub total", 28, y: 540),
                     L("TOTAL   \(amount)", 40, bold: true, y: 740), L("Thank you for shopping with us", 26, y: 860)],
                    CGSize(width: 1200, height: 1800), .receipt)
        case "invoice":
            return ([L(vendor, 48, bold: true, y: 100), L("\(rng.int(10...999)) Harbour Street, Suite \(rng.int(1...90))", 24, y: 170),
                     L("INVOICE", 56, bold: true, x: 560, y: 90), L("Invoice no. INV-\(rng.int(1000...9999))", 24, x: 560, y: 180),
                     L("Invoice date \(date)", 24, x: 560, y: 220), L("Bill to Example Customer", 26, y: 320),
                     L("Service fee", 26, y: 460), L("Support plan", 26, y: 510), L("Total \(amount)", 34, bold: true, x: 480, y: 700),
                     L("Thank you for your business", 22, y: 900)],
                    CGSize(width: 1275, height: 1650), .invoice)
        case "ticket":
            return ([L(vendor, 60, bold: true, y: 100), L("E-TICKET", 44, y: 200), L("BOM  →  DEL", 70, bold: true, y: 320),
                     L("Passenger   MEHTA/A", 34, y: 500), L("Date   \(date)", 34, y: 570), L("PNR   K\(rng.int(100...999))XQ", 34, y: 640),
                     L("Fare total   \(amount)", 38, bold: true, y: 760)],
                    CGSize(width: 1179, height: 1800), .ticket)
        default:
            return ([L("Payment successful", 56, bold: true, y: 140), L("Paid to \(vendor)", 40, y: 260), L(amount, 80, bold: true, y: 380),
                     L("\(date), 10:42", 32, y: 520), L("Ref \(rng.int(100000...999999))", 30, y: 580), L("Receipt", 30, y: 660)],
                    CGSize(width: 1179, height: 2000), .receipt)
        }
    }

    static func render(_ lines: [L], size: CGSize, ink: CGFloat) -> CGImage {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor(white: 0.98, alpha: 1).setFill(); CGRect(origin: .zero, size: size).fill()
        for l in lines {
            let attrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: l.size, weight: l.bold ? .bold : .regular),
                                                        .foregroundColor: NSColor(white: ink, alpha: 1)]
            NSAttributedString(string: l.text, attributes: attrs).draw(at: CGPoint(x: l.x * 1.5, y: size.height - l.y - l.size))
        }
        NSGraphicsContext.restoreGraphicsState()
        return rep.cgImage!
    }

    static let ci = CIContext(options: [.useSoftwareRenderer: false])

    static func degrade(_ img: CGImage, _ how: String, rng: inout BenchCorpus.RNG) -> CGImage {
        let input = CIImage(cgImage: img)
        let extent = input.extent
        let white = CIImage(color: CIColor(red: 0.97, green: 0.97, blue: 0.96)).cropped(to: extent)
        var out: CIImage
        switch how {
        case "blur": out = input.clampedToExtent().applyingGaussianBlur(sigma: 2.2).cropped(to: extent)
        case "skew":
            let a = (rng.double() < 0.5 ? -1 : 1) * (2.5 + rng.double() * 2) * .pi / 180
            out = input.transformed(by: CGAffineTransform(translationX: -extent.midX, y: -extent.midY).rotated(by: a)
                .translatedBy(x: 0, y: 0).concatenating(CGAffineTransform(translationX: extent.midX, y: extent.midY)))
                .composited(over: white).cropped(to: extent)
        case "lowres": out = input.transformed(by: CGAffineTransform(scaleX: 0.38, y: 0.38))
        case "photo":
            // The page on a table, turned a little, lit unevenly, as a 4032×3024 phone photo.
            let W: CGFloat = 4032, H: CGFloat = 3024
            let scale = H * 0.9 / extent.height
            let a = (rng.double() - 0.5) * 6 * .pi / 180
            let page = input.transformed(by: CGAffineTransform(translationX: -extent.midX, y: -extent.midY)
                .concatenating(CGAffineTransform(scaleX: scale, y: scale)).concatenating(CGAffineTransform(rotationAngle: a))
                .concatenating(CGAffineTransform(translationX: W / 2 + (rng.double() - 0.5) * 600, y: H / 2)))
            let table = CIImage(color: CIColor(red: 0.42, green: 0.30, blue: 0.20)).cropped(to: CGRect(x: 0, y: 0, width: W, height: H))
            let shade = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": CIVector(x: W * 0.3, y: H * 0.7), "inputRadius0": 300, "inputRadius1": 3200,
                "inputColor0": CIColor(red: 1, green: 1, blue: 1, alpha: 0), "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 0.45)])!.outputImage!
                .cropped(to: CGRect(x: 0, y: 0, width: W, height: H))
            out = shade.composited(over: page.composited(over: table)).applyingGaussianBlur(sigma: 0.8).cropped(to: CGRect(x: 0, y: 0, width: W, height: H))
        default: out = input
        }
        return ci.createCGImage(out, from: out.extent.integral) ?? img
    }

    static func faintSignPhoto(_ text: String, contrast: Double, size: Double, rng: inout BenchCorpus.RNG) -> CGImage {
        let W = 4032, H = 3024
        let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let base = 0.35 + rng.double() * 0.3
        let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [CGColor(red: base, green: base * 0.9, blue: base * 0.8, alpha: 1),
                                                                                  CGColor(red: base * 1.3, green: base * 1.3, blue: base * 1.4, alpha: 1)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: H), options: [])
        for _ in 0..<12 {
            ctx.setFillColor(CGColor(red: rng.double(), green: rng.double(), blue: rng.double(), alpha: 0.5))
            ctx.fill(CGRect(x: rng.int(0...W), y: rng.int(0...H / 2), width: rng.int(100...900), height: rng.int(100...700)))
        }
        // The sign: a panel a little lighter than the scene, with text `contrast` lighter than the panel.
        let panel = CGRect(x: rng.int(400...2400), y: rng.int(1400...2400), width: Int(size * Double(text.count) * 0.75 + 120), height: Int(size * 2))
        let p = 0.4 + rng.double() * 0.2
        ctx.setFillColor(CGColor(red: p, green: p, blue: p, alpha: 1)); ctx.fill(panel)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        let ink = NSColor(white: min(1, p + contrast), alpha: 1)
        NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: ink])
            .draw(at: CGPoint(x: panel.minX + 60, y: panel.minY + size * 0.45))
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()!
    }

    static func writeJPEG(_ img: CGImage, to url: URL, quality: Double, camera: Bool) throws {
        guard let d = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        var props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        if camera { props[kCGImagePropertyTIFFDictionary] = [kCGImagePropertyTIFFMake: "Apple", kCGImagePropertyTIFFModel: "iPhone"] }
        CGImageDestinationAddImage(d, img, props as CFDictionary)
        guard CGImageDestinationFinalize(d) else { throw CocoaError(.fileWriteUnknown) }
    }

    static func writePNG(_ img: CGImage, to url: URL) throws {
        guard let d = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(d, img, nil)
        guard CGImageDestinationFinalize(d) else { throw CocoaError(.fileWriteUnknown) }
    }

    static func writePDF(_ img: CGImage, to url: URL) throws {
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { throw CocoaError(.fileWriteUnknown) }
        ctx.beginPDFPage(nil)
        let s = min(box.width / CGFloat(img.width), box.height / CGFloat(img.height))
        let w = CGFloat(img.width) * s, h = CGFloat(img.height) * s
        ctx.draw(img, in: CGRect(x: (box.width - w) / 2, y: (box.height - h) / 2, width: w, height: h))
        ctx.endPDFPage(); ctx.closePDF()
    }

    // MARK: Evaluation

    public struct Outcome: Sendable {
        var label: Label
        var name: String
        var who: Bool, date: Bool, amount: Bool, kind: Bool
        /// The name equals the one Sift would give with every field right (sender, date, amount, kind).
        var nameRight = false
        var got: [String: String] = [:]
        /// Faint-sign photos: the gate let OCR run / accurate OCR read the sign.
        var gate: Bool?, signRead: Bool?
        var ms: Double
    }

    static func norm(_ s: String) -> String { s.lowercased().filter { $0.isLetter || $0.isNumber } }

    static func value(_ amount: String?) -> Double? {
        guard let a = amount else { return nil }
        return Double(a.filter { $0.isNumber || $0 == "." })
    }

    /// Read, analyse and name one file with the current strategy (no cache, no index).
    static func evaluate(_ l: Label, in folder: URL) async -> Outcome {
        let u = folder.appendingPathComponent(l.file)
        let t0 = DispatchTime.now().uptimeNanoseconds
        let x = await Extractor.extract(u)
        let ms = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e6
        var a = Analyzer.analyze(x)
        a.sceneLabels = x.imageLabels
        let name = Namer.name(for: a, original: u, settings: Settings())
        if let sign = l.sign {
            let read = norm(x.text).contains(norm(sign))
            var gate = false
            if let src = CGImageSourceCreateWithURL(u as CFURL, nil),
               let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 2400,
                                                                      kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) {
                gate = Extractor.mayHaveText(cg)
            }
            return Outcome(label: l, name: name, who: true, date: true, amount: true, kind: true, gate: gate, signRead: read, ms: ms)
        }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; f.timeZone = .current
        let who = a.who.map { w in let n = norm(w), v = norm(l.who); return n.count >= 4 && (n.contains(v) || v.contains(n)) } ?? false
        let date = a.date.map { f.string(from: $0) == l.date } ?? false
        let amount = value(a.amount).map { abs($0 - l.amount) < 0.01 } ?? false && (a.amount?.contains(l.currency) ?? false)
        var truth = a
        truth.kind = DocKind(rawValue: l.kind) ?? a.kind
        truth.who = l.who
        truth.date = f.date(from: l.date)
        truth.amount = Format.money(l.amount, symbol: l.currency)
        truth.doubts = []
        truth.confidence = 1
        let expected = Namer.name(for: truth, original: u, settings: Settings())
        if ProcessInfo.processInfo.environment["SIFT_ACC_DEBUG"] != nil, !(who && date && amount) {
            print("ACC", OCRStrategy.current.rawValue, l.file, l.template, l.degradation, "| who", a.who ?? "-", "want", l.who, "| date", a.date.map(f.string) ?? "-", "want", l.date,
                  "| amount", a.amount ?? "-", "want", l.currency, l.amount)
        }
        var o = Outcome(label: l, name: name, who: who, date: date, amount: amount, kind: a.kind.rawValue == l.kind, gate: nil, signRead: nil, ms: ms)
        o.nameRight = name == expected
        o.got = ["who": a.who ?? "", "date": a.date.map(f.string) ?? "", "amount": a.amount ?? "", "kind": a.kind.rawValue, "name": name, "expected": expected, "text": x.text]
        return o
    }

    /// Field and name accuracy by degradation, currency and template.
    static func breakdown(_ outs: [Outcome]) -> String {
        func table(_ title: String, _ key: (Outcome) -> String, _ order: [String]) -> String {
            var t = "### \(title)\n\n| \(title.lowercased()) | files | sender | date | amount | kind | name |\n|---|---:|---:|---:|---:|---:|---:|\n"
            for k in order + ["all"] {
                let o = k == "all" ? outs : outs.filter { key($0) == k }
                guard !o.isEmpty else { continue }
                func p(_ f: (Outcome) -> Bool) -> String { String(format: "%d (%.0f%%)", o.filter(f).count, 100 * Double(o.filter(f).count) / Double(o.count)) }
                t += "| \(k) | \(o.count) | \(p { $0.who }) | \(p { $0.date }) | \(p { $0.amount }) | \(p { $0.kind }) | \(p { $0.nameRight }) |\n"
            }
            return t + "\n"
        }
        return table("Degradation", { $0.label.degradation }, degradations)
            + table("Currency", { $0.label.currency }, ["₹", "€", "¥", "$", "£"])
            + table("Template", { $0.label.template }, templates)
    }

    public static func run(_ folder: URL, strategies: [OCRStrategy], log: (String) -> Void) async throws -> String {
        let labels = try make(in: folder)
        let docs = labels.filter { $0.sign == nil }
        var report = "## OCR strategies on \(docs.count) labelled documents\n\n"
        report += "| strategy | name same as accurate | sender | date | amount | kind | fields lost vs accurate | fields gained | OCR wall s |\n|---|---:|---:|---:|---:|---:|---:|---:|---:|\n"
        var reference: [String: Outcome] = [:]
        var detail = ""
        for s in [OCRStrategy.accurate] + strategies.filter({ $0 != .accurate }) {
            OCRStrategy.current = s
            log("OCR strategy \(s.rawValue)…")
            let t0 = DispatchTime.now().uptimeNanoseconds
            let outs = await withTaskGroup(of: Outcome.self) { g in
                for l in docs { g.addTask { await evaluate(l, in: folder) } }
                var r: [Outcome] = []
                for await o in g { r.append(o) }
                return r
            }
            let wall = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e9
            if s == .accurate { for o in outs { reference[o.label.file] = o } }
            var same = 0, lost = 0, gained = 0
            for o in outs {
                guard let r = reference[o.label.file] else { continue }
                if r.name == o.name { same += 1 } else if s != .accurate {
                    detail += "| \(s.rawValue) | \(o.label.file) | \(o.label.template)/\(o.label.degradation) | \(r.name) | \(o.name) |\n"
                }
                for (a, b) in [(r.who, o.who), (r.date, o.date), (r.amount, o.amount), (r.kind, o.kind)] {
                    if a && !b { lost += 1 }
                    if !a && b { gained += 1 }
                }
            }
            func pct(_ k: KeyPath<Outcome, Bool>) -> String { String(format: "%.0f%%", 100 * Double(outs.filter { $0[keyPath: k] }.count) / Double(outs.count)) }
            report += "| \(s.rawValue) | \(same)/\(outs.count) | \(pct(\.who)) | \(pct(\.date)) | \(pct(\.amount)) | \(pct(\.kind)) | \(lost) | \(gained) | \(String(format: "%.1f", wall)) |\n"
            if s == .accurate {
                // Accuracy of the shipped behaviour by degradation.
                var by = breakdown(outs)
                if let path = ProcessInfo.processInfo.environment["SIFT_ACC_OUT"] {
                    let rows = outs.sorted { $0.label.file < $1.label.file }.map { o -> [String: String] in
                        var r = o.got
                        r["file"] = o.label.file; r["template"] = o.label.template; r["degradation"] = o.label.degradation; r["currency"] = o.label.currency
                        for (k, v) in [("whoOK", o.who), ("dateOK", o.date), ("amountOK", o.amount), ("kindOK", o.kind), ("nameOK", o.nameRight)] { r[k] = v ? "1" : "0" }
                        return r
                    }
                    try? JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: path))
                }
                by = "\n" + by
                detail = by + "\n### Names that differ from accurate\n\n| strategy | file | set | accurate | strategy |\n|---|---|---|---|---|\n"
            }
        }
        OCRStrategy.current = .accurate
        // Faint signs: does the "no text detected" rule drop text that accurate OCR would have read?
        let signs = labels.filter { $0.sign != nil }
        var faint = "\n## Faint signs in photos (\(signs.count) photos)\n\n| contrast, text size | photos | text gate let OCR run | sign read with the gate (0.2.1 round 1) | sign read without it (shipped) |\n|---|---:|---:|---:|---:|\n"
        var gated: [String: Outcome] = [:]
        Extractor.useTextGate = true
        for l in signs { gated[l.file] = await evaluate(l, in: folder) }
        Extractor.useTextGate = false
        var ungated: [String: Outcome] = [:]
        for l in signs { ungated[l.file] = await evaluate(l, in: folder) }
        for d in Array(Set(signs.map(\.degradation))).sorted() {
            let ls = signs.filter { $0.degradation == d }
            let kept = ls.filter { (gated[$0.file]?.gate ?? false) }.count
            let read = ls.filter { gated[$0.file]?.signRead == true }.count
            let readUngated = ls.filter { ungated[$0.file]?.signRead == true }.count
            faint += "| \(d) | \(ls.count) | \(kept) | \(read) | \(readUngated) |\n"
        }
        return report + detail + faint
    }
}
