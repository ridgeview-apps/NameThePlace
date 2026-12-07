import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var camera = CameraState()
    @State private var entitlements = EntitlementStore()
    @State private var session: CourseSession?
    @State private var mapPlaces: [Place] = []
    /// World-land feature IDs the active course hides so its higher-resolution
    /// polygons render cleanly. Kept in step with `mapPlaces` (set when a course
    /// loads) rather than read from `session`, so tearing down the session on
    /// quit doesn't briefly re-reveal the coarse background behind the still-
    /// present course polygons.
    @State private var backgroundExcludeIds: [String] = []
    @State private var backgroundPlaces: [Place] = []
    @State private var lakePlaces: [Place] = []
    /// Internal border lines (e.g. ROI/NI) for the active course, or empty when it has none.
    @State private var borderPaths: [[Coordinate]] = []
    @State private var overviewBBox = BoundingBox(
        minLatitude: -60,
        maxLatitude: 75,
        minLongitude: -130,
        maxLongitude: 60
    )
    @State private var selectedCourseResource: String?
    @State private var showCourseSelect = true
    @State private var allCourses: [String: Course] = [:]
    @State private var showQuitConfirmation = false
    /// Set when a course finishes. The completion sheet is presented whenever this is non-nil.
    @State private var completionData: CompletionData? = nil
    @AppStorage("featureFlag.fastPlay") private var fastPlay = false
    @AppStorage("featureFlag.mapTheme") private var mapThemeID: MapThemeID = .classic
    @AppStorage("featureFlag.mapAccent") private var mapAccentID: MapAccentID = .themeDefault

    private var feedbackPauseDuration: Duration {
        fastPlay ? .milliseconds(150) : .seconds(1.5)
    }

    private var mapTheme: MapTheme { MapTheme.resolve(mapThemeID).withAccent(mapAccentID) }

    // MARK: - Body

    var body: some View {
        ZStack(alignment: .bottom) {
            MapView(
                places: mapPlaces,
                visualStates: visualStates,
                trailCentroids: session?.trailCentroids ?? [],
                backgroundPlaces: filteredBackgroundPlaces,
                lakePlaces: lakePlaces,
                borderPaths: borderPaths,
                camera: camera,
                pulseStyle: mapPulseStyle,
                travelMarker: mapTravelMarker,
                showContextLabels: session?.showContextLabels ?? false,
                answerFeedback: answerFeedback,
                theme: mapTheme
            )
            .ignoresSafeArea()

            if let session, isPanelVisible(session.state), let question = session.currentQuestion {
                QuestionPanelView(question: question) { placeId in session.submitAnswer(placeId) }
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity)).onGeometryChange(
                        for: CGFloat.self
                    ) {
                        $0.size.height
                    } action: { h in
                        if h > 0 { camera.panelHeight = h }
                    }
            }
        }.overlay(alignment: .top) { progressHUD }
            .overlay(alignment: .topLeading) { leaveButton }
            .overlay(alignment: .topTrailing) { returnToCurrentButton }
            .overlay(alignment: .trailing) { debugAppearanceMenu }
            .alert("Leave course?", isPresented: $showQuitConfirmation) {
                Button("Leave") { leaveCourseAndSaveProgress() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You can continue from this question later.")
            }.task {
                camera.animationScale = fastPlay ? 0.15 : 1.0
                await entitlements.prepare()
                loadAllCourseMeta()
                await loadBackground()
                await loadLakes()
            }
            .animation(
                .spring(duration: 0.35),
                value: session?.state
            )
            .onChange(
                of: session?.state
            ) { _, newState in
                guard let newState else { return }
                handleStateChange(newState)
            }
            .onChange(of: fastPlay) { _, new in
                camera.animationScale = new ? 0.15 : 1.0
            }
            .fullScreenCover(isPresented: $showCourseSelect) {
                CourseSelectView(
                    allCourses: allCourses,
                    entitlements: entitlements,
                    onSelect: { resource, playback in
                        showCourseSelect = false
                        selectedCourseResource = resource
                        Task { await loadAndStart(courseResource: resource, playback: playback) }
                    },
                    onResume: { savedSession in
                        showCourseSelect = false
                        selectedCourseResource = savedSession.courseResource
                        Task { await loadAndResume(savedSession) }
                    },
                    onStartOver: { savedSession, playback in
                        showCourseSelect = false
                        selectedCourseResource = savedSession.courseResource
                        deleteSavedSession(for: savedSession.courseResource)
                        Task {
                            await loadAndStart(
                                courseResource: savedSession.courseResource,
                                playback: playback
                            )
                        }
                    },
                    onDiscardProgress: { savedSession in
                        deleteSavedSession(for: savedSession.courseResource)
                    }
                )
            }
            .sheet(isPresented: isCompletionSheetPresented) {
                if let data = completionData {
                    CourseCompleteView(
                        courseTitle: data.courseTitle,
                        correctCount: data.correctCount,
                        totalCount: data.totalCount,
                        missedEntries: data.missedEntries,
                        playbackMode: data.playbackMode,
                        onReplay: {
                            completionData = nil
                            session?.restart()
                        },
                        onShuffle: {
                            // A session's playback is fixed at creation, so start a new one
                            // the same way the course picker's Shuffle option does.
                            completionData = nil
                            guard let resource = selectedCourseResource else { return }
                            Task { await loadAndStart(courseResource: resource, playback: .random) }
                        },
                        onChooseCourse: {
                            completionData = nil
                            returnToCourseSelect()
                        }
                    )
                }
            }
            // Tint every control (including the presented course-select and completion screens
            // and alerts) to match the map theme, so no system blue leaks in.
            .tint(mapTheme.controlTint)
            .environment(\.mapTheme, mapTheme)
    }

    // MARK: - Derived state

    private var mapPulseStyle: MapPulseStyle {
        guard let session, isPanelVisible(session.state), let question = session.currentQuestion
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
    private var mapTravelMarker: TravelMarkerStyle {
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
    private var filteredBackgroundPlaces: [Place] {
        let excludedIds = Set(mapPlaces.map(\.id)).union(backgroundExcludeIds)
        return backgroundPlaces.filter { !excludedIds.contains($0.id) }
    }

    private var visualStates: [String: PlaceVisualState] {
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
    private var answerFeedback: AnswerFeedback? {
        guard let session, case .answered(let isCorrect) = session.state,
            let place = session.currentPlace
        else { return nil }
        return AnswerFeedback(
            placeId: place.id,
            coordinate: place.pinCoordinate,
            isCorrect: isCorrect
        )
    }

    private func isPanelVisible(_ state: SessionState) -> Bool {
        switch state {
        case .questionShown, .answered: return true
        default: return false
        }
    }

    /// Persistent progress readout pinned to the top. Gated on an active session rather than on
    /// panel visibility, so it stays on screen through the flight transitions between questions.
    @ViewBuilder private var progressHUD: some View {
        if let session, session.state != .idle, session.state != .finished {
            ProgressHUDView(
                questionNumber: session.sessionQuestionNumber,
                totalCount: session.totalNodeCount,
                correctCount: session.correctPlaceIds.count,
                missedCount: session.missedPlaceIds.count
            )
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    @ViewBuilder private var leaveButton: some View {
        if let session, session.state != .idle, session.state != .finished {
            Button {
                showQuitConfirmation = true
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 18, weight: .semibold))
                    .frame(width: 32, height: 32)
            }
            .mapOverlayButtonStyle()
            // The glass style colours its label with the tint, so pin this one to neutral.
            .tint(.primary)
            .accessibilityLabel("Leave course")
            .padding(.top, 8)
            .padding(.leading, 16)
            .transition(.scale.combined(with: .opacity))
        }
    }

    /// Debug-only quick switcher for map theme and accent, so colour candidates can be
    /// compared mid-course without leaving the map. Mirrors the Feature Flags pickers.
    @ViewBuilder private var debugAppearanceMenu: some View {
        #if DEBUG
            Menu {
                Picker("Accent", selection: $mapAccentID) {
                    ForEach(MapAccentID.allCases) { accent in
                        Text(accent.displayName).tag(accent)
                    }
                }
                Picker("Map Theme", selection: $mapThemeID) {
                    ForEach(MapThemeID.allCases) { theme in
                        Text(theme.displayName).tag(theme)
                    }
                }
            } label: {
                Image(systemName: "paintpalette.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(mapTheme.controlTint)
                    .frame(width: 32, height: 32)
            }
            .mapOverlayButtonStyle()
            .accessibilityLabel("Debug appearance")
            .padding(.trailing, 16)
        #endif
    }

    @ViewBuilder private var returnToCurrentButton: some View {
        if let session, session.state != .idle, session.state != .finished,
            let bbox = session.currentFrameBBox
        {
            Button {
                Task {
                    await camera.animateTo(
                        bbox,
                        paddingFraction: session.currentFramePaddingFraction,
                        duration: 0.7
                    )
                }
            } label: {
                Image(systemName: "location.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(mapTheme.controlTint)
                    .frame(width: 32, height: 32)
            }
            .mapOverlayButtonStyle()
            .accessibilityLabel("Return to current place")
            .padding(.top, 8)
            .padding(.trailing, 16)
            .transition(.scale.combined(with: .opacity))
        }
    }

    // MARK: - State machine

    private func handleStateChange(_ state: SessionState) {
        switch state {
        case .framingNode:
            saveSessionProgress()
            guard let session, let bbox = session.currentFrameBBox else { return }
            let previousBBox = session.previousFrameBBox
            let paddingFraction = session.currentFramePaddingFraction
            let startDuration = session.currentNode?.startAnimationDuration
            Task {
                await camera.travelTo(
                    bbox,
                    from: previousBBox,
                    arrivingPaddingFraction: paddingFraction,
                    courseStartDuration: startDuration
                )
                session.showQuestion()
            }
        case .answered:
            saveSessionProgress()
            Task {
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
                let data = CompletionData(
                    courseTitle: session.courseTitle,
                    correctCount: session.correctPlaceIds.count,
                    totalCount: session.totalNodeCount,
                    missedEntries: session.missedPlaceEntries,
                    playbackMode: session.playbackMode
                )
                completionData = data
            }
        default: break
        }
    }

    // MARK: - Persistence

    private func saveRecord() {
        guard let resource = selectedCourseResource, let session else { return }
        let correct = session.correctPlaceIds.count
        let total = session.totalNodeCount
        let descriptor = FetchDescriptor<CourseRecord>(
            predicate: #Predicate<CourseRecord> { $0.courseResource == resource }
        )
        if let existing = try? modelContext.fetch(descriptor).first {
            if correct > existing.bestCorrect {
                existing.bestCorrect = correct
                existing.bestTotal = total
            }
            existing.lastPlayedDate = .now
        } else {
            modelContext.insert(
                CourseRecord(
                    courseResource: resource,
                    bestCorrect: correct,
                    bestTotal: total,
                    lastPlayedDate: .now
                )
            )
        }
    }

    private func saveSessionProgress() {
        guard
            let resource = selectedCourseResource,
            let session,
            let currentNodeIndex = session.savedProgressNodeIndex
        else {
            deleteSavedSession()
            return
        }

        let correctIds = Array(session.correctPlaceIds).sorted()
        let missedIds = Array(session.missedPlaceIds).sorted()
        let descriptor = FetchDescriptor<SavedCourseSession>(
            predicate: #Predicate<SavedCourseSession> { $0.courseResource == resource }
        )
        if let existing = try? modelContext.fetch(descriptor).first {
            existing.playbackModeRawValue = session.playbackMode.rawValue
            existing.playOrderPlaceIds = session.playOrderPlaceIds
            existing.currentNodeIndex = currentNodeIndex
            existing.correctPlaceIds = correctIds
            existing.missedPlaceIds = missedIds
            existing.updatedAt = .now
        } else {
            modelContext.insert(
                SavedCourseSession(
                    courseResource: resource,
                    playbackMode: session.playbackMode,
                    playOrderPlaceIds: session.playOrderPlaceIds,
                    currentNodeIndex: currentNodeIndex,
                    correctPlaceIds: correctIds,
                    missedPlaceIds: missedIds,
                    updatedAt: .now
                )
            )
        }
        deleteSavedSessions(except: resource)
    }

    /// Only one unfinished game is kept: saving progress in one course drops any other
    /// course's saved session, so discarding the Continue row never surfaces an older game.
    private func deleteSavedSessions(except resource: String) {
        let descriptor = FetchDescriptor<SavedCourseSession>(
            predicate: #Predicate<SavedCourseSession> { $0.courseResource != resource }
        )
        for savedSession in (try? modelContext.fetch(descriptor)) ?? [] {
            modelContext.delete(savedSession)
        }
    }

    private func deleteSavedSession() {
        guard let resource = selectedCourseResource else { return }
        deleteSavedSession(for: resource)
    }

    private func deleteSavedSession(for resource: String) {
        let descriptor = FetchDescriptor<SavedCourseSession>(
            predicate: #Predicate<SavedCourseSession> { $0.courseResource == resource }
        )
        if let savedSession = try? modelContext.fetch(descriptor).first {
            modelContext.delete(savedSession)
        }
    }

    // MARK: - Data loading

    private func loadAndStart(courseResource: String, playback: PlaybackMode) async {
        do {
            let course = try PlaceLoader.course(fromResource: courseResource)
            let placesById = try PlaceLoader.places(fromResource: course.placesResource)
            overviewBBox = computedOverviewBBox(for: placesById)
            mapPlaces = Array(placesById.values)
            backgroundExcludeIds = course.backgroundExcludeIds
            borderPaths =
                course.borderOverlayResource
                .flatMap { try? PlaceLoader.borderPaths(fromResource: $0) } ?? []
            camera.maxContentZoom = contentZoomCeiling(for: course, places: placesById)
            camera.frame(overviewBBox, paddingFraction: 0.05)
            // Let players pinch out a little past the course overview, but no further.
            camera.minContentZoom = camera.zoomScale * 0.75
            let newSession = CourseSession(
                course: course,
                places: placesById,
                playback: playback
            )
            session = newSession
            newSession.start()
        } catch {
            selectedCourseResource = nil
            showCourseSelect = true
        }
    }

    private func loadAndResume(_ savedSession: SavedCourseSession) async {
        do {
            let course = try PlaceLoader.course(fromResource: savedSession.courseResource)
            let placesById = try PlaceLoader.places(fromResource: course.placesResource)
            overviewBBox = computedOverviewBBox(for: placesById)
            mapPlaces = Array(placesById.values)
            backgroundExcludeIds = course.backgroundExcludeIds
            borderPaths =
                course.borderOverlayResource
                .flatMap { try? PlaceLoader.borderPaths(fromResource: $0) } ?? []
            camera.maxContentZoom = contentZoomCeiling(for: course, places: placesById)
            camera.frame(overviewBBox, paddingFraction: 0.05)
            camera.minContentZoom = camera.zoomScale * 0.75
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
            showCourseSelect = true
        }
    }

    private func loadAllCourseMeta() {
        for entry in CourseCatalogue.allCourseEntries {
            if let course = try? PlaceLoader.course(fromResource: entry.resource) {
                allCourses[entry.resource] = course
            }
        }
    }

    private func loadBackground() async {
        if let places = try? PlaceLoader.places(fromResource: "world-land", strict: false) {
            backgroundPlaces = Array(places.values)
        }
    }

    private func loadLakes() async {
        if let places = try? PlaceLoader.places(fromResource: "lakes", strict: false) {
            lakePlaces = Array(places.values)
        }
    }

    private func returnToCourseSelect() {
        deleteSavedSession()
        session = nil
        selectedCourseResource = nil
        completionData = nil
        showCourseSelect = true
    }

    private func leaveCourseAndSaveProgress() {
        saveSessionProgress()
        session = nil
        selectedCourseResource = nil
        completionData = nil
        showCourseSelect = true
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
            return camera.frameParameters(for: bbox, paddingFraction: padding).zoomScale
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

    // MARK: - Completion state

    private struct CompletionData {
        let courseTitle: String
        let correctCount: Int
        let totalCount: Int
        let missedEntries: [(name: String, flagEmoji: String?)]
        let playbackMode: PlaybackMode
    }

    /// The sheet can't be swiped away (it collapses instead), so it only closes when
    /// Play Again or Choose Course clears `completionData`.
    private var isCompletionSheetPresented: Binding<Bool> {
        Binding(
            get: { completionData != nil },
            set: { isPresented in
                if !isPresented { completionData = nil }
            }
        )
    }
}

extension View {
    /// Circular floating-button chrome for the controls overlaid on the map: Liquid Glass on
    /// iOS 26+, a material disc with a soft shadow on earlier versions.
    @ViewBuilder fileprivate func mapOverlayButtonStyle() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glass).buttonBorderShape(.circle)
        } else {
            self.buttonStyle(.plain)
                .padding(7)
                .background(.regularMaterial, in: Circle())
                .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
        }
    }
}

#Preview { RootView() }
