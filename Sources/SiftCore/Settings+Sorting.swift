import Foundation

/// Sorting settings, owned by W2 (see docs/PLAN.md). Every field needs a default; decoding tolerates missing keys.
public struct SortingSettings: Codable, Hashable, Sendable {
    /// Cleanup: "not opened in months" threshold.
    public var unopenedMonths = 6
    /// Duplicates: "folder" moves extras to a Duplicates/ folder beside them (default); "trash" moves them to the Trash.
    public var duplicatesAction = "folder"

    public init() {}

    enum CodingKeys: String, CodingKey { case unopenedMonths, duplicatesAction }

    public init(from decoder: Decoder) throws {
        self.init()
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        unopenedMonths = (try? c.decodeIfPresent(Int.self, forKey: .unopenedMonths)) ?? unopenedMonths
        duplicatesAction = (try? c.decodeIfPresent(String.self, forKey: .duplicatesAction)) ?? duplicatesAction
    }
}
