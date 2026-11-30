import Foundation
import AppKit
import PDFKit
import Vision
import ImageIO
import AVFoundation
import UniformTypeIdentifiers

/// One line of text and where it sits on its page.
public struct TextLine: Hashable, Sendable {
    public var text: String
    /// Normalized, origin top-left.
    public var box: CGRect
    public var page: Int
    public init(text: String, box: CGRect, page: Int) { self.text = text; self.box = box; self.page = page }
}

/// Raw facts read out of a file before any interpretation.
public struct Extraction: Sendable {
    public var url: URL
    public var type: UTType?
    public var lines: [TextLine] = []
    public var imageLabels: [String] = []
    public var pageCount = 0
    public var pixelSize: CGSize?
    public var isScreenCapture = false
    public var cameraMake: String?
    public var captureDate: Date?
    public var location: (lat: Double, lon: Double)?
    public var duration: Double?
    public var mediaTitle: String?
    public var mediaArtist: String?
    public var transcript: String?

    public var text: String { lines.map(\.text).joined(separator: "\n") }
    public var hasText: Bool { lines.contains { $0.text.count > 2 } }

    public init(url: URL) {
        self.url = url
        self.type = UTType(filenameExtension: url.pathExtension.lowercased())
    }
}

public enum Extractor {
    static let textLimit = 6000

    public static func extract(_ url: URL) async -> Extraction {
        var x = Extraction(url: url)
        if IWorkReader.isIWork(url) { await IWorkReader.read(url, into: &x); return x }
        if let office = Perf.measure("extract.office", { OfficeReader.read(url) }), office.lines.contains(where: { $0.text.count > 2 }) {
            x.lines = office.lines; x.pageCount = office.pages
            return x
        }
        guard let type = x.type else { return x }
        if type.conforms(to: .pdf) {
            readPDF(url, into: &x)
        } else if type.conforms(to: .image) {
            await readImage(url, into: &x)
        } else if type.conforms(to: .audiovisualContent) {
            await Perf.measure("extract.media") { await readMedia(url, into: &x) }
        } else if type.conforms(to: .plainText) || type.conforms(to: .sourceCode) || type.conforms(to: .json) || type.conforms(to: .commaSeparatedText) {
            Perf.measure("extract.text") { readPlainText(url, into: &x) }
        } else if ["rtf", "rtfd", "doc", "docx", "odt", "html", "htm", "webarchive"].contains(url.pathExtension.lowercased()) {
            Perf.measure("extract.richText") { readRichText(url, into: &x) }
        }
        return x
    }

    // MARK: PDF

    static func readPDF(_ url: URL, into x: inout Extraction) {
        guard let doc = Perf.measure("extract.pdfOpen", { PDFDocument(url: url) }) else { return }
        readPDF(doc, into: &x)
    }

