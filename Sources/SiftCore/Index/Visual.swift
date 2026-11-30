import Foundation
import Vision
import NaturalLanguage
import ImageIO

/// Search by what a picture shows: query words map onto Vision's scene-label vocabulary, and "find similar"
/// compares Vision feature prints. Everything runs on the Mac; no image model is downloaded.
public enum Visual {
    /// Vision's scene labels, as Sift stores them (underscores become spaces).
    static let vocabulary: Set<String> = {
        let ids = (try? VNClassifyImageRequest().supportedIdentifiers()) ?? []
        return Set(ids.map { $0.replacingOccurrences(of: "_", with: " ") })
    }()

    /// Hand-picked neighbours where word embeddings are weak or the label names something narrower.
    static let curated: [String: [String]] = [
        "beach": ["beach", "shore", "sand", "ocean", "sandcastle", "sunbathing", "surfboard", "palm tree"],
        "sea": ["ocean", "shore", "beach", "water body"], "ocean": ["ocean", "shore", "beach", "water body"],
        "whiteboard": ["whiteboard", "chalkboard", "blackboard"], "blackboard": ["chalkboard", "whiteboard"],
        "receipt": ["receipt", "document"], "document": ["document", "paper", "receipt"],
        "mountain": ["mountain", "hill", "cliff", "glacier"], "mountains": ["mountain", "hill", "cliff"],
        "snow": ["snow", "snowman", "skiing", "snowboarding", "glacier"], "food": ["food", "meal", "dish", "dessert", "fruit"],
        "dog": ["dog", "puppy", "canine"], "cat": ["cat", "kitten", "feline"], "party": ["celebration", "balloon", "cake", "confetti"],
        "wedding": ["wedding", "bride", "groom", "wedding dress"], "car": ["car", "automobile", "vehicle"],
        "selfie": ["people", "portrait", "face"], "sunset": ["sun", "sky", "dusk", "sunrise sunset"],
    ]

    nonisolated(unsafe) static let words = NLEmbedding.wordEmbedding(for: .english)

    /// Scene labels a query word stands for, with a weight (1 = the word is a label).
    public static func labels(for term: String) -> [(label: String, weight: Double)] {
        let t = term.lowercased()
        var out: [String: Double] = [:]
        if vocabulary.contains(t) { out[t] = 1 }
        for l in curated[t] ?? [] where l != t { out[l] = max(out[l] ?? 0, 0.8) }
        if t.count > 3, let e = words {
            for (n, d) in e.neighbors(for: t, maximumCount: 40) where d < 0.95 && vocabulary.contains(n) && n != t {
                out[n] = max(out[n] ?? 0, 0.6)
            }
        }
        return out.sorted { $0.value > $1.value }.map { ($0.key, $0.value) }
    }

    // MARK: Find similar

    /// Vision feature print of an image, archived for storage.
    static func featurePrint(_ url: URL) -> Data? {
        let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 600,
                                     kCGImageSourceCreateThumbnailWithTransform: true]
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        let req = VNGenerateImageFeaturePrintRequest()
        try? VNImageRequestHandler(cgImage: cg, options: [:]).perform([req])
        guard let fp = req.results?.first else { return nil }
        return try? NSKeyedArchiver.archivedData(withRootObject: fp, requiringSecureCoding: true)
    }

    static func unarchive(_ d: Data) -> VNFeaturePrintObservation? {
        try? NSKeyedUnarchiver.unarchivedObject(ofClass: VNFeaturePrintObservation.self, from: d)
    }

    static func distance(_ a: VNFeaturePrintObservation, _ b: VNFeaturePrintObservation) -> Float? {
        var d: Float = 0
        do { try a.computeDistance(&d, to: b) } catch { return nil }
        return d
    }
}
