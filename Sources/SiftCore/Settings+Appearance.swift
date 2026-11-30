import Foundation

/// Appearance settings, owned by W4 (see docs/PLAN.md). Every field needs a default; decoding tolerates missing keys.
public struct AppearanceSettings: Codable, Hashable, Sendable {
    /// Multiplies every type size on top of the system text size. 0.85–1.30.
    public var textSize = 1.0

    public init() {}
    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        textSize = min(1.3, max(0.85, (try? c.decodeIfPresent(Double.self, forKey: .textSize)) ?? textSize))
    }
}
