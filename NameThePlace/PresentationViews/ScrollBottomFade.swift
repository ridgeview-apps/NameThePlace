import SwiftUI

/// The fade animation is scoped to the gradient, not the scroll view: animating the scroll view
/// nudged its initial content offset.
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
    func scrollBottomFade(height: CGFloat = 36) -> some View {
        modifier(ScrollBottomFade(fadeHeight: height))
    }
}
