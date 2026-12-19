import Foundation
import Observation

@MainActor
@Observable
final class GameStore {
    typealias CourseLoader = @MainActor (String) throws -> (course: Course, places: [String: Place])

    struct CompletionData {
        let courseTitle: String
        let correctCount: Int
        let totalCount: Int
        let missedEntries: [(name: String, flagEmoji: String?)]
        let playbackMode: PlaybackMode
        let requestsReview: Bool
    }

    // MARK: - State

    /// A constant, so views that read `camera` don't re-render as it moves. Only `MapView`
    /// observes its per-frame properties.
    let camera = CameraState()
    private(set) var session: CourseSession?
    private(set) var mapPlaces: [Place] = []
    /// Set with `mapPlaces` rather than read from `session`, so quitting doesn't briefly show
    /// the coarse background under the still-drawn course polygons.
    private(set) var backgroundExcludeIds: [String] = []
    private(set) var backgroundPlaces: [Place] = []
    private(set) var lakePlaces: [Place] = []
    private(set) var borderPaths: [[Coordinate]] = []
    private(set) var overviewBBox = BoundingBox(
        minLatitude: -60,
        maxLatitude: 75,
        minLongitude: -130,
        maxLongitude: 60
    )
    private(set) var selectedCourseResource: String?
    private(set) var allCourses: [String: Course] = [:]
    private(set) var completionData: CompletionData?
    /// Set from an answer until the next flight lands; after the last answer, until the course
    /// closes or restarts.
    private(set) var arrivalPlaceId: String?
    var isCourseSelectPresented = true
    /// The flight or feedback pause `handleStateChange` last started. Camera flights can't be
    /// cancelled, so restarting waits for it rather than flying two routes at once.
    private var stateChangeTask: Task<Void, Never>?
    /// 0, or the saved place when resuming.
    private var visitStartNodeIndex = 0

    private let progress: ProgressStore
    private let featureFlags: FeatureFlagsStore
    private let reviewPrompt: ReviewPromptStore
    private let loadCourse: CourseLoader

    init(
        progress: ProgressStore,
        featureFlags: FeatureFlagsStore,
        reviewPrompt: ReviewPromptStore,
        loadCourse: @escaping CourseLoader = GameStore.bundledCourse
    ) {
        self.progress = progress
        self.featureFlags = featureFlags
        self.reviewPrompt = reviewPrompt
        self.loadCourse = loadCourse
        syncAnimationSpeed()
    }

    static func bundledCourse(_ resource: String) throws -> (course: Course, places: [String: Place]) {
        let course = try PlaceLoader.course(fromResource: resource)
        return (course, try PlaceLoader.places(fromResource: course.placesResource))
    }

    var isCompletionSheetPresented: Bool {
        get { completionData != nil }
        set { if !newValue { completionData = nil } }
    }

    // MARK: - Fast Play

    private var feedbackPauseDuration: Duration {
        featureFlags.flags.isFastPlayEnabled ? .milliseconds(150) : .seconds(1.5)
    }

    /// Counted from the answer.
    var lastAnswerLabelHold: Duration {
        featureFlags.flags.isFastPlayEnabled ? .milliseconds(400) : .seconds(2.5)
    }

    func syncAnimationSpeed() {
        camera.animationScale = featureFlags.flags.isFastPlayEnabled ? 0.15 : 1.0
    }

    // MARK: - Course select actions

    @discardableResult func startCourse(_ resource: String, playback: PlaybackMode) -> Task<Void, Never> {
        isCourseSelectPresented = false
        selectedCourseResource = resource
        return Task { loadAndStart(courseResource: resource, playback: playback) }
    }

    @discardableResult func resume(_ savedSession: SavedCourseSession) -> Task<Void, Never> {
        isCourseSelectPresented = false
        selectedCourseResource = savedSession.courseResource
        return Task { loadAndResume(savedSession) }
    }

    @discardableResult func startOver(
        _ savedSession: SavedCourseSession,
        playback: PlaybackMode
    ) -> Task<Void, Never> {
        let resource = savedSession.courseResource
        progress.deleteSavedSession(for: resource)
        return startCourse(resource, playback: playback)
    }

    func discardProgress(_ savedSession: SavedCourseSession) {
        progress.deleteSavedSession(for: savedSession.courseResource)
    }

    // MARK: - In-game actions

