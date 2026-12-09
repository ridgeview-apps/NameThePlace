import SwiftUI

// Stand-ins for iOS 26 APIs while older iOS versions are still supported: each uses the iOS 26
// API where it can. Keep `#available` checks here, so they can all go when the minimum moves up.

extension View {
    /// A circular Liquid Glass button on iOS 26+, a `material` disc with a soft shadow on earlier
    /// versions. A thinner material lets more of a dark background show through, closer to glass.
    @ViewBuilder func circularGlassButtonOrMaterial(material: Material = .regularMaterial) -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glass).buttonBorderShape(.circle)
        } else {
            self.buttonStyle(.plain)
                .padding(7)
                .background(material, in: Circle())
                .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
        }
    }
}

struct CloseButton: View {
    let action: () -> Void

    var body: some View {
        if #available(iOS 26.0, *) {
            Button(role: .close, action: action)
        } else {
            Button(action: action) {
                Label {
                    Text(.commonClose)
                } icon: {
                    Image(systemName: "xmark")
                }
            }
        }
    }
}
