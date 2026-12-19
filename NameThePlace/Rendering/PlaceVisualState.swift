enum PlaceVisualState {
    case current
    case context
    case visitedCorrect
    case visitedMissed
    case contextVisitedCorrect
    case contextVisitedMissed
    case neutral

    var iconSymbol: String? {
        switch self {
        case .visitedCorrect: "checkmark"
        case .visitedMissed: "xmark"
        default: nil
        }
    }
}
