import Foundation

/// Hidden testing options, changed on the Feature Flags screen (tap the App Version row in
/// Settings 10 times) and saved by `FeatureFlagsStore`.
struct FeatureFlags: Codable, Equatable, Sendable {
    static let `default` = FeatureFlags()

    /// Speeds up camera animations and shortens the answer-feedback pause.
    var isFastPlayEnabled: Bool
    var isPaywallBypassed: Bool

    init(
        isFastPlayEnabled: Bool = false,
        isPaywallBypassed: Bool = false
    ) {
        self.isFastPlayEnabled = isFastPlayEnabled
        self.isPaywallBypassed = isPaywallBypassed
    }

    private enum CodingKeys: String, CodingKey {
        case isFastPlayEnabled
        case isPaywallBypassed
    }

    // Decoding each flag separately means a flag that's missing (newly added) or no longer
    // valid falls back to its default without resetting the others. Keys for removed flags
    // (e.g. the old map theme and accent) are ignored.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = FeatureFlags.default
        isFastPlayEnabled =
            (try? container.decode(Bool.self, forKey: .isFastPlayEnabled)) ?? defaults.isFastPlayEnabled
        isPaywallBypassed =
            (try? container.decode(Bool.self, forKey: .isPaywallBypassed)) ?? defaults.isPaywallBypassed
    }
}
