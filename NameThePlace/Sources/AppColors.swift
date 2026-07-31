import SwiftUI

extension Color {
    static let correctGreen = Color(red: 0.45, green: 0.75, blue: 0.50)
    static let missedRed = Color(red: 0.86, green: 0.42, blue: 0.34)
}

extension ShapeStyle where Self == Color {
    static var correctGreen: Color { .correctGreen }
    static var missedRed: Color { .missedRed }
}
