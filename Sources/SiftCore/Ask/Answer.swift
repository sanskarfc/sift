import Foundation

/// Where an answer comes from in a file: the evidence model, reused (page is 0-based, box normalized x, y, w, h, origin top-left).
public struct Citation: Codable, Hashable, Sendable {
    public var path: String
    public var name: String
    public var page: Int
    /// Verbatim text from the file.
    public var quote: String
    public var box: [Double]?
    /// Which fact the quote supports ("amount", "date", "who"…), when it backs a computed row.
    public var field: String?

    public init(path: String, page: Int, quote: String, box: [Double]?, field: String? = nil) {
        self.path = path; name = (path as NSString).lastPathComponent; self.page = page; self.quote = quote; self.box = box; self.field = field
    }
}

/// One file used by a computed answer.
public struct AnswerRow: Codable, Hashable, Sendable {
    public var path: String
    public var name: String
    public var kind: String
    public var who: String?
    public var date: String?
    public var amount: String?
    /// Numeric value of `amount`, and its currency symbol.
    public var value: Double?
    public var currency: String?
}

public struct Answer: Codable, Sendable {
    public enum Route: String, Codable, Sendable {
        /// Worked out by code from what Sift read (totals, counts, dates).
        case computed
        /// The passage that answers it, verbatim.
        case quoted
        /// Written by a model from retrieved passages, then checked against them.
        case generated
        /// Nothing in the files answers it.
        case none
    }

    public var question: String
    /// The answer as a sentence; "I couldn't find that in your files." when `answered` is false.
    public var text: String
    public var route: Route
    /// For the UI: "Computed", "Quoted", "Written by Apple Intelligence", "Written by Sift Model".
    public var routeLabel: String
    /// True only when there is at least one citation.
    public var answered: Bool
    public var citations: [Citation]
    /// Rows behind a computed answer.
    public var rows: [AnswerRow]
    /// Totals per currency for `total` questions ("₹" → 2696.5).
    public var totals: [String: Double]
    /// How Sift read the question.
    public var intent: String
    public var filters: [String: String]
    /// Why a generated draft was rejected, when it was.
    public var notes: [String]

    enum CodingKeys: String, CodingKey {
        case question, text, route, answered, citations, rows, totals, intent, filters, notes
        case routeLabel = "route_label"
    }

    static let notFound = "I couldn't find that in your files."
}
