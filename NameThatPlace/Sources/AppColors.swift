import SwiftUI

extension Color {
    static let correctGreen = Color(red: 0.45, green: 0.75, blue: 0.50)
}

extension ShapeStyle where Self == Color {
    static var correctGreen: Color { .correctGreen }
}
