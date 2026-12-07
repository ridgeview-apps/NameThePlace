import SwiftUI

/// Fades out the bottom edge of a scroll view while more content remains below the
/// fold, signalling that the list scrolls. The cue eases away once scrolled to the end.
///
/// The fade animation is scoped to the gradient itself rather than the scroll view, so
/// the animated transaction never touches the scroll geometry and nudges the initial
/// content offset.
private struct ScrollBottomFade: ViewModifier {
    var fadeHeight: CGFloat = 36
    @State private var hasContentBelow = false

    func body(content: Content) -> some View {
        content
            .mask(alignment: .bottom) {
                VStack(spacing: 0) {
                    Rectangle().fill(.black)
                    LinearGradient(
                        colors: [.black, hasContentBelow ? .clear : .black],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: fadeHeight)
                    .animation(.easeInOut(duration: 0.2), value: hasContentBelow)
                }
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.containerSize.height
                    < geometry.contentSize.height - 1
            } action: { _, newValue in
                hasContentBelow = newValue
            }
    }
}

extension View {
    /// Applies a soft bottom fade cue to a scroll view when more content lies below the fold.
    func scrollBottomFade(height: CGFloat = 36) -> some View {
        modifier(ScrollBottomFade(fadeHeight: height))
    }
}