    func returnToCurrentPlace() {
        guard let session, let bbox = session.currentFrameBBox else { return }
        Task {
            await camera.animateTo(
                bbox,
                paddingFraction: session.currentFramePaddingFraction,
                maxPlaceSize: CameraState.maxFramedPlaceSize,
                duration: 0.7
            )
        }
    }

    func leaveCourse() {
        saveSessionProgress()
        closeCourse()
    }

    /// Drops the session first so a pending feedback pause can't advance the new run, which
    /// waits for any flight to land.
    @discardableResult func restartCourse() -> Task<Void, Never>? {
        guard let resource = selectedCourseResource, let playback = session?.playbackMode else {
            return nil
        }
        deleteSavedSession()
        session = nil
        arrivalPlaceId = nil
        let pendingTask = stateChangeTask
        return Task {
            await pendingTask?.value
            loadAndStart(courseResource: resource, playback: playback)
        }
    }

    // MARK: - Completion actions

    func replay() {
        completionData = nil
        arrivalPlaceId = nil
        visitStartNodeIndex = 0
        session?.restart()
    }

    /// Playback is fixed per session, so this starts a new one (unlike `replay()`).
    @discardableResult func shuffle() -> Task<Void, Never>? {
        completionData = nil
        guard let resource = selectedCourseResource else { return nil }
        return Task { loadAndStart(courseResource: resource, playback: .random) }
    }

    func chooseCourse() {
        deleteSavedSession()
        closeCourse()
    }

    /// Called once the completion sheet has asked for a review.
    func reviewRequested() {
        reviewPrompt.recordReviewRequested()
    }

    private func closeCourse() {
        session = nil
        selectedCourseResource = nil
        completionData = nil
        arrivalPlaceId = nil
        isCourseSelectPresented = true
    }

    // MARK: - State machine

    @discardableResult func handleStateChange(_ state: SessionState) -> Task<Void, Never>? {
        let task = startStateChangeWork(for: state)
        if let task { stateChangeTask = task }
        return task
    }

    private func startStateChangeWork(for state: SessionState) -> Task<Void, Never>? {
        switch state {
        case .framingNode:
            saveSessionProgress()
            guard let session, let bbox = session.currentFrameBBox else { return nil }
            let previousBBox = session.previousFrameBBox
            let paddingFraction = session.currentFramePaddingFraction
            let startDuration = session.currentNode?.startAnimationDuration
            return Task {
                await camera.travelTo(
                    bbox,
                    from: previousBBox,
                    arrivingPaddingFraction: paddingFraction,
                    courseStartDuration: startDuration
                )
                // The departed place's label has shrunk back to normal size by now.
                arrivalPlaceId = nil
                session.showQuestion()
            }
        case .answered:
            saveSessionProgress()
            arrivalPlaceId = session?.currentPlace?.id
            return Task {
                try? await Task.sleep(for: feedbackPauseDuration)
                // Zero the trail reveal only when another node is about to be added.
                // On the final answer there is no follow-up travelTo call to restore
                // progress to 1, so resetting here would hide the last completed segment.
                if let session, session.sessionQuestionNumber < session.totalNodeCount {
                    camera.trailRevealProgress = 0.0
                }
                session?.continueToNext()
            }
        case .finished:
            deleteSavedSession()
            saveRecord()
            Task { await camera.animateTo(overviewBBox, paddingFraction: 0.05, duration: 1.5) }
            if let session {
                let correctCount = session.correctPlaceIds.count
                completionData = CompletionData(
                    courseTitle: session.courseTitle,
                    correctCount: correctCount,
                    totalCount: session.totalNodeCount,
                    missedEntries: session.missedPlaceEntries,
                    playbackMode: session.playbackMode,
                    requestsReview: reviewPrompt.recordFinishedCourse(
                        correctCount: correctCount,
                        totalCount: session.totalNodeCount
                    )
                )
            }
            return nil
        default: return nil
        }
    }

    // MARK: - Persistence

    private func saveRecord() {
        guard let resource = selectedCourseResource, let session else { return }
        progress.saveRecord(
            courseResource: resource,
            correctCount: session.correctPlaceIds.count,
            totalCount: session.totalNodeCount
        )
    }

    private func saveSessionProgress() {
        guard let resource = selectedCourseResource else { return }
        if let session {
            guard session.savedProgressNodeIndex != visitStartNodeIndex else { return }
            progress.saveProgress(courseResource: resource, session: session)
        } else {
            progress.deleteSavedSession(for: resource)
        }
    }

