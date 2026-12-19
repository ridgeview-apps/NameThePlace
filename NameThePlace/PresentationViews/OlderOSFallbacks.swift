import SwiftUI


extension View {
    /// Liquid Glass on iOS 26+; a `material` disc with a soft shadow before.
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
