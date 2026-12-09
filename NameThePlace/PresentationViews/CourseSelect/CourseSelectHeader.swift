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
                .accessibilityHidden(true)
            Text(.courseSelectHeroTitle)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.white)
                .accessibilityAddTraits(.isHeader)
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

    /// Same glass circle and size as the map buttons, but white so it reads on the gradient
    /// (with the thinnest material before iOS 26, so the gradient shows through the disc).
    private var settingsButton: some View {
        Button {
            onSettings()
        } label: {
            Image(systemName: "gearshape.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
        }
        .circularGlassButtonOrMaterial(material: .ultraThinMaterial)
        .accessibilityLabel(Text(.settingsTitle))
        .padding(.top, 8)
        .padding(.trailing, 16)
    }
}

#Preview(traits: .sizeThatFitsLayout) {
    CourseSelectHeader(onSettings: {})
        .pickerBackground()
}
