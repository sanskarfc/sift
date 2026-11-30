import Foundation
import Vision
import CoreGraphics
import CoreML

/// Ways to read the text of a picture or a scanned page. `accurate` is what Sift ships; the others were
/// measured against the OCR accuracy set (`sift bench --accuracy`, docs/perf/2026-12-01-ocr-accuracy.md).
/// SIFT_OCR_STRATEGY selects one for experiments.
public enum OCRStrategy: String, CaseIterable, Sendable {
    /// Accurate recognition of the whole image (what Sift ships).
    case accurate
    /// The same with one recognition request kept per worker thread: identical results, no faster in a scan.
    case reuse
    /// Accurate recognition of the image scaled down to at most 1600 / 1200 px.
    case lowRes1600, lowRes1200
    /// Accurate recognition of only the area Vision's text-rectangle detector found text in.
    case roi
    /// Accurate recognition of the top half; the whole image only when sender, date or amount is still missing.
    case topHalfFirst
    /// Fast recognition; accurate recognition of the whole image only when a field is missing or doubtful.
    case fastFirst
    /// Fast recognition; accurate recognition of just the lines that can hold the sender, a date or an amount.
    case fastFirstLines
    /// Accurate recognition run on the GPU / the CPU instead of the Neural Engine.
    case gpu, cpu
    /// Accurate recognition, alternating Neural Engine and GPU so both work at once.
    case split

    nonisolated(unsafe) public static var current: OCRStrategy =
        ProcessInfo.processInfo.environment["SIFT_OCR_STRATEGY"].flatMap(OCRStrategy.init(rawValue:)) ?? .accurate
}

extension Extractor {
    /// The text of a picture or scanned page, read by `OCRStrategy.current`.
    static func readText(_ image: CGImage, page: Int, url: URL) -> [TextLine] {
        switch OCRStrategy.current {
        case .accurate, .reuse: return ocr(image, page: page)
        case .lowRes1600: return ocr(scaled(image, max: 1600), page: page)
        case .lowRes1200: return ocr(scaled(image, max: 1200), page: page)
        case .roi:
            guard let area = textArea(image) else { return ocr(image, page: page) }
            return mergeRows(recognize(image, in: area, page: page))
        case .topHalfFirst:
            let top = CGRect(x: 0, y: 0, width: 1, height: 0.5)
            let lines = mergeRows(recognize(image, in: top, page: page))
            return complete(lines, url: url) ? lines : ocr(image, page: page)
        case .fastFirst:
            let fast = mergeRows(recognize(image, page: page, fast: true).map(\.line))
            return complete(fast, url: url) ? fast : ocr(image, page: page)
        case .gpu, .cpu, .split:
            return mergeRows(recognize(image, page: page, fast: false, device: device(for: OCRStrategy.current)).map(\.line))
        case .fastFirstLines:
            let fast = recognize(image, page: page, fast: true)
            let topEdge = fast.map(\.line.box.minY).min() ?? 0
            let fixed = fast.map { item -> TextLine in
                let t = item.line.text
                let mayHoldField = item.confidence < 0.5 || t.contains(where: \.isNumber) || t.contains(where: { "$€£₹¥".contains($0) })
                    || item.line.box.minY - topEdge < 0.12
                guard mayHoldField else { return item.line }
                let again = recognize(image, in: item.line.box.insetBy(dx: -0.01, dy: -0.006), page: page)
                guard !again.isEmpty else { return item.line }
                var l = item.line
                l.text = again.map(\.text).joined(separator: " ")
                return l
            }
            return mergeRows(fixed)
        }
    }

    /// True when a fast or partial read already gives everything a name needs, with no doubts.
    static func complete(_ lines: [TextLine], url: URL) -> Bool {
        var x = Extraction(url: url)
        x.lines = lines
        x.pageCount = 1
        let a = Analyzer.analyze(x)
        let money: Set<DocKind> = [.invoice, .receipt, .bill, .payslip, .ticket, .booking, .tax]
        return a.doubts.isEmpty && a.confidence >= 0.85 && a.who != nil && a.date != nil && (a.amount != nil || !money.contains(a.kind))
    }

