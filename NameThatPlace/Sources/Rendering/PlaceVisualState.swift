import SwiftUI

/// The visual treatment applied to a place on the map, reflecting its role in the current course session.
enum PlaceVisualState {
    case current
    case context
    case visitedCorrect
    case visitedMissed
    /// Country polygon visited as context during a capital question — same colours as visited but no badge.
    case contextVisitedCorrect
    case contextVisitedMissed
    case neutral

    var fillColor: Color {
        switch self {
        case .current: .orange.opacity(0.7)
        case .context: .orange.opacity(0.30)
        case .visitedCorrect, .contextVisitedCorrect:
            Color(red: 0.45, green: 0.75, blue: 0.50, opacity: 0.65)
        case .visitedMissed, .contextVisitedMissed:
            Color(red: 0.85, green: 0.80, blue: 0.35, opacity: 0.70)
        case .neutral: Color(red: 0.84, green: 0.87, blue: 0.80, opacity: 0.85)
        }
    }

    var strokeColor: Color {
        switch self {
        case .current: .orange
        case .context: .orange.opacity(0.55)
        case .visitedCorrect, .contextVisitedCorrect:
            Color(red: 0.35, green: 0.65, blue: 0.40, opacity: 0.80)
        case .visitedMissed, .contextVisitedMissed:
            Color(red: 0.75, green: 0.70, blue: 0.25, opacity: 0.75)
        case .neutral: .white.opacity(0.55)
        }
    }

    var strokeWidth: CGFloat {
        switch self {
        case .current: 2.0
        case .context: 1.5
        case .visitedCorrect, .visitedMissed, .contextVisitedCorrect, .contextVisitedMissed: 1.2
        case .neutral: 0.5
        }
    }

    /// SF Symbol name and badge color for the centroid icon, or nil if no icon should be shown.
    var visitedIcon: (systemName: String, color: Color)? {
        switch self {
        case .visitedCorrect: ("checkmark", Color(red: 0.35, green: 0.65, blue: 0.40))
        case .visitedMissed:
            ("exclamationmark.circle.fill", Color(red: 0.75, green: 0.70, blue: 0.25))
        default: nil
        }
    }
}
