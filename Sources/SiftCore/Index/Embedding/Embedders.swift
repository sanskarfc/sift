import Foundation

enum EmbedderError: Error, CustomStringConvertible {
    case unsupported(String), badModel(String)
    var description: String {
        switch self { case .unsupported(let s): "unsupported: \(s)"; case .badModel(let s): "bad model: \(s)" }
    }
}

/// A model that turns text into vectors for search by meaning. Every stored vector carries its model's `id`, and
/// vectors from different models are never compared: a query is embedded by the same model as the set it searches.
protocol TextEmbedder: AnyObject, Sendable {
    /// Stored with every vector this model makes. Changes whenever its vectors would not be comparable (new weights,
    /// new dimension, new document format).
    var id: String { get }
    /// How much of a file's text goes into its document vector (the model truncates further).
    var documentChars: Int { get }
    /// The cosine below which a file is not related at all, and the weight of meaning in the ranking.
    /// Calibrated per model (`sift bench --search`): cosines from different models are on different scales.
    var calibration: SemanticCalibration { get }
    /// Unit vectors, in order; nil where the model gave nothing usable.
    func vectors(_ texts: [String], query: Bool) -> [[Float]?]
}

/// Rule (`sift bench --search` prints the numbers): over all query–file pairs of the eval, `floor` is the 99th
/// percentile cosine and `weight` = 0.25 / (99.9th percentile − floor), so a file found by meaning alone (score
/// > 0.25) is closer than 999 in 1000 files are to a typical query. `askFloor` (Ask's "no hit means Not found") is
/// the lowest cosine at which Ask still says Not found to the eval's unanswerable questions as often as it does
/// without the model (tuned on that set: see docs/accuracy/2026-12-01-search.md). Apple's numbers are the ones search
/// has always used; Ask does not use Apple's vectors.
struct SemanticCalibration: Sendable {
    /// Meaning adds `max(0, cosine - floor) * weight` to a file's score.
    var floor: Double
    var weight: Double
    /// Ask answers from a file found by meaning alone only above this cosine; nil: Ask is keyword-only.
    var askFloor: Double? = nil
}

/// Apple's built-in English sentence embedding (NLEmbedding): always available, the default and the fallback.
final class AppleEmbedder: TextEmbedder {
    static let modelID = "apple-nl-en"
    static let shared = AppleEmbedder()
    let id = AppleEmbedder.modelID
    let documentChars = 300
    let calibration = SemanticCalibration(floor: 0.2, weight: 0.9)
    func vectors(_ texts: [String], query: Bool) -> [[Float]?] { texts.map { Embedder.normalized(Embedder.vector($0)) } }
}

/// EmbeddingGemma 2 (Google, Apache 2.0) on Core ML: multilingual, on device, Apple silicon only.
/// Matryoshka: the first `dimension` values of the 768-d output, renormalized.
final class Gemma2Embedder: TextEmbedder {
    static let family = "embeddinggemma2-v1"
    let id: String
    let dimension: Int
    let documentChars = 1500
    let calibration: SemanticCalibration
    let runner: GemmaCoreML

    init(runner: GemmaCoreML, dimension: Int = 768, calibration: SemanticCalibration = Gemma2Embedder.defaultCalibration) {
        self.runner = runner
        self.dimension = [128, 256, 512, 768].contains(dimension) ? dimension : 768
        self.calibration = calibration
        id = "\(Self.family)-\(self.dimension)"
    }

    /// 768-d: 99th percentile 0.702, 99.9th 0.742 (docs/accuracy/2026-12-01-search.md).
    static let defaultCalibration = SemanticCalibration(floor: 0.70, weight: 6.25, askFloor: 0.78)

    func vectors(_ texts: [String], query: Bool) -> [[Float]?] {
        runner.embed(texts, query: query).map { v in
            guard let v else { return nil }
            return dimension == v.count ? v : Embedder.normalized(Array(v.prefix(dimension)))
        }
    }
}