    private func deleteSavedSession() {
        guard let resource = selectedCourseResource else { return }
        progress.deleteSavedSession(for: resource)
    }

    // MARK: - Data loading

    /// Call once at launch.
    func loadMapData() {
        loadAllCourseMeta()
        loadBackground()
        loadLakes()
    }

    private func loadAndStart(courseResource: String, playback: PlaybackMode) {
        do {
            let (course, placesById) = try loadCourse(courseResource)
            prepareMap(course: course, places: placesById)
            let newSession = CourseSession(
                course: course,
                places: placesById,
                playback: playback
            )
            visitStartNodeIndex = 0
            session = newSession
            newSession.start()
        } catch {
            selectedCourseResource = nil
            isCourseSelectPresented = true
        }
    }

    private func loadAndResume(_ savedSession: SavedCourseSession) {
        do {
            let (course, placesById) = try loadCourse(savedSession.courseResource)
            prepareMap(course: course, places: placesById)
            visitStartNodeIndex = savedSession.currentNodeIndex
            session = CourseSession(
                course: course,
                places: placesById,
                orderedNodes: course.nodes,
                savedPlayOrderPlaceIds: savedSession.playOrderPlaceIds,
                currentNodeIndex: savedSession.currentNodeIndex,
                correctPlaceIds: Set(savedSession.correctPlaceIds),
                missedPlaceIds: Set(savedSession.missedPlaceIds),
                playback: savedSession.playbackMode
            )
        } catch {
            selectedCourseResource = nil
            isCourseSelectPresented = true
        }
    }

    private func prepareMap(course: Course, places placesById: [String: Place]) {
        overviewBBox = computedOverviewBBox(for: placesById)
        mapPlaces = Array(placesById.values)
        arrivalPlaceId = nil
        backgroundExcludeIds = course.backgroundExcludeIds
        borderPaths =
            course.borderOverlayResource
            .flatMap { try? PlaceLoader.borderPaths(fromResource: $0) } ?? []
        camera.maxContentZoom = contentZoomCeiling(for: course, places: placesById)
        camera.frame(overviewBBox, paddingFraction: 0.05)
        camera.minContentZoom = camera.zoomScale * 0.75
    }

    private func loadAllCourseMeta() {
        for entry in CourseCatalogue.allCourseEntries {
            if let course = try? PlaceLoader.course(fromResource: entry.resource) {
                allCourses[entry.resource] = course
            }
        }
    }

    private func loadBackground() {
        if let places = try? PlaceLoader.places(fromResource: "world-land", strict: false) {
            backgroundPlaces = Array(places.values)
        }
    }

    private func loadLakes() {
        if let places = try? PlaceLoader.places(fromResource: "lakes", strict: false) {
            lakePlaces = Array(places.values)
        }
    }

    private func contentZoomCeiling(for course: Course, places: [String: Place]) -> Double {
        let tightest = course.nodes.compactMap { node -> Double? in
            guard let bbox = node.cameraOverride?.bbox ?? places[node.placeId]?.bbox else {
                return nil
            }
            let padding = node.cameraOverride?.paddingFraction ?? 0.15
            return camera.frameParameters(
                for: bbox,
                paddingFraction: padding,
                maxPlaceSize: CameraState.maxFramedPlaceSize
            ).zoomScale
        }.max()
        guard let tightest else { return 20_000.0 }
        return max(20_000.0, tightest * 1.5)
    }

    private func computedOverviewBBox(for places: [String: Place]) -> BoundingBox {
        // Backdrop land (e.g. Scotland around the English counties) mustn't widen the overview.
        let framed = places.values.filter { $0.kind != .backdrop }
        let bboxes = (framed.isEmpty ? Array(places.values) : framed).map(\.bbox)
        guard let first = bboxes.first else {
            return BoundingBox(minLatitude: 0, maxLatitude: 0, minLongitude: 0, maxLongitude: 0)
        }
        let bbox = bboxes.dropFirst().reduce(first) { partialResult, bbox in
            partialResult.union(bbox)
        }
        let pad = 4.0
        return BoundingBox(
            minLatitude: bbox.minLatitude - pad,
            maxLatitude: bbox.maxLatitude + pad,
            minLongitude: bbox.minLongitude - pad,
            maxLongitude: bbox.maxLongitude + pad
        )
    }
}
