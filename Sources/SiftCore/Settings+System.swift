import Foundation

/// System settings, owned by W3 (see docs/PLAN.md). Every field needs a default; decoding tolerates missing keys.
public struct SystemSettings: Codable, Hashable, Sendable {
    /// Sort new arrivals while Sift is closed (the LaunchAgent). The plist on disk is the truth; this mirrors it.
    public var backgroundSorting = false
    /// With a Focus on: no notch toast and no sound, one passive notification instead.
    public var quietUnderFocus = true
    /// Soft synthesised sounds when files are filed, held or put back. Off by default.
    public var sounds = false
    /// 0…1.
    public var soundVolume = 0.5

    public init() {}
    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        backgroundSorting = (try? c.decodeIfPresent(Bool.self, forKey: .backgroundSorting)) ?? backgroundSorting
        quietUnderFocus = (try? c.decodeIfPresent(Bool.self, forKey: .quietUnderFocus)) ?? quietUnderFocus
        sounds = (try? c.decodeIfPresent(Bool.self, forKey: .sounds)) ?? sounds
        soundVolume = (try? c.decodeIfPresent(Double.self, forKey: .soundVolume)) ?? soundVolume
    }
}