    static func readPDF(_ doc: PDFDocument, into x: inout Extraction) {
        x.pageCount = doc.pageCount
        var total = 0
        Perf.measure("extract.pdfText") {
        for i in 0..<min(doc.pageCount, 3) {
            guard let page = doc.page(at: i) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            guard bounds.width > 0, bounds.height > 0 else { continue }
            if let sel = page.selection(for: bounds) {
                for line in sel.selectionsByLine() {
                    guard let s = line.string?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { continue }
                    let b = line.bounds(for: page)
                    let r = CGRect(x: (b.minX - bounds.minX) / bounds.width,
                                   y: 1 - (b.maxY - bounds.minY) / bounds.height,
                                   width: b.width / bounds.width, height: b.height / bounds.height)
                    x.lines.append(TextLine(text: s, box: r, page: i))
                    total += s.count
                }
            }
            if total > textLimit { break }
        }
        }
        x.lines = Indic.fixVisualOrder(x.lines)
        // Scanned PDF: no text layer — render and OCR the first page.
        if !x.hasText, let page = doc.page(at: 0) {
            let img = Perf.measure("extract.pdfRender") { page.thumbnail(of: CGSize(width: 1800, height: 1800), for: .mediaBox) }
            if let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                x.lines = Perf.measure("extract.ocr") { ocr(cg, page: 0) }
            }
        }
    }

    // MARK: Images

    static func readImage(_ url: URL, into x: inout Extraction) async {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return }
        if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
            let w = props[kCGImagePropertyPixelWidth] as? Double ?? 0
            let h = props[kCGImagePropertyPixelHeight] as? Double ?? 0
            x.pixelSize = CGSize(width: w, height: h)
            if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
                x.cameraMake = tiff[kCGImagePropertyTIFFMake] as? String
            }
            if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
                if let s = exif[kCGImagePropertyExifDateTimeOriginal] as? String { x.captureDate = exifDate(s) }
                if let comment = exif[kCGImagePropertyExifUserComment] as? String, comment.lowercased().contains("screenshot") {
                    x.isScreenCapture = true
                }
            }
            if let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any],
               var lat = gps[kCGImagePropertyGPSLatitude] as? Double, var lon = gps[kCGImagePropertyGPSLongitude] as? Double {
                if (gps[kCGImagePropertyGPSLatitudeRef] as? String) == "S" { lat = -lat }
                if (gps[kCGImagePropertyGPSLongitudeRef] as? String) == "W" { lon = -lon }
                x.location = (lat, lon)
            }
        }
        x.isScreenCapture = x.isScreenCapture || hasScreenCaptureFlag(url)
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                     kCGImageSourceThumbnailMaxPixelSize: 2400,
                                     kCGImageSourceCreateThumbnailWithTransform: true]
        guard let cg = Perf.measure("extract.imageDecode", { CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) }) else { return }
        x.pageCount = 1
        let read = Perf.measure("extract.ocr") { ocr(cg, page: 0) }
        x.lines = Perf.measure("extract.ocrRecheck") { recheckAmounts(read, in: cg) }
        x.imageLabels = Perf.measure("extract.classify") { classify(cg) }
    }

    static func hasScreenCaptureFlag(_ url: URL) -> Bool {
        let name = "com.apple.metadata:kMDItemIsScreenCapture"
        let len = getxattr(url.path, name, nil, 0, 0, 0)
        return len > 0
    }

    static func exifDate(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return f.date(from: s)
    }

    /// Vision OCR, merged into visual rows so labels and values on one row stay together.
    public static func ocr(_ image: CGImage, page: Int) -> [TextLine] {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = true
        req.automaticallyDetectsLanguage = true
        // Devanagari once macOS can read it: ask for it alongside English (checked at run time).
        if let indic = indicOCR { req.recognitionLanguages = indic }
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([req])
        let obs = (req.results ?? []).compactMap { o -> TextLine? in
            guard let t = o.topCandidates(1).first?.string, !t.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            let b = o.boundingBox
            return TextLine(text: t, box: CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height), page: page)
        }
        return mergeRows(obs)
    }

    static let indicOCR: [String]? = {
        let langs = Lexicon.ocrLanguages()
        let indic = langs.filter { $0.hasPrefix("hi") || $0.hasPrefix("mr") }
        return indic.isEmpty ? nil : ["en-US"] + indic
    }()

    static let moneyLabels = ["total", "price", "amount", "fare", "paid", "payable", "due", "net pay"]

    /// OCR often swallows a currency sign into the digits (₹4,998 → "24,998"). For labelled amount lines with no
    /// sign, read just that line again without language correction; if a sign shows up, mark it with ¤
    /// so the analyzer applies the document's currency.
    static func recheckAmounts(_ lines: [TextLine], in image: CGImage) -> [TextLine] {
        let W = CGFloat(image.width), H = CGFloat(image.height)
        return lines.map { line in
            let low = line.text.lowercased()
            guard moneyLabels.contains(where: { low.contains($0) }),
                  Parse.amount(in: line.text) == nil,
                  line.text.range(of: #"\d[\d,]*(\.\d{2})?\s*$"#, options: .regularExpression) != nil else { return line }
            let r = CGRect(x: line.box.minX * W - 12, y: line.box.minY * H - 12, width: line.box.width * W + 24, height: line.box.height * H + 24)
                .intersection(CGRect(x: 0, y: 0, width: W, height: H)).integral
            guard let crop = image.cropping(to: r) else { return line }
            let req = VNRecognizeTextRequest()
            req.recognitionLevel = .accurate
            req.usesLanguageCorrection = false
            try? VNImageRequestHandler(cgImage: crop, options: [:]).perform([req])
            let again = (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
            guard let m = again.range(of: #"[$€£₹¥]\s?\d[\d,]*(\.\d{1,2})?"#, options: .regularExpression) else { return line }
            let value = again[m].drop { !$0.isNumber }
            var fixed = line
            fixed.text = again[..<m.lowerBound].trimmingCharacters(in: .whitespaces) + " ¤" + value
            return fixed
        }
    }

    static func mergeRows(_ items: [TextLine]) -> [TextLine] {
        let sorted = items.sorted { $0.box.midY < $1.box.midY }
        var rows: [[TextLine]] = []
        for item in sorted {
            if let last = rows.last?.last, abs(last.box.midY - item.box.midY) < min(last.box.height, item.box.height) * 0.5 {
                rows[rows.count - 1].append(item)
            } else {
                rows.append([item])
            }
        }
        // Keep each observation as its own line (for precise highlight boxes) but order them row by row,
        // and add a synthetic joined row when a row has several pieces so "Total  $138.80" reads together.
        var out: [TextLine] = []
        for row in rows {
            let r = row.sorted { $0.box.minX < $1.box.minX }
            if r.count == 1 { out.append(r[0]); continue }
            let union = r.dropFirst().reduce(r[0].box) { $0.union($1.box) }
            out.append(TextLine(text: r.map(\.text).joined(separator: "   "), box: union, page: r[0].page))
        }
        return out
    }

    static func classify(_ image: CGImage) -> [String] {
        let req = VNClassifyImageRequest()
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([req])
        return (req.results ?? [])
            .filter { $0.confidence > 0.5 }
            .prefix(6)
            .map { $0.identifier.replacingOccurrences(of: "_", with: " ") }
    }

    // MARK: Media

    static func readMedia(_ url: URL, into x: inout Extraction) async {
        let asset = AVURLAsset(url: url)
        if let d = try? await asset.load(.duration) { x.duration = d.seconds.isFinite ? d.seconds : nil }
        if let meta = try? await asset.load(.commonMetadata) {
            for item in meta {
                guard let key = item.commonKey else { continue }
                let value = try? await item.load(.stringValue)
                if key == .commonKeyTitle { x.mediaTitle = value }
                if key == .commonKeyArtist { x.mediaArtist = value }
                if key == .commonKeyCreationDate, let v = value { x.captureDate = ISO8601DateFormatter().date(from: v) }
            }
        }
    }

    // MARK: Text

    static func readPlainText(_ url: URL, into x: inout Extraction) {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return }
        let s = String(decoding: data.prefix(textLimit * 2), as: UTF8.self)
        x.lines = linesFromString(s)
    }

    static func readRichText(_ url: URL, into x: inout Extraction) {
        guard let a = try? NSAttributedString(url: url, options: [:], documentAttributes: nil) else { return }
        x.lines = linesFromString(String(a.string.prefix(textLimit * 2)))
    }

    static func linesFromString(_ s: String) -> [TextLine] {
        let parts = s.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .prefix(200)
        let n = Double(max(parts.count, 1))
        return parts.enumerated().map { i, t in
            TextLine(text: t, box: CGRect(x: 0, y: Double(i) / n, width: 1, height: 1 / n), page: 0)
        }
    }
}
