import Foundation

/// What `GameScreen` passes to `MapView` and the overlays, derived from the session.
///
/// These read only session and course state, never the camera's per-frame properties, so
/// `GameScreen` re-renders when the game moves on rather than on every animation frame.
/// Anything that tracks flight progress (e.g. the scale of `arrivalLabel`) is worked out
/// inside `MapView`, which already redraws per frame.
extension GameStore {
    /// True from the first flight until the course finishes.
    var isPlaying: Bool {
        guard let state = session?.state else { return false }
        return state != .idle && state != .finished
    }

    var isQuestionPanelVisible: Bool {
        switch session?.state {
        case .questionShown, .answered: true
        default: false
        }
    }

    var mapPulseStyle: MapPulseStyle {
        guard let session, isQuestionPanelVisible, let question = session.currentQuestion
        else { return .none }
        switch question.node.questionType {
        case .mcqCountryName, .mcqCountyName, .mcqCouncilAreaName:
            // For micro-states (e.g. the City of London) whose polygon is too small to
            // pulse visibly at any useful geographic zoom, fall back to the pin ring used
            // for capital questions.
            if let place = session.currentPlace, place.isMicroState { return .capital }
            return .country
        case .mcqCapitalName: return .capital
        case .mcqStateName, .mcqRegionName: return .country
        case .mcqStateCapitalName, .mcqRegionCapitalName: return .capital
        }
    }

    /// Not gated on the question panel like `mapPulseStyle`: travel happens while the panel is
    /// hidden, and `currentNode` is already the destination by then.
    var mapTravelMarker: TravelMarkerStyle {
        guard let questionType = session?.currentNode?.questionType else { return .airplane }
        switch questionType {
        case .mcqCountryName, .mcqCapitalName: return .airplane
        case .mcqStateName, .mcqStateCapitalName, .mcqRegionName, .mcqRegionCapitalName,
            .mcqCountyName, .mcqCouncilAreaName:
            return .arrow
        }
    }

    /// Background layer with course countries removed so their higher-resolution
    /// course polygons render cleanly without the 110m background shape showing through.
    var filteredBackgroundPlaces: [Place] {
        let excludedIds = Set(mapPlaces.map(\.id)).union(backgroundExcludeIds)
        return backgroundPlaces.filter { !excludedIds.contains($0.id) }
    }

    var visualStates: [String: PlaceVisualState] {
        var states: [String: PlaceVisualState] = [:]
        for place in mapPlaces { states[place.id] = .neutral }
        guard let session else { return states }
        if let id = session.currentPlace?.id { states[id] = .current }
        for id in session.contextPlaceIds { states[id] = .context }
        for id in session.contextCorrectPlaceIds { states[id] = .contextVisitedCorrect }
        for id in session.contextMissedPlaceIds { states[id] = .contextVisitedMissed }
        for id in session.correctPlaceIds { states[id] = .visitedCorrect }
        for id in session.missedPlaceIds { states[id] = .visitedMissed }
        return states
    }

    /// The just-answered place, surfaced to the map only during the `.answered` feedback window
    /// so it can stamp an animated tick badge at that location.
    var answerFeedback: AnswerFeedback? {
        guard let session, case .answered(let isCorrect) = session.state,
            let place = session.currentPlace
        else { return nil }
        return AnswerFeedback(
            placeId: place.id,
            coordinate: place.pinCoordinate,
            isCorrect: isCorrect
        )
    }

    /// The just-answered place's enlarged label. Only the phase is set here; `MapView` works
    /// out the scale from the camera's flight progress, so this doesn't change per frame.
    var arrivalLabel: ArrivalLabel? {
        guard let session, let placeId = arrivalPlaceId else { return nil }
        switch session.state {
        case .answered:
            // The last answer has no flight to follow, so it shrinks after a pause instead.
            let isLastAnswer = session.sessionQuestionNumber >= session.totalNodeCount
            return ArrivalLabel(
                placeId: placeId,
                phase: isLastAnswer ? .shrinksAfter(lastAnswerLabelHold) : .held
            )
        case .framingNode:
            return ArrivalLabel(placeId: placeId, phase: .followsFlight)
        case .finished:
            // Same phase as during the last answer, so the pause carries on rather than restarting.
            return ArrivalLabel(placeId: placeId, phase: .shrinksAfter(lastAnswerLabelHold))
        default:
            return nil
        }
    }
}
