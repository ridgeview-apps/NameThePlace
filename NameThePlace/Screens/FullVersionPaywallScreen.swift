import StoreKit
import SwiftData
import SwiftUI

struct FullVersionPaywallScreen: View {
    let courseTitle: String

    @Environment(PurchaseStore.self) private var purchases
    @Environment(\.dismiss) private var dismiss

    @State private var alert: PaywallAlert?

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                FullVersionPaywallHeader(courseTitle: courseTitle)

                FullVersionFeatures()

                ProductView(id: purchases.fullVersionProductID)
                    .productViewStyle(FullVersionProductStyle())

                restoreButton
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 32)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                CloseButton { dismiss() }
            }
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

    /// A restore that finds the purchase needs no alert here: `hasFullAccess` changing closes the
    /// paywall.
    private var restoreButton: some View {
        RestorePurchasesButton {
            try await purchases.restorePurchases()
            return purchases.hasFullVersion
        } label: {
            Text(.restorePurchasesButton)
        }
        .font(.subheadline)
        .buttonStyle(.borderless)
    }
}

/// Purchase outcomes the product view doesn't report itself (`RestorePurchasesButton` handles
/// restores). Success needs no alert: the paywall closes once the purchase unlocks the courses.
private enum PaywallAlert {
    case purchaseFailed(errorMessage: String)
    case purchasePending

    var title: LocalizedStringResource {
        switch self {
        case .purchaseFailed: .paywallAlertPurchaseFailedTitle
        case .purchasePending: .paywallAlertPurchasePendingTitle
        }
    }

    var message: Text {
        switch self {
        case .purchaseFailed(let errorMessage):
            Text(verbatim: errorMessage)
        case .purchasePending:
            Text(.paywallAlertPurchasePendingMessage)
        }
    }
}

extension View {
    fileprivate func paywallAlert(_ alert: Binding<PaywallAlert?>) -> some View {
        self.alert(
            // The title is read even while no alert is showing, so it needs a fallback.
            Text(alert.wrappedValue?.title ?? .paywallAlertPurchaseFailedTitle),
            isPresented: Binding(
                get: { alert.wrappedValue != nil },
                set: { isPresented in
                    if !isPresented { alert.wrappedValue = nil }
                }
            ),
            presenting: alert.wrappedValue
        ) { _ in
            Button(.commonOk, role: .cancel) {}
        } message: { alert in
            alert.message
        }
    }
}

#Preview {
    let modelContainer = ModelContainer.appContainer(isStoredInMemoryOnly: true)
    NavigationStack {
        FullVersionPaywallScreen(courseTitle: "Asia Capitals")
    }
    .appEnvironment(AppDataStore(dependencies: .live, modelContext: modelContainer.mainContext))
}
