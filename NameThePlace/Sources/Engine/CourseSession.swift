import Foundation
import Observation

// MARK: - Session state

/// The phase the course session is currently in.
/// The view layer drives transitions by calling the corresponding CourseSession methods.
enum SessionState: Equatable {
    /// Not yet started.
    case idle
    /// Camera should animate to `currentNode`'s target bbox.
    /// View calls `showQuestion()` once the framing animation completes.
    case framingNode
    /// MCQ panel is visible. View calls `submitAnswer(_:)` on selection.
    case questionShown
    /// Answer feedback is shown briefly.
    /// View calls `continueToNext()` once the feedback animation ends.
    case answered(isCorrect: Bool)
    /// Course complete.
    case finished
}

/// How a course's resolved route is walked during a play session.
/// `inOrder` follows the given route order; `reverseOrder` walks it backward; `random` shuffles it
/// fresh at each start/restart.
enum PlaybackMode: String, Codable, Sendable {
    case inOrder
    case reverseOrder
    case random
}

// MARK: - Engine

/// The domain-agnostic game engine: drives course/node progression, generates questions,
/// selects distractors, and tracks the player's result per node.
///
/// The rendering layer (MapView, question panel) observes this object and animates in
/// response to state changes. The engine itself has no knowledge of maps, Canvas, or SwiftUI.
@MainActor @Observable final class CourseSession {

    // MARK: Observable state

    private(set) var state: SessionState = .idle
    private(set) var currentNode: Node?
    /// 0-based position within this play session (indexes into `playOrder`).
    private(set) var sessionNodeIndex: Int = 0
    private(set) var currentQuestion: Question?
    private(set) var correctPlaceIds: Set<String> = []
    private(set) var missedPlaceIds: Set<String> = []
    /// Context places (e.g. parent countries) marked correct/missed alongside their capital — rendered without badges.
    private(set) var contextCorrectPlaceIds: Set<String> = []
    private(set) var contextMissedPlaceIds: Set<String> = []

    // MARK: Private

    private let course: Course
    private let places: [String: Place]
    /// The resolved route in the player's chosen order (custom or authored default).
    /// `.random` playback shuffles a copy of this into `playOrder` at each start/restart.
    private let baseOrder: [Node]
    private let playback: PlaybackMode
    /// The nodes in the order they'll actually be played this session. All progression
    /// indexes into this array. Rebuilt on `start()`/`restart()` so random mode reshuffles.
    private var playOrder: [Node] = []

    @ObservationIgnored private var recentlyAnsweredPlaceId: String?

    // MARK: Init

    /// - Parameter orderedNodes: the route in play order (custom or authored default);
    ///   the caller resolves any saved reordering before constructing the session.
    init(
        course: Course,
        places: [String: Place],
        orderedNodes: [Node]? = nil,
        playback: PlaybackMode = .inOrder
    ) {
        self.course = course
        self.places = places
        self.baseOrder = orderedNodes ?? course.nodes
        self.playback = playback
    }

    init(
        course: Course,
        places: [String: Place],
        orderedNodes: [Node],
        savedPlayOrderPlaceIds: [String],
        currentNodeIndex: Int,
        correctPlaceIds: Set<String>,
        missedPlaceIds: Set<String>,
        playback: PlaybackMode
    ) {
        self.course = course
        self.places = places
        self.baseOrder = orderedNodes
        self.playback = playback

        let nodesByPlaceId = Dictionary(uniqueKeysWithValues: orderedNodes.map { ($0.placeId, $0) })
        let savedOrder = savedPlayOrderPlaceIds.compactMap { nodesByPlaceId[$0] }
        playOrder = savedOrder.count == orderedNodes.count ? savedOrder : orderedNodes
        sessionNodeIndex = min(max(currentNodeIndex, 0), max(playOrder.count - 1, 0))
        self.correctPlaceIds = correctPlaceIds
        self.missedPlaceIds = missedPlaceIds
        rebuildContextProgress()
        recentlyAnsweredPlaceId = sessionNodeIndex > 0 ? playOrder[sessionNodeIndex - 1].placeId : nil
        setCurrentNode(at: sessionNodeIndex)
        state = .framingNode
    }

    // MARK: - Public API

    func start() {
        guard !baseOrder.isEmpty else { return }
        playOrder = resolvedPlayOrder()
        sessionNodeIndex = 0
        setCurrentNode(at: 0)
        state = .framingNode
    }

    /// Call after the framing animation completes so the MCQ panel can appear.
    func showQuestion() {
        guard state == .framingNode, let node = currentNode else { return }
        currentQuestion = makeQuestion(for: node)
        state = .questionShown
    }

