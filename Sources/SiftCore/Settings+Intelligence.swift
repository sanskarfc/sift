import Foundation

/// Intelligence settings, owned by W1 (see docs/PLAN.md). Every field needs a default; decoding tolerates missing keys.
public struct IntelligenceSettings: Codable, Hashable, Sendable {
    /// Read the added folders in the background so search and Ask cover files Sift never sorted (opt-in).
    public var crawlFolders = false
    /// Let agents use the index (`sift_ask`, `sift_summarize`, `sift_similar`, and — once wired — `sift_search`, `sift_read`).
    public var agentIndexAccess = true
    /// Let Apple Intelligence or the Sift Model write answers and summaries (always verified against the passages).
    public var generateAnswers = true
    /// Sentences in a summary.
    public var summarySentences = 3

    public init() {}

    enum CodingKeys: String, CodingKey { case crawlFolders, agentIndexAccess, generateAnswers, summarySentences }

    public init(from decoder: Decoder) throws {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        crawlFolders = (try? c.decodeIfPresent(Bool.self, forKey: .crawlFolders)) ?? crawlFolders
        agentIndexAccess = (try? c.decodeIfPresent(Bool.self, forKey: .agentIndexAccess)) ?? agentIndexAccess
        generateAnswers = (try? c.decodeIfPresent(Bool.self, forKey: .generateAnswers)) ?? generateAnswers
        summarySentences = (try? c.decodeIfPresent(Int.self, forKey: .summarySentences)) ?? summarySentences
    }
}
