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
    private(set) var currentNodeIndex: Int = 0
    private(set) var currentQuestion: Question?
    private(set) var correctPlaceIds: Set<String> = []
    private(set) var missedPlaceIds: Set<String> = []
    /// Context places (e.g. parent countries) marked correct/missed alongside their capital — rendered without badges.
    private(set) var contextCorrectPlaceIds: Set<String> = []
    private(set) var contextMissedPlaceIds: Set<String> = []

    // MARK: Private

    private let course: Course
    private let places: [String: Place]

    @ObservationIgnored private var recentlyAnsweredPlaceId: String?

    // MARK: Init

    init(course: Course, places: [String: Place]) {
        self.course = course
        self.places = places
    }

    // MARK: - Public API

    func start() {
        guard !course.nodes.isEmpty else { return }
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

    /// Call after the answer-feedback animation ends to advance to the next node.
    func continueToNext() {
        guard case .answered = state else { return }
        let nextIndex = currentNodeIndex + 1
        if nextIndex < course.nodes.count {
            setCurrentNode(at: nextIndex)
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

    /// The framing bbox of the node immediately before the current one, used by the renderer
    /// to compute the intermediate pull-back frame during a node-to-node transition.
    var previousFrameBBox: BoundingBox? {
        let prevIndex = currentNodeIndex - 1
        guard prevIndex >= 0 else { return nil }
        let prevNode = course.nodes[prevIndex]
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
        return BoundingBox(
            minLatitude: min(b.minLatitude, c.latitude),
            maxLatitude: max(b.maxLatitude, c.latitude),
            minLongitude: min(b.minLongitude, c.longitude),
            maxLongitude: max(b.maxLongitude, c.longitude)
        )
    }

    /// Ordered centroids from the first node through the current one, used to draw the route trail.
    var trailCentroids: [Coordinate] {
        guard state != .idle else { return [] }
        return course.nodes[0...currentNodeIndex].compactMap { places[$0.placeId]?.pinCoordinate }
    }

    var courseTitle: String { course.title }
    var totalNodeCount: Int { course.nodes.count }
    var showContextLabels: Bool { course.showContextLabels }
    var contextPlaceIds: [String] { currentNode?.contextPlaceIds ?? [] }

    /// Name and optional flag emoji for nodes answered incorrectly, in route order.
    var missedPlaceEntries: [(name: String, flagEmoji: String?)] {
        course.nodes.compactMap { node in
            guard missedPlaceIds.contains(node.placeId), let place = places[node.placeId] else {
                return nil
            }
            return (name: place.name, flagEmoji: place.flagEmoji)
        }
    }

    /// Fraction of nodes completed, in [0, 1].
    var progress: Double {
        guard totalNodeCount > 0 else { return 0 }
        return Double(currentNodeIndex) / Double(totalNodeCount)
    }

    /// Resets all progress and restarts the course from the first node.
    func restart() {
        correctPlaceIds = []
        missedPlaceIds = []
        contextCorrectPlaceIds = []
        contextMissedPlaceIds = []
        recentlyAnsweredPlaceId = nil
        currentQuestion = nil
        setCurrentNode(at: 0)
        state = .framingNode
    }

    // MARK: - Private helpers

    private func setCurrentNode(at index: Int) {
        currentNodeIndex = index
        currentNode = course.nodes[index]
    }

    // MARK: - Question generation

    private func makeQuestion(for node: Node) -> Question? {
        guard let correctPlace = places[node.placeId] else { return nil }
        let distractors = selectDistractors(for: correctPlace, node: node)
        let options = ([correctPlace] + distractors).shuffled()
        return Question(node: node, correctPlace: correctPlace, options: options)
    }

    private func selectDistractors(for place: Place, node: Node) -> [Place] {
        // Explicit override list takes priority over the distance algorithm.
        if let overrideIds = node.distractorPoolOverride {
            return overrideIds.compactMap { places[$0] }
        }
        // Exclude the correct place, the immediately-previous node's place (recency window = 1),
        // and any explicitly blacklisted place IDs for this node.
        var excluded: Set<String> = [place.id]
        if let recent = recentlyAnsweredPlaceId { excluded.insert(recent) }
        node.distractorExcludeIds?.forEach { excluded.insert($0) }
        return places.values.filter { $0.kind == place.kind && !excluded.contains($0.id) }.sorted {
            euclideanDistance(from: place.centroid, to: $0.centroid)
                < euclideanDistance(from: place.centroid, to: $1.centroid)
        }.prefix(3).map { $0 }
    }

    /// Euclidean distance in lat/lon degrees — sufficient for sorting nearby places as distractors.
    private func euclideanDistance(from a: Coordinate, to b: Coordinate) -> Double {
        let dlat = b.latitude - a.latitude
        let dlon = b.longitude - a.longitude
        return (dlat * dlat + dlon * dlon).squareRoot()
    }
}
