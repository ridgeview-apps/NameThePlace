import SwiftUI

struct LeaveCourseButton: View {
    let action: () -> Void

    var body: some View {
        MapOverlayButton(systemName: "xmark", accessibilityLabel: .mapOverlayLeaveCourse, action: action)
            // The glass style colours its label with the tint, so pin this one to neutral.
            .tint(.primary)
    }
}

#Preview(traits: .sizeThatFitsLayout) {
    LeaveCourseButton {}
        .padding()
        .background(MapTheme.atlas.ocean)
}
