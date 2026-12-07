import SwiftUI

extension Color {
    static let correctGreen = Color(red: 0.45, green: 0.75, blue: 0.50)
    static let missedRed = Color(red: 0.86, green: 0.42, blue: 0.34)

    // Answer-button feedback. A clear green/red (rather than the map's muted badge tones)
    // so the result reads instantly; the text variants are darker for contrast on a tint.
    static let answerCorrect = Color(
        light: Color(red: 0.16, green: 0.62, blue: 0.32),
        dark: Color(red: 0.35, green: 0.80, blue: 0.48)
    )
    static let answerCorrectText = Color(
        light: Color(red: 0.07, green: 0.40, blue: 0.18),
        dark: Color(red: 0.60, green: 0.90, blue: 0.66)
    )
    static let answerWrong = Color(
        light: Color(red: 0.82, green: 0.24, blue: 0.20),
        dark: Color(red: 0.95, green: 0.42, blue: 0.38)
    )
    static let answerWrongText = Color(
        light: Color(red: 0.60, green: 0.13, blue: 0.11),
        dark: Color(red: 1.0, green: 0.68, blue: 0.64)
    )

    /// A colour that switches between `light` and `dark` with the interface style.
    init(light: Color, dark: Color) {
        self.init(
            uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
            }
        )
    }
}

extension ShapeStyle where Self == Color {
    static var correctGreen: Color { .correctGreen }
    static var missedRed: Color { .missedRed }
}
