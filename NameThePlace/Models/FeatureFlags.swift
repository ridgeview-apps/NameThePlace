import Foundation

struct FeatureFlags: Codable, Equatable, Sendable {
    static let `default` = FeatureFlags()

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

    // Decoding each flag separately means a missing or invalid flag falls back to its
    // default without resetting the others.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = FeatureFlags.default
        isFastPlayEnabled =
            (try? container.decode(Bool.self, forKey: .isFastPlayEnabled)) ?? defaults.isFastPlayEnabled
        isPaywallBypassed =
            (try? container.decode(Bool.self, forKey: .isPaywallBypassed)) ?? defaults.isPaywallBypassed
    }
}