    /// Call with the place ID the player selected.
    func submitAnswer(_ placeId: String) {
        guard state == .questionShown, let node = currentNode else { return }
        let isCorrect = placeId == node.placeId
        recentlyAnsweredPlaceId = node.placeId
        if isCorrect {
            correctPlaceIds.insert(node.placeId)
            node.contextPlaceIds?.forEach { contextCorrectPlaceIds.insert($0) }
        } else {
            missedPlaceIds.insert(node.placeId)
            node.contextPlaceIds?.forEach { contextMissedPlaceIds.insert($0) }
        }
        state = .answered(isCorrect: isCorrect)
    }

    /// Call after the answer-feedback animation ends to advance to the next node in play order,
    /// or finish the course after the last one.
    func continueToNext() {
        guard case .answered = state else { return }
        let nextSessionIndex = sessionNodeIndex + 1
        if nextSessionIndex < playOrder.count {
            sessionNodeIndex = nextSessionIndex
            setCurrentNode(at: nextSessionIndex)
            state = .framingNode
        } else {
            state = .finished
        }
    }

    // MARK: - Computed helpers

    /// The Place for the current node, if it exists in the loaded place dictionary.
    var currentPlace: Place? { currentNode.flatMap { places[$0.placeId] } }

    /// The framing bbox for the current node: uses `cameraOverride` if set, else the place's bbox
    /// expanded to guarantee the centroid is within the frame (handles countries like Denmark where
    /// the capital falls outside the polygon bbox due to island geography).
    var currentFrameBBox: BoundingBox? {
        guard let node = currentNode else { return nil }
        if let override = node.cameraOverride { return override.bbox }
        guard var bbox = places[node.placeId].map({ bboxIncludingCentroid(of: $0) }) else {
            return nil
        }
        // Union with context places so capital questions frame at country level, not city level.
        for contextId in node.contextPlaceIds ?? [] {
            if let contextPlace = places[contextId] {
                bbox = bbox.union(bboxIncludingCentroid(of: contextPlace))
            }
        }
        return bbox
    }

    var currentFramePaddingFraction: Double {
        currentNode?.cameraOverride?.paddingFraction ?? 0.15
    }

    /// The framing bbox of the node immediately before the current one in session order,
    /// used by the renderer to compute the intermediate pull-back frame during a node-to-node transition.
    var previousFrameBBox: BoundingBox? {
        guard sessionNodeIndex > 0 else { return nil }
        let prevNode = playOrder[sessionNodeIndex - 1]
        if let override = prevNode.cameraOverride { return override.bbox }
        guard var bbox = places[prevNode.placeId].map({ bboxIncludingCentroid(of: $0) }) else {
            return nil
        }
        for contextId in prevNode.contextPlaceIds ?? [] {
            if let contextPlace = places[contextId] {
                bbox = bbox.union(bboxIncludingCentroid(of: contextPlace))
            }
        }
        return bbox
    }

    private func bboxIncludingCentroid(of place: Place) -> BoundingBox {
        let b = place.bbox
        let c = place.centroid
        let centroidBox = BoundingBox(
            minLatitude: c.latitude,
            maxLatitude: c.latitude,
            minLongitude: c.longitude,
            maxLongitude: c.longitude
        )
        return b.union(centroidBox)
    }

    /// Ordered centroids in session order from the first node through the current one,
    /// used to draw the route trail.
    var trailCentroids: [Coordinate] {
        guard state != .idle else { return [] }
        return (0...sessionNodeIndex).compactMap { i in
            places[playOrder[i].placeId]?.pinCoordinate
        }
    }

    var courseTitle: String { course.title }
    var totalNodeCount: Int { baseOrder.count }
    /// 1-based question number within this play session.
    var sessionQuestionNumber: Int { sessionNodeIndex + 1 }
    var showContextLabels: Bool { course.showContextLabels }
    var backgroundExcludeIds: [String] { course.backgroundExcludeIds }
    var contextPlaceIds: [String] { currentNode?.contextPlaceIds ?? [] }

    /// Name and optional flag emoji for nodes answered incorrectly, in session order.
    var missedPlaceEntries: [(name: String, flagEmoji: String?)] {
        playOrder.compactMap { node in
            guard missedPlaceIds.contains(node.placeId), let place = places[node.placeId] else {
                return nil
            }
            return (name: place.name, flagEmoji: place.flagEmoji)
        }
    }

    /// Fraction of nodes completed, in [0, 1].
    var progress: Double {
        guard totalNodeCount > 0 else { return 0 }
        return Double(sessionNodeIndex) / Double(totalNodeCount)
    }

