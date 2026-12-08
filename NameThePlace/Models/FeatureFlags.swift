import Foundation

/// Hidden testing options, changed on the Feature Flags screen (tap the app title 10 times
/// on the course list) and saved by `FeatureFlagsStore`.
struct FeatureFlags: Codable, Equatable, Sendable {
    static let `default` = FeatureFlags()

    /// Speeds up camera animations and shortens the answer-feedback pause.
    var isFastPlayEnabled: Bool
    var mapThemeID: MapThemeID
    var mapAccentID: MapAccentID
    var isPaywallBypassed: Bool

    init(
        isFastPlayEnabled: Bool = false,
        mapThemeID: MapThemeID = .atlas,
        mapAccentID: MapAccentID = .themeDefault,
        isPaywallBypassed: Bool = false
    ) {
        self.isFastPlayEnabled = isFastPlayEnabled
        self.mapThemeID = mapThemeID
        self.mapAccentID = mapAccentID
        self.isPaywallBypassed = isPaywallBypassed
    }

    private enum CodingKeys: String, CodingKey {
        case isFastPlayEnabled
        case mapThemeID
        case mapAccentID
        case isPaywallBypassed
    }

    // Decoding each flag separately means a flag that's missing (newly added) or no longer
    // valid (e.g. a removed theme) falls back to its default without resetting the others.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = FeatureFlags.default
        isFastPlayEnabled =
            (try? container.decode(Bool.self, forKey: .isFastPlayEnabled)) ?? defaults.isFastPlayEnabled
        mapThemeID = (try? container.decode(MapThemeID.self, forKey: .mapThemeID)) ?? defaults.mapThemeID
        mapAccentID = (try? container.decode(MapAccentID.self, forKey: .mapAccentID)) ?? defaults.mapAccentID
        isPaywallBypassed =
            (try? container.decode(Bool.self, forKey: .isPaywallBypassed)) ?? defaults.isPaywallBypassed
    }
}
