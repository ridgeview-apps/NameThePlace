import SwiftUI

extension View {
    func pickerBackground() -> some View {
        modifier(PickerBackground())
    }

    /// `.thickMaterial` (not `.regularMaterial`): over a translucent base, vibrancy washed out the
    /// secondary text and chevron.
    func courseCardBackground() -> some View {
        self
            .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 14))
            .shadow(color: .black.opacity(0.25), radius: 10, x: 0, y: 4)
    }
}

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
            // Forced light, so the cards stay bright frosted glass with dark text on the dark gradient.
            // The hero and nav-bar text are set to white explicitly.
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
