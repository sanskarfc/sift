import Foundation
import AppKit
import ImageIO
import UniformTypeIdentifiers

/// A deterministic, synthetic corpus of ~500 messy files for `sift bench`: text and scanned PDFs, screenshots,
/// photos with EXIF, receipts, Office documents, archives, audio, plain text and duplicates.
/// Every name, company and amount is made up.
public enum BenchCorpus {
    typealias L = Samples.Line

    /// Seeded generator so every run builds the same files.
    struct RNG {
        var s: UInt64
        mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s >> 33 }
        mutating func int(_ r: ClosedRange<Int>) -> Int { r.lowerBound + Int(next() % UInt64(r.count)) }
        mutating func pick<T>(_ a: [T]) -> T { a[int(0...a.count - 1)] }
        mutating func double() -> Double { Double(next() % 1_000_000) / 1_000_000 }
    }

    static let vendors = ["Nimbus Cloud Services", "Brightwave Energy", "Daily Basket", "Skyline Mobile", "Harbourview Hotel",
                          "Indus Airways", "Sakura Air", "Lumen Studio", "Northwind Traders", "Contoso Bank", "Fabrikam Insurance",
                          "Orchid Telecom", "Riverbend Water", "Tailspin Toys", "Woodgrove Credit", "Alpine Rail", "Coho Winery",
                          "Blue Yonder Airlines", "Margie's Travel", "Proseware Inc"]
    static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    static let currency = ["$", "₹", "€", "£"]
    static let messyPDFNames = ["document", "download", "scan", "file", "invoice", "statement", "print", "untitled", "doc", "attachment"]

    /// Build the corpus in `folder` (created; must be empty or missing). Returns the files made.
    @discardableResult
    public static func make(in folder: URL, count: Int = 500) throws -> [URL] {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        var rng = RNG(s: 0x5EED)
        var out: [URL] = []
        var used = Set<String>()
        func unique(_ name: String) -> URL {
            var n = name, i = 1
            let ext = (name as NSString).pathExtension, stem = (name as NSString).deletingPathExtension
            while used.contains(n.lowercased()) { i += 1; n = "\(stem) (\(i)).\(ext)" }
            used.insert(n.lowercased())
            return folder.appendingPathComponent(n)
        }
        func date() -> (d: Int, m: Int, y: Int) { (rng.int(1...28), rng.int(1...12), rng.pick([2025, 2026])) }
        func amount() -> String {
            let v = Double(rng.int(5...250_000)) / 100
            return String(format: "%.2f", v).replacingOccurrences(of: #"(\d)(?=(\d{3})+\.)"#, with: "$1,", options: .regularExpression)
        }

        // Share of each kind, scaled to `count`.
        let n = { (share: Double) in max(1, Int((Double(count) * share).rounded())) }

        // 1. Text PDFs (invoices, bills, statements, letters, payslips), 1–4 pages.
        for _ in 0..<n(0.24) {
            let v = rng.pick(vendors), d = date(), cur = rng.pick(currency), amt = amount()
            let kind = rng.pick(["INVOICE", "Electricity Bill", "Account Statement", "Payslip", "Booking confirmation", "Offer letter", "E-TICKET"])
            var page1: [L] = [
                L(v, 20, bold: true, y: 60), L("\(rng.int(10...999)) Market St, Suite \(rng.int(1...900))", 10, y: 88),
                L(kind, 26, bold: true, x: 360, y: 56),
                L("No. \(String(v.prefix(3)).uppercased())-\(d.y)-\(rng.int(1000...9999))", 10, x: 360, y: 100),
                L("Date \(String(format: "%02d", d.d)) \(months[d.m - 1]) \(d.y)", 10, x: 360, y: 116),
                L("Billed to Example Customer", 11, y: 170),
            ]
            for row in 0..<rng.int(3...12) {
                page1.append(L("Line item \(row + 1) — service \(rng.int(1...99))", 11, y: CGFloat(230 + row * 22)))
                page1.append(L("\(cur)\(amount())", 11, x: 470, y: CGFloat(230 + row * 22)))
            }
            page1.append(L("Total", 12, bold: true, x: 360, y: 560)); page1.append(L("\(cur)\(amt)", 12, bold: true, x: 470, y: 560))
            var pages = [page1]
            for p in 1..<rng.int(1...4) {
                pages.append((0..<30).map { L("Terms page \(p + 1), clause \($0 + 1): the parties agree to the schedule above.", 10, y: CGFloat(60 + $0 * 22)) })
            }
            let name = rng.double() < 0.5 ? "\(rng.pick(messyPDFNames))\(rng.int(0...3) == 0 ? "" : "_\(rng.int(1...9999))").pdf" : "\(rng.pick(messyPDFNames)) (\(rng.int(1...40))).pdf"
            out.append(try pdf(unique(name), pages))
        }

        // 2. Scanned PDFs: a page image with no text layer (needs OCR).
        for _ in 0..<n(0.08) {
            let v = rng.pick(vendors), d = date(), cur = rng.pick(currency)
            let lines = [L(v.uppercased(), 60, bold: true, y: 120), L("RECEIPT", 44, y: 220),
                         L("Date \(String(format: "%02d/%02d/%d", d.d, d.m, d.y))", 34, y: 320),
                         L("Item A        \(cur)\(amount())", 34, y: 420), L("Item B        \(cur)\(amount())", 34, y: 480),
                         L("TOTAL         \(cur)\(amount())", 44, bold: true, y: 600), L("Thank you for your purchase", 30, y: 720)]
            out.append(try scannedPDF(unique("scan\(String(format: "%04d", rng.int(1...9999))).pdf"), lines))
        }

        // 3. Screenshots (retina size, flagged as screen captures).
        for _ in 0..<n(0.14) {
            let d = date()
            let lines = [L(rng.pick(["Flight status", "Order confirmed", "Payment received", "Your booking", "Settings", "Inbox"]), 64, bold: true, y: 100),
                         L("\(rng.pick(vendors)) · ref \(rng.int(100000...999999))", 40, y: 200),
                         L("Amount \(rng.pick(currency))\(amount())", 40, y: 280), L("\(String(format: "%02d", d.d)) \(months[d.m - 1]) \(d.y)", 36, y: 360)]
            let name = "Screenshot \(d.y)-\(String(format: "%02d-%02d", d.m, d.d)) at \(String(format: "%02d.%02d.%02d", rng.int(0...23), rng.int(0...59), rng.int(0...59))).png"
            let u = try Samples.image(unique(name), size: CGSize(width: 2880, height: 1800), background: NSColor(white: 0.97, alpha: 1), lines)
            _ = "1".withCString { v in setxattr(u.path, "com.apple.metadata:kMDItemIsScreenCapture", v, 1, 0, 0) }
            out.append(u)
        }

        // 4. Photos: camera-size JPEGs with EXIF date and GPS.
        var photos: [URL] = []
        for _ in 0..<n(0.16) {
            let d = date()
            let u = try photo(unique("IMG_\(rng.int(1000...9999)).JPG"), rng: &rng, date: d, gps: rng.double() < 0.7)
            photos.append(u); out.append(u)
        }

        // 5. Receipt and ticket photos (text in an image).
        for _ in 0..<n(0.08) {
            let v = rng.pick(vendors), d = date(), cur = rng.pick(currency)
            let lines = [L(v.uppercased(), 54, bold: true, x: 120, y: 80), L("Bill No: \(rng.int(1000...9999))   Date: \(String(format: "%02d/%02d/%d", d.d, d.m, d.y))", 28, y: 240),
                         L("Item one             \(amount())", 28, y: 340), L("Item two             \(amount())", 28, y: 390),
                         L("Sub total            \(amount())", 28, y: 540), L("TOTAL            \(cur)\(amount())", 40, bold: true, y: 740)]
            out.append(try Samples.image(unique("IMG_\(rng.int(1000...9999)).JPG"), size: CGSize(width: 1200, height: 1800), background: NSColor(white: 0.96, alpha: 1), lines))
        }

        // 6. Office documents.
        for i in 0..<n(0.08) {
            let v = rng.pick(vendors), d = date()
            switch i % 3 {
            case 0:
                let paras = ["\(v)", "Agreement", "This agreement is made on \(d.d) \(months[d.m - 1]) \(d.y) between the parties.",
                             "The parties hereby agree to the terms and conditions below."] + (0..<rng.int(5...40)).map { "Clause \($0 + 1). Governing law and schedule item \($0)." }
                out.append(try docx(unique("\(rng.pick(["Untitled", "Document", "draft", "contract_final"])).docx"), paragraphs: paras))
            case 1:
                let rows = [["Date", "Description", "Amount"]] + (0..<rng.int(5...60)).map { _ in ["\(d.y)-\(String(format: "%02d", d.m))-\(String(format: "%02d", rng.int(1...28)))", rng.pick(vendors), String(rng.int(1...9999))] }
                out.append(try xlsx(unique("\(rng.pick(["Book1", "expenses", "export", "data"])).xlsx"), rows: rows))
            default:
                let slides = (0..<rng.int(3...15)).map { ["Quarterly review \($0 + 1)", "\(v) results for \(months[d.m - 1]) \(d.y)"] }
                out.append(try pptx(unique("\(rng.pick(["Presentation1", "deck", "slides final"])).pptx"), slides: slides))
            }
        }

        // 7. Archives and installers.
        for i in 0..<n(0.04) {
            if i % 3 == 2 {
                let u = unique("Setup-\(rng.int(1...9)).\(rng.int(0...9)).dmg")
                try Data(repeating: 0x42, count: 4096 * rng.int(1...64)).write(to: u); out.append(u)
            } else {
                let u = unique("\(rng.pick(["archive", "brand-assets-final", "files", "export"]))\(rng.int(1...99)).zip")
                try Zip.write((0..<rng.int(2...10)).map { Zip.Entry(name: "f\($0).txt", data: Data(String(repeating: "data \($0) ", count: 200).utf8)) }, to: u)
                out.append(u)
            }
        }

        // 8. Audio (WAV).
        for _ in 0..<n(0.04) {
            out.append(try wav(unique("\(rng.pick(["New Recording", "audio", "voice memo", "track"])) \(rng.int(1...99)).wav"), seconds: Double(rng.int(1...4))))
        }

        // 9. Plain and rich text.
        for i in 0..<n(0.08) {
            let v = rng.pick(vendors), d = date()
            let body = "Dear Example,\nThank you for your order with \(v) on \(d.d) \(months[d.m - 1]) \(d.y).\nTotal \(rng.pick(currency))\(amount())\nKind regards,\n\(v)"
            let exts = ["txt", "md", "csv", "json", "rtf", "html"]
            let ext = exts[i % exts.count]
            let u = unique("\(rng.pick(["notes", "untitled", "export", "readme", "page"]))\(rng.int(1...99)).\(ext)")
            switch ext {
            case "csv": try ((0..<50).map { "\($0),\(v),\(amount())" }.joined(separator: "\n")).write(to: u, atomically: true, encoding: .utf8)
            case "json": try "{\"vendor\": \"\(v)\", \"total\": \"\(amount())\"}".write(to: u, atomically: true, encoding: .utf8)
            case "rtf":
                let a = NSAttributedString(string: body)
                try a.rtf(from: NSRange(location: 0, length: a.length), documentAttributes: [:])?.write(to: u)
            case "html": try "<html><body><h1>\(v)</h1><p>\(body.replacingOccurrences(of: "\n", with: "<br>"))</p></body></html>".write(to: u, atomically: true, encoding: .utf8)
            default: try body.write(to: u, atomically: true, encoding: .utf8)
            }
            out.append(u)
        }

        // 10. Duplicates: identical copies and resized photos (fill to `count`).
        var i = 0
        while out.count < count {
            let src = i % 2 == 0 ? out[(i * 7) % out.count] : photos[(i * 3) % photos.count]
            if i % 2 == 0 || src.pathExtension != "JPG" {
                let u = unique(src.deletingPathExtension().lastPathComponent + " copy." + src.pathExtension)
                try fm.copyItem(at: src, to: u); out.append(u)
            } else {
                out.append(try resized(src, to: unique(src.deletingPathExtension().lastPathComponent + "-small.jpg"), maxPixel: 1600))
            }
            i += 1
        }
        return out
    }

    // MARK: Writers

    static func pdf(_ url: URL, _ pages: [[L]]) throws -> URL {
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { throw CocoaError(.fileWriteUnknown) }
        for lines in pages {
            ctx.beginPDFPage(nil)
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            for l in lines { NSAttributedString(string: l.text, attributes: Samples.attrs(l)).draw(at: CGPoint(x: l.x, y: box.height - l.y - l.size)) }
            NSGraphicsContext.restoreGraphicsState()
            ctx.endPDFPage()
        }
        ctx.closePDF()
        return url
    }

    static func scannedPDF(_ url: URL, _ lines: [L]) throws -> URL {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("sift-bench-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: tmp) }
        _ = try Samples.image(tmp, size: CGSize(width: 1275, height: 1650), background: NSColor(white: 0.93, alpha: 1), lines)
        guard let src = CGImageSourceCreateWithURL(tmp as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { throw CocoaError(.fileWriteUnknown) }
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { throw CocoaError(.fileWriteUnknown) }
        ctx.beginPDFPage(nil); ctx.draw(img, in: box); ctx.endPDFPage(); ctx.closePDF()
        return url
    }

    static func photo(_ url: URL, rng: inout RNG, date d: (d: Int, m: Int, y: Int), gps: Bool) throws -> URL {
        let w = 4032, h = 3024
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw CocoaError(.fileWriteUnknown) }
        let top = CGColor(red: rng.double() * 0.5, green: 0.5 + rng.double() * 0.4, blue: 0.7 + rng.double() * 0.3, alpha: 1)
        let bottom = CGColor(red: 0.6 + rng.double() * 0.4, green: 0.5 + rng.double() * 0.3, blue: rng.double() * 0.4, alpha: 1)
        if let g = CGGradient(colorsSpace: cs, colors: [bottom, top] as CFArray, locations: [0, 1]) {
            ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: h), options: [])
        }
        for _ in 0..<rng.int(8...30) {
            ctx.setFillColor(CGColor(red: rng.double(), green: rng.double(), blue: rng.double(), alpha: 0.4 + rng.double() * 0.6))
            let r = CGRect(x: rng.int(0...w), y: rng.int(0...h / 2), width: rng.int(80...1200), height: rng.int(80...900))
            if rng.int(0...1) == 0 { ctx.fillEllipse(in: r) } else { ctx.fill(r) }
        }
        guard let img = ctx.makeImage(), let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        var props: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.85,
            kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: "Apple", kCGImagePropertyTIFFModel: "iPhone"],
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: String(format: "%04d:%02d:%02d 1%d:2%d:00", d.y, d.m, d.d, rng.int(0...9), rng.int(0...9))],
        ]
        if gps {
            let places = [(35.68, 139.69), (19.07, 72.87), (51.50, -0.12), (40.71, -74.0), (28.61, 77.20), (48.85, 2.35)]
            let p = rng.pick(places)
            props[kCGImagePropertyGPSDictionary] = [kCGImagePropertyGPSLatitude: abs(p.0), kCGImagePropertyGPSLatitudeRef: p.0 < 0 ? "S" : "N",
                                                    kCGImagePropertyGPSLongitude: abs(p.1), kCGImagePropertyGPSLongitudeRef: p.1 < 0 ? "W" : "E"]
        }
        CGImageDestinationAddImage(dest, img, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
        return url
    }

    static func resized(_ src: URL, to url: URL, maxPixel: Int) throws -> URL {
        guard let s = CGImageSourceCreateWithURL(src as CFURL, nil),
              let img = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maxPixel] as CFDictionary),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(dest, img, CGImageSourceCopyPropertiesAtIndex(s, 0, nil))
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
        return url
    }

    static func wav(_ url: URL, seconds: Double) throws -> URL {
        let rate = 16_000, n = Int(Double(rate) * seconds)
        var d = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 2)) }
        d.append(Data("RIFF".utf8)); u32(UInt32(36 + n * 2)); d.append(Data("WAVEfmt ".utf8))
        u32(16); u16(1); u16(1); u32(UInt32(rate)); u32(UInt32(rate * 2)); u16(2); u16(16)
        d.append(Data("data".utf8)); u32(UInt32(n * 2))
        for i in 0..<n { u16(UInt16(bitPattern: Int16(sin(Double(i) * 2 * .pi * 440 / Double(rate)) * 8000))) }
        try d.write(to: url)
        return url
    }

    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }
    static let types = #"<?xml version="1.0" encoding="UTF-8"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"></Types>"#

    static func docx(_ url: URL, paragraphs: [String]) throws -> URL {
        let body = paragraphs.map { "<w:p><w:r><w:t>\(esc($0))</w:t></w:r></w:p>" }.joined()
        let doc = #"<?xml version="1.0" encoding="UTF-8"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>"# + body + "</w:body></w:document>"
        try Zip.write([.init(name: "[Content_Types].xml", data: Data(types.utf8)), .init(name: "word/document.xml", data: Data(doc.utf8))], to: url)
        return url
    }

    static func xlsx(_ url: URL, rows: [[String]]) throws -> URL {
        var shared: [String] = [], xmlRows = ""
        for (r, row) in rows.enumerated() {
            var cells = ""
            for (c, v) in row.enumerated() {
                let ref = String(UnicodeScalar(65 + c)!) + String(r + 1)
                if Double(v) != nil { cells += "<c r=\"\(ref)\"><v>\(v)</v></c>" } else { shared.append(v); cells += "<c r=\"\(ref)\" t=\"s\"><v>\(shared.count - 1)</v></c>" }
            }
            xmlRows += "<row r=\"\(r + 1)\">\(cells)</row>"
        }
        let sheet = #"<?xml version="1.0" encoding="UTF-8"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>"# + xmlRows + "</sheetData></worksheet>"
        let sst = #"<?xml version="1.0" encoding="UTF-8"?><sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">"# + shared.map { "<si><t>\(esc($0))</t></si>" }.joined() + "</sst>"
        try Zip.write([.init(name: "[Content_Types].xml", data: Data(types.utf8)), .init(name: "xl/sharedStrings.xml", data: Data(sst.utf8)),
                       .init(name: "xl/worksheets/sheet1.xml", data: Data(sheet.utf8))], to: url)
        return url
    }

    static func pptx(_ url: URL, slides: [[String]]) throws -> URL {
        var entries: [Zip.Entry] = [.init(name: "[Content_Types].xml", data: Data(types.utf8))]
        for (i, paras) in slides.enumerated() {
            let body = paras.map { "<a:p><a:r><a:t>\(esc($0))</a:t></a:r></a:p>" }.joined()
            let xml = #"<?xml version="1.0" encoding="UTF-8"?><p:sld xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main"><p:cSld><p:spTree><p:sp><p:txBody>"# + body + "</p:txBody></p:sp></p:spTree></p:cSld></p:sld>"
            entries.append(.init(name: "ppt/slides/slide\(i + 1).xml", data: Data(xml.utf8)))
        }
        try Zip.write(entries, to: url)
        return url
    }
}
