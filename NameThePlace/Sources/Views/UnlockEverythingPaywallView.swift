import StoreKit
import SwiftUI

struct UnlockEverythingPaywallView: View {
    let entitlements: EntitlementStore
    let courseTitle: String

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                header

                ProductView(id: EntitlementStore.unlockEverythingProductID)
                    .productViewStyle(UnlockAllCoursesProductStyle())

                restoreSection
            }
            .padding(.horizontal, 24)
            .padding(.top, 28)
            .padding(.bottom, 32)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .onChange(of: entitlements.hasUnlockedEverything) { _, unlocked in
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
                Text("One purchase unlocks every premium route in Name The Place.")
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

    private var restoreSection: some View {
        VStack(spacing: 8) {
            Button {
                Task { await entitlements.restorePurchases() }
            } label: {
                Text(entitlements.isRestoringPurchases ? "Restoring purchases..." : "Restore purchases")
                    .font(.footnote.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .disabled(entitlements.isRestoringPurchases)

            if let message = entitlements.restoreMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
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
