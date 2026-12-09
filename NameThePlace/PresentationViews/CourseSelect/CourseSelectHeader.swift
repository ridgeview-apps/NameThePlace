import SwiftUI

/// The course picker's hero: globe, app title and tagline, with the Settings gear top-right.
struct CourseSelectHeader: View {
    let onSettings: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "globe.europe.africa.fill")
                .font(.system(size: 66))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
            Text(.courseSelectHeroTitle)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.white)
            Text(.courseSelectHeroTagline)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 32)
        .padding(.bottom, 24)
        .overlay(alignment: .topTrailing) {
            settingsButton
        }
    }

    private var settingsButton: some View {
        Button {
            onSettings()
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.title2)
                .foregroundStyle(.white.opacity(0.85))
                .padding(16)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(.settingsTitle))
    }
}

#Preview(traits: .sizeThatFitsLayout) {
    CourseSelectHeader(onSettings: {})
        .pickerBackground()
}
