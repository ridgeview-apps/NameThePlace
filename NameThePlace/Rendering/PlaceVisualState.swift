/// The visual role a place plays in the current course session. The colours for each
/// role live in `MapTheme`; this enum carries only the role and its badge glyph.
enum PlaceVisualState {
    case current
    case context
    case visitedCorrect
    case visitedMissed
    /// Country polygon visited as context during a capital question — same colours as visited but no badge.
    case contextVisitedCorrect
    case contextVisitedMissed
    case neutral

    /// SF Symbol name for the centroid badge, or nil if this role shows no badge.
    var iconSymbol: String? {
        switch self {
        case .visitedCorrect: "checkmark"
        case .visitedMissed: "xmark"
        default: nil
        }
    }
}