    /// Observations (not merged into rows) with their confidence.
    static func recognize(_ image: CGImage, page: Int, fast: Bool, reuse: Bool = false, device: MLComputeDevice? = nil) -> [(line: TextLine, confidence: Float)] {
        let req = reuse ? reusedRequest() : VNRecognizeTextRequest()
        if let device { req.setComputeDevice(device, for: .main) }
        req.recognitionLevel = fast ? .fast : .accurate
        req.usesLanguageCorrection = true
        req.automaticallyDetectsLanguage = true
        if let indic = indicOCR { req.recognitionLanguages = indic }
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([req])
        return (req.results ?? []).compactMap { o in
            guard let c = o.topCandidates(1).first, !c.string.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            let b = o.boundingBox
            return (TextLine(text: c.string, box: CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height), page: page), c.confidence)
        }
    }

    /// Accurate recognition of part of the image (normalized, origin top-left); boxes come back in whole-image terms.
    static func recognize(_ image: CGImage, in area: CGRect, page: Int) -> [TextLine] {
        let W = CGFloat(image.width), H = CGFloat(image.height)
        let r = CGRect(x: area.minX * W, y: area.minY * H, width: area.width * W, height: area.height * H)
            .intersection(CGRect(x: 0, y: 0, width: W, height: H)).integral
        guard r.width > 4, r.height > 4, let crop = image.cropping(to: r) else { return [] }
        return recognize(crop, page: page, fast: false).map { item in
            var l = item.line
            l.box = CGRect(x: (r.minX + l.box.minX * r.width) / W, y: (r.minY + l.box.minY * r.height) / H,
                           width: l.box.width * r.width / W, height: l.box.height * r.height / H)
            return l
        }
    }

    /// The union of Vision's text rectangles, padded; nil when it covers most of the image anyway.
    static func textArea(_ image: CGImage) -> CGRect? {
        let req = VNDetectTextRectanglesRequest()
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([req])
        guard let boxes = req.results, let first = boxes.first else { return nil }
        let u = boxes.dropFirst().reduce(first.boundingBox) { $0.union($1.boundingBox) }
        let area = CGRect(x: u.minX - 0.03, y: 1 - u.maxY - 0.03, width: u.width + 0.06, height: u.height + 0.06)
            .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        return area.width * area.height > 0.8 ? nil : area
    }

    static func scaled(_ image: CGImage, max side: Int) -> CGImage {
        let w = image.width, h = image.height
        guard Swift.max(w, h) > side else { return image }
        let s = Double(side) / Double(Swift.max(w, h))
        let nw = Int(Double(w) * s), nh = Int(Double(h) * s)
        guard let ctx = CGContext(data: nil, width: nw, height: nh, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return image }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: nw, height: nh))
        return ctx.makeImage() ?? image
    }

    nonisolated(unsafe) static var turn = 0
    static let turnLock = NSLock()

    static func device(for s: OCRStrategy) -> MLComputeDevice? {
        let all = MLComputeDevice.allComputeDevices
        let gpu = all.first { if case .gpu = $0 { return true }; return false }
        let cpu = all.first { if case .cpu = $0 { return true }; return false }
        let ane = all.first { if case .neuralEngine = $0 { return true }; return false }
        switch s {
        case .gpu: return gpu
        case .cpu: return cpu
        default:
            turnLock.lock(); turn += 1; let t = turn; turnLock.unlock()
            return t % 2 == 0 ? gpu : ane
        }
    }

    /// One recognition request per thread (Work.read threads are reused).
    static func reusedRequest() -> VNRecognizeTextRequest {
        let key = "app.sift.ocrRequest"
        if let r = Thread.current.threadDictionary[key] as? VNRecognizeTextRequest { return r }
        let r = VNRecognizeTextRequest()
        Thread.current.threadDictionary[key] = r
        return r
    }
}
