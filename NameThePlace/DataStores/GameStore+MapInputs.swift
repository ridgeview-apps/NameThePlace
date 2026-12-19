import Foundation

extension GameStore {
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
            // Micro-states (e.g. the City of London) are too small to pulse visibly, so they
            // get the capital questions' pin ring.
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
