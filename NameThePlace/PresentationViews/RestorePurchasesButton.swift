import StoreKit
import SwiftUI

struct RestorePurchasesButton<Label: View>: View {
    /// Restores purchases and returns whether the Full Version was found. Checks the purchase
    /// itself, not the paywall bypass, so a bypassed tester still hears there's nothing to restore.
    let restore: () async throws -> Bool
    var showsRestoredAlert = false
    @ViewBuilder let label: Label

    @State private var isRestoring = false
    @State private var alert: RestoreAlert?

    var body: some View {
        Button(action: restorePurchases) {
            label
                .opacity(isRestoring ? 0 : 1)
                .overlay {
                    if isRestoring {
                        ProgressView()
                    }
                }
        }
        .disabled(isRestoring)
        .alert(
            // The title is read even while no alert is showing, so it needs a fallback.
            Text(alert?.title ?? .restorePurchasesAlertFailedTitle),
            isPresented: Binding(
                get: { alert != nil },
                set: { isPresented in
                    if !isPresented { alert = nil }
                }
            ),
            presenting: alert
        ) { _ in
            Button(.commonOk, role: .cancel) {}
        } message: { alert in
            alert.message
        }
    }

    private func restorePurchases() {
        isRestoring = true
        Task {
            defer { isRestoring = false }
            do {
                if try await restore() {
                    if showsRestoredAlert {
                        alert = .restored
                    }
                } else {
                    alert = .nothingToRestore
                }
            } catch StoreKitError.userCancelled {
                // Dismissing the Apple Account sign-in isn't an error worth reporting.
            } catch {
                alert = .failed(errorMessage: error.localizedDescription)
            }
        }
    }
}

private enum RestoreAlert {
    case restored
    case nothingToRestore
    case failed(errorMessage: String)

    var title: LocalizedStringResource {
        switch self {
        case .restored: .restorePurchasesAlertRestoredTitle
        case .nothingToRestore: .restorePurchasesAlertNothingToRestoreTitle
        case .failed: .restorePurchasesAlertFailedTitle
        }
    }

    var message: Text {
        switch self {
        case .restored: Text(.restorePurchasesAlertRestoredMessage)
        case .nothingToRestore: Text(.restorePurchasesAlertNothingToRestoreMessage)
        case .failed(let errorMessage): Text(verbatim: errorMessage)
        }
    }
}

#Preview {
    VStack(spacing: 24) {
        RestorePurchasesButton(restore: { true }, showsRestoredAlert: true) {
            Text(.restorePurchasesButton)
        }
        RestorePurchasesButton(restore: { false }) {
            Text(.restorePurchasesButton)
        }
    }
}
