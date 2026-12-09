import Foundation
import Observation

/// Runs the game on the map: loads courses and the basemap, drives the session's state
/// machine (camera flights, answer feedback, saving progress) and handles leaving,
/// replaying and choosing another course. `GameScreen` renders its state.
@MainActor
@Observable
final class GameStore {
    /// Loads a course and its places by resource name. Tests pass in fixtures instead.
    typealias CourseLoader = @MainActor (String) throws -> (course: Course, places: [String: Place])

    /// What the completion sheet shows, captured when the course finishes so the sheet keeps
    /// rendering correctly after `session` is cleared.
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
    /// World-land feature IDs the active course hides so its higher-resolution
    /// polygons render cleanly. Kept in step with `mapPlaces` (set when a course
    /// loads) rather than read from `session`, so tearing down the session on
    /// quit doesn't briefly re-reveal the coarse background behind the still-
    /// present course polygons.
    private(set) var backgroundExcludeIds: [String] = []
    private(set) var backgroundPlaces: [Place] = []
    private(set) var lakePlaces: [Place] = []
    /// Internal border lines (e.g. ROI/NI) for the active course, or empty when it has none.
    private(set) var borderPaths: [[Coordinate]] = []
    private(set) var overviewBBox = BoundingBox(
        minLatitude: -60,
        maxLatitude: 75,
        minLongitude: -130,
        maxLongitude: 60
    )
    private(set) var selectedCourseResource: String?
    private(set) var allCourses: [String: Course] = [:]
    /// Set when a course finishes. The completion sheet is presented whenever this is non-nil.
    private(set) var completionData: CompletionData?
    /// The just-answered place, whose label shows enlarged until the flight to the next place
    /// lands. After the last answer it stays set until the course closes or restarts.
    private(set) var arrivalPlaceId: String?
    var isCourseSelectPresented = true
    /// The flight or feedback pause `handleStateChange` last started. Camera flights can't be
    /// cancelled, so restarting waits for it rather than flying two routes at once.
    private var stateChangeTask: Task<Void, Never>?
    /// The place this visit to the course started at: 0, or the saved place when resuming.
    /// Progress is only saved once the player answers beyond it, so opening a course and
    /// leaving without answering never replaces the saved game.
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

    /// The sheet can't be swiped away (it collapses instead), so it only closes when
    /// Play Again or New Course clears `completionData`.
    var isCompletionSheetPresented: Bool {
        get { completionData != nil }
        set { if !newValue { completionData = nil } }
    }

    // MARK: - Fast Play

    private var feedbackPauseDuration: Duration {
        featureFlags.flags.isFastPlayEnabled ? .milliseconds(150) : .seconds(1.5)
    }

    /// How long the last answer's label stays enlarged, counted from the answer.
    var lastAnswerLabelHold: Duration {
        featureFlags.flags.isFastPlayEnabled ? .milliseconds(400) : .seconds(2.5)
    }

    /// Speeds up camera flights while Fast Play is on. `GameScreen` calls this when the flag changes.
    func syncAnimationSpeed() {
        camera.animationScale = featureFlags.flags.isFastPlayEnabled ? 0.15 : 1.0
    }

    // MARK: - Course select actions

    // These return the loading task so tests can wait for it.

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

    /// Starts the course again from its first place, in the same playback mode, as if the
    /// player had left and reopened it. Dropping the session first stops a pending feedback
    /// pause from advancing the new one, and the new run waits for any flight to land.
    /// Returns the task that starts the new run, so tests can wait for it.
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

    /// A session's playback is fixed at creation, so start a new one the same way the
    /// course picker's Shuffle option does.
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

    /// `GameScreen` calls this whenever the session's state changes. Returns the flight or
    /// feedback-pause task it starts, if any, so tests can wait for it.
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

    /// Loads everything the course picker and the basemap need. Called once at launch.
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

    /// Shows a newly loaded course's places and frames the camera on its overview.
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
        // Let players pinch out a little past the course overview, but no further.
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

    /// The manual zoom-in ceiling for a course: the tightest framing any node uses
    /// (honouring per-node camera overrides), plus 50% headroom. This lets a player
    /// zoom in at least as close as the game scripted when reviewing a completed
    /// course, even for small, densely-packed places like the English counties.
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
        // Frame the interactive places only; backdrop context land (e.g. Scotland)
        // shouldn't widen the course's opening overview.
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