    /// Resets all progress and restarts the course from the first node in play order.
    /// In `.random` playback this reshuffles, so replaying gives a fresh route.
    func restart() {
        correctPlaceIds = []
        missedPlaceIds = []
        contextCorrectPlaceIds = []
        contextMissedPlaceIds = []
        recentlyAnsweredPlaceId = nil
        currentQuestion = nil
        playOrder = resolvedPlayOrder()
        sessionNodeIndex = 0
        setCurrentNode(at: 0)
        state = .framingNode
    }

    var playbackMode: PlaybackMode { playback }
    var playOrderPlaceIds: [String] { playOrder.map(\.placeId) }

    var savedProgressNodeIndex: Int? {
        guard !playOrder.isEmpty else { return nil }
        if case .answered = state {
            let nextIndex = sessionNodeIndex + 1
            return nextIndex < playOrder.count ? nextIndex : nil
        }
        if state == .finished { return nil }
        return sessionNodeIndex
    }

    // MARK: - Private helpers

    private func resolvedPlayOrder() -> [Node] {
        switch playback {
        case .inOrder: return baseOrder
        case .reverseOrder: return baseOrder.reversed()
        case .random: return baseOrder.shuffled()
        }
    }

    private func setCurrentNode(at sessionIndex: Int) {
        currentNode = playOrder[sessionIndex]
    }

    private func rebuildContextProgress() {
        contextCorrectPlaceIds = []
        contextMissedPlaceIds = []
        for node in playOrder {
            if correctPlaceIds.contains(node.placeId) {
                node.contextPlaceIds?.forEach { contextCorrectPlaceIds.insert($0) }
            }
            if missedPlaceIds.contains(node.placeId) {
                node.contextPlaceIds?.forEach { contextMissedPlaceIds.insert($0) }
            }
        }
    }

    // MARK: - Question generation

    private func makeQuestion(for node: Node) -> Question? {
        guard let correctPlace = places[node.placeId] else { return nil }
        let distractors = selectDistractors(for: correctPlace, node: node)
        let options = ([correctPlace] + distractors).shuffled()
        return Question(node: node, correctPlace: correctPlace, options: options)
    }

    private func selectDistractors(for place: Place, node: Node) -> [Place] {
        let excluded = distractorExclusions(for: place, node: node)

        // Explicit override list takes priority, but still respects session-level exclusions.
        if let overrideIds = node.distractorPoolOverride {
            var selectedIds: Set<String> = []
            var selected = overrideIds.compactMap { id -> Place? in
                guard
                    !excluded.contains(id),
                    let candidate = places[id],
                    candidate.kind == place.kind,
                    selectedIds.insert(id).inserted
                else { return nil }
                return candidate
            }
            if selected.count < 3 {
                selected.append(
                    contentsOf: nearestDistractorCandidates(
                        for: place,
                        excluding: excluded.union(selectedIds)
                    ).prefix(3 - selected.count)
                )
            }
            return Array(selected.prefix(3))
        }

        return Array(nearestDistractorCandidates(for: place, excluding: excluded).prefix(3))
    }

    private func distractorExclusions(for place: Place, node: Node) -> Set<String> {
        // Exclude the correct place, the immediately-previous node's place (recency window = 1),
        // the next node's place, and any explicitly blacklisted place IDs for this node.
        var excluded: Set<String> = [place.id]
        if let recent = recentlyAnsweredPlaceId { excluded.insert(recent) }
        if let next = nextSessionNodePlaceId { excluded.insert(next) }
        node.distractorExcludeIds?.forEach { excluded.insert($0) }
        return excluded
    }

    private var nextSessionNodePlaceId: String? {
        let nextSessionIndex = sessionNodeIndex + 1
        guard nextSessionIndex < playOrder.count else { return nil }
        return playOrder[nextSessionIndex].placeId
    }

    private func nearestDistractorCandidates(for place: Place, excluding excluded: Set<String>) -> [Place] {
        places.values.filter { $0.kind == place.kind && !excluded.contains($0.id) }.sorted {
            euclideanDistance(from: place.centroid, to: $0.centroid)
                < euclideanDistance(from: place.centroid, to: $1.centroid)
        }
    }

    /// Euclidean distance in lat/lon degrees — sufficient for sorting nearby places as distractors.
    private func euclideanDistance(from a: Coordinate, to b: Coordinate) -> Double {
        let dlat = b.latitude - a.latitude
        let dlon = b.longitude - a.longitude
        return (dlat * dlat + dlon * dlon).squareRoot()
    }
}
