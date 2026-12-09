import StoreKit
import SwiftUI

/// The paywall's buy button for the Full Version product, with its price.
struct FullVersionProductStyle: ProductViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        switch configuration.state {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, minHeight: 56)
        case .success(let product):
            VStack(spacing: 8) {
                Button {
                    configuration.purchase()
                } label: {
                    BuyButtonLabel(price: product.displayPrice)
                }
                .buttonStyle(.borderedProminent)

                // The feature list above already says what's included, so the product's own
                // description isn't repeated here.
                Text(.paywallOneOffPurchase)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .failure:
            Text(.paywallProductUnavailable)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        default:
            EmptyView()
        }
    }
}

/// The buy button's text in paper colour, like the completion sheet's ink buttons. The button
/// is filled with the ink tint, which turns cream in Dark Mode, where the style's default white
/// text would be unreadable.
private struct BuyButtonLabel: View {
    let price: String

    @Environment(\.mapTheme) private var theme

    var body: some View {
        Text(.paywallBuyButton(price))
            .font(.headline)
            .foregroundStyle(theme.panelBackground)
            .frame(maxWidth: .infinity, minHeight: 56)
    }
}
