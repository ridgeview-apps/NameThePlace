import SwiftUI

extension View {
    /// The shared atmospheric backdrop for the course picker: a fixed ocean-to-teal gradient,
    /// applied to both the pack list and the pack detail so they match. The gradient is a
    /// branded, appearance-independent surface, so it looks the same in Light and Dark mode.
    func pickerBackground() -> some View {
        modifier(PickerBackground())
    }

    /// Frosted, elevated card used for pack and course rows over the gradient backdrop.
    /// Uses `.thickMaterial` (rather than `.regularMaterial`) so the light frosted surface is
    /// near-opaque: the dark gradient barely bleeds through, keeping secondary text and the
    /// chevron legible instead of washed out by vibrancy over a translucent base.
    func courseCardBackground() -> some View {
        self
            .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.25), radius: 10, x: 0, y: 4)
    }
}

/// Uppercase caption heading a run of cards over the gradient backdrop.
struct CourseSectionHeader: View {
    let title: LocalizedStringResource

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .textCase(.uppercase)
            // Bright enough to read at 4.5:1 down at the gradient's lighter teal end.
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

struct CoursePlaybackMenu: View {
    let resource: String
    let onSelect: (String, PlaybackMode) -> Void

    var body: some View {
        Menu {
            PlaybackModeButtons { mode in onSelect(resource, mode) }
        } label: {
            Image(systemName: "ellipsis.circle")
                .foregroundStyle(.secondary)
                .padding(16)
        }
        .accessibilityLabel(Text(.courseSelectAccessibilityPlayOptions))
    }
}

private struct PickerBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            // Force the light scheme so `.regularMaterial` cards render as bright frosted glass
            // that pops against the dark gradient, with dark `.primary`/`.secondary` text legible
            // on them. The hero and nav-bar text are set to white explicitly, so they stay light.
            .environment(\.colorScheme, .light)
            .background {
                LinearGradient(
                    colors: [
                        Color(red: 0.04, green: 0.12, blue: 0.28),
                        Color(red: 0.06, green: 0.30, blue: 0.42),
                        Color(red: 0.10, green: 0.44, blue: 0.45)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            }
    }
}
