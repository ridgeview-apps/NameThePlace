import SwiftUI

/// The paywall's unlock icon, title and the locked course that opened it.
struct FullVersionPaywallHeader: View {
    let courseTitle: String

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(.tint.opacity(0.15))
                    .frame(width: 72, height: 72)
                Image(systemName: "lock.open.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.tint)
            }
            .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text(.paywallTitle)
                    .font(.title.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(.paywallSubtitle(courseTitle))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
        }
    }
}

#Preview(traits: .sizeThatFitsLayout) {
    FullVersionPaywallHeader(courseTitle: "Asia Capitals")
        .padding()
}
