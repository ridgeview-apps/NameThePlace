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
                    Text(.paywallBuyButton(product.displayPrice))
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 56)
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
