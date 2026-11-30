import Foundation

/// Appearance settings, owned by W4 (see docs/PLAN.md). Every field needs a default; decoding tolerates missing keys.
public struct AppearanceSettings: Codable, Hashable, Sendable {
    public init() {}
    public init(from decoder: Decoder) throws {
        self.init()
        // Add fields as: field = (try? c.decodeIfPresent(T.self, forKey: .field)) ?? field
        _ = decoder
    }
}
