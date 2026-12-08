import StoreKit
import SwiftUI

struct UnlockEverythingPaywallView: View {
    let courseTitle: String

    @Environment(PurchaseStore.self) private var purchases
    @Environment(\.dismiss) private var dismiss

    @State private var isRestoring = false
    @State private var alert: PaywallAlert?

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                header

                ProductView(id: purchases.unlockEverythingProductID)
                    .productViewStyle(UnlockAllCoursesProductStyle())

                restoreButton
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 32)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .paywallAlert($alert)
        // Purchases made here don't appear on `Transaction.updates`, so hand them to the store to
        // finish and unlock; `hasFullAccess` changing then closes the paywall.
        .onInAppPurchaseCompletion { _, result in
            switch result {
            case .success(.pending):
                alert = .purchasePending
            case .success(let purchaseResult):
                await purchases.handlePurchaseResult(purchaseResult)
            case .failure(StoreKitError.userCancelled):
                break
            case .failure(let error):
                // With a completion handler in place, the product view no longer reports
                // failures itself.
                alert = .purchaseFailed(errorMessage: error.localizedDescription)
            }
        }
        .onChange(of: purchases.hasFullAccess) { _, unlocked in
            if unlocked { dismiss() }
        }
    }

    private var header: some View {
        VStack(spacing: 18) {
            Image(systemName: "lock.open.fill")
                .font(.system(size: 46))
                .foregroundStyle(.correctGreen)

            VStack(spacing: 8) {
                Text("Unlock All Courses")
                    .font(.title.bold())
                    .multilineTextAlignment(.center)
                Text("One purchase unlocks every premium route in Name the Place.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 12) {
                Label("Continue with \(courseTitle)", systemImage: "play.fill")
                Label("Capital routes beyond Europe", systemImage: "building.columns.fill")
                Label("US States and State Capitals", systemImage: "map.fill")
                Label("Future premium routes in this app", systemImage: "sparkles")
            }
            .font(.body)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var restoreButton: some View {
        Button(action: restorePurchases) {
            if isRestoring {
                ProgressView()
            } else {
                Text("Restore Purchases")
            }
        }
        .font(.subheadline)
        .buttonStyle(.borderless)
        .disabled(isRestoring)
    }

    /// A restore that finds the purchase needs no feedback here: `hasFullAccess` changing closes
    /// the paywall. "Nothing to restore" checks the purchase itself, not the paywall bypass.
    private func restorePurchases() {
        isRestoring = true
        Task {
            defer { isRestoring = false }
            do {
                try await purchases.restorePurchases()
                if !purchases.hasUnlockedEverything {
                    alert = .nothingToRestore
                }
            } catch StoreKitError.userCancelled {
                // Dismissing the Apple Account sign-in isn't an error worth reporting.
            } catch {
                alert = .restoreFailed(errorMessage: error.localizedDescription)
            }
        }
    }
}

/// Purchase and restore outcomes the product view doesn't report itself. Success needs no alert:
/// the paywall closes once the purchase unlocks the courses.
private enum PaywallAlert {
    case purchaseFailed(errorMessage: String)
    case purchasePending
    case nothingToRestore
    case restoreFailed(errorMessage: String)

    var title: LocalizedStringResource {
        switch self {
        case .purchaseFailed: "Purchase Failed"
        case .purchasePending: "Waiting for Approval"
        case .nothingToRestore: "Nothing to Restore"
        case .restoreFailed: "Restore Failed"
        }
    }

    var message: Text {
        switch self {
        case .purchaseFailed(let errorMessage), .restoreFailed(let errorMessage):
            Text(verbatim: errorMessage)
        case .purchasePending:
            Text("The courses unlock once the purchase is approved.")
        case .nothingToRestore:
            Text("No unlock purchase was found for this Apple Account.")
        }
    }
}

extension View {
    fileprivate func paywallAlert(_ alert: Binding<PaywallAlert?>) -> some View {
        self.alert(
            // The title is read even while no alert is showing, so it needs a fallback.
            Text(alert.wrappedValue?.title ?? "Purchase Failed"),
            isPresented: Binding(
                get: { alert.wrappedValue != nil },
                set: { isPresented in
                    if !isPresented { alert.wrappedValue = nil }
                }
            ),
            presenting: alert.wrappedValue
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { alert in
            alert.message
        }
    }
}

private struct UnlockAllCoursesProductStyle: ProductViewStyle {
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
                    Text("Unlock All Courses - \(product.displayPrice)")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 56)
                }
                .buttonStyle(.borderedProminent)

                Text(product.description)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .failure:
            Text("Unlock unavailable. Please try again later.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        default:
            EmptyView()
        }
    }
}
