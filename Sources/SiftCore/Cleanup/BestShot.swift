import Foundation
import Vision
import ImageIO
import CoreGraphics

/// Picks the best of near-identical photos: sharpest, best faces (eyes open, in focus), highest resolution.
public enum BestShot {
    public struct Scores: Sendable { public var sharpness: Double; public var faceQuality: Double?; public var pixels: Double }

    public static func pick(_ urls: [URL]) -> (index: Int, reason: String) {
        let scores = urls.map(score)
        guard scores.count > 1 else { return (0, "Only shot") }
        let maxSharp = max(scores.map(\.sharpness).max() ?? 1, 1e-9), maxPx = max(scores.map(\.pixels).max() ?? 1, 1)
        let faces = scores.compactMap(\.faceQuality)
        let useFaces = faces.count == scores.count
        func total(_ s: Scores) -> Double {
            0.5 * s.sharpness / maxSharp + 0.2 * s.pixels / maxPx + (useFaces ? 0.3 * (s.faceQuality ?? 0) : 0)
        }
        let best = scores.indices.max { total(scores[$0]) < total(scores[$1]) } ?? 0
        var why: [String] = []
        let b = scores[best]
        if scores.allSatisfy({ $0.sharpness <= b.sharpness }) { why.append("Sharpest") }
        if useFaces, scores.allSatisfy({ ($0.faceQuality ?? 0) <= (b.faceQuality ?? 0) }) { why.append(why.isEmpty ? "Best faces" : "best faces") }
        if scores.allSatisfy({ $0.pixels <= b.pixels }) && scores.contains(where: { $0.pixels < b.pixels }) { why.append(why.isEmpty ? "Highest resolution" : "highest resolution") }
        return (best, why.isEmpty ? "Best overall" : why.joined(separator: ", "))
    }

    public static func score(_ u: URL) -> Scores {
        guard let src = CGImageSourceCreateWithURL(u as CFURL, nil) else { return Scores(sharpness: 0, faceQuality: nil, pixels: 0) }
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
        let px = ((props?[kCGImagePropertyPixelWidth] as? Double) ?? 0) * ((props?[kCGImagePropertyPixelHeight] as? Double) ?? 0)
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 512, kCGImageSourceCreateThumbnailWithTransform: true]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return Scores(sharpness: 0, faceQuality: nil, pixels: px) }
        return Scores(sharpness: sharpness(cg), faceQuality: faceQuality(cg), pixels: px)
    }

    /// Variance of the Laplacian on a grey 512 px thumbnail: blur lowers it.
    public static func sharpness(_ image: CGImage) -> Double {
        let w = image.width, h = image.height
        guard w > 2, h > 2 else { return 0 }
        var buf = [UInt8](repeating: 0, count: w * h)
        guard let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return 0 }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        var sum = 0.0, sq = 0.0, n = 0.0
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let i = y * w + x
                let l = Double(buf[i - 1]) + Double(buf[i + 1]) + Double(buf[i - w]) + Double(buf[i + w]) - 4 * Double(buf[i])
                sum += l; sq += l * l; n += 1
            }
        }
        let mean = sum / n
        return sq / n - mean * mean
    }

    /// Mean Vision face-capture quality (0–1), nil when there are no faces.
    static func faceQuality(_ image: CGImage) -> Double? {
        let req = VNDetectFaceCaptureQualityRequest()
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([req])
        let q = (req.results ?? []).compactMap { $0.faceCaptureQuality.map(Double.init) }
        return q.isEmpty ? nil : q.reduce(0, +) / Double(q.count)
    }
}
