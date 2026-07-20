import SwiftUI

struct RootView: View {
    @State private var camera = CameraState()
    @State private var session: CourseSession?
    @State private var mapPlaces: [Place] = []

    private static let feedbackPauseDuration: Duration = .seconds(1.5)

    // MARK: - Body

    var body: some View {
        ZStack(alignment: .bottom) {
            MapView(
                places: mapPlaces, visualStates: visualStates, trailCentroids: session?.trailCentroids ?? [],
                camera: camera)

            if let session, session.state == .finished {
                CourseCompleteView(
                    courseTitle: session.courseTitle, correctCount: session.correctPlaceIds.count,
                    totalCount: session.totalNodeCount, missedNames: session.missedPlaceNames
                ) { session.restart() }.transition(.scale(scale: 0.92).combined(with: .opacity))
            }

            if let session, isPanelVisible(session.state), let question = session.currentQuestion {
                QuestionPanelView(question: question) { placeId in session.submitAnswer(placeId) }.padding(.bottom, 48)
                    .transition(.move(edge: .bottom).combined(with: .opacity)).onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: { h in
                        // Keep the last non-zero height so framingNode transitions (when the
                        // panel is hidden) still frame with panel awareness.
                        if h > 0 { camera.panelHeight = h }
                    }
            }
        }.overlay(alignment: .topTrailing) { returnToCurrentButton }.animation(
            .spring(duration: 0.35), value: session?.state
        ).ignoresSafeArea().task { await loadAndStart() }.onChange(of: session?.state) { _, newState in
            guard let newState else { return }
            handleStateChange(newState)
        }
    }

    // MARK: - Derived state

    private var visualStates: [String: PlaceVisualState] {
        var states: [String: PlaceVisualState] = [:]
        for place in mapPlaces { states[place.id] = .neutral }
        guard let session else { return states }
        if let id = session.currentPlace?.id { states[id] = .current }
        for id in session.correctPlaceIds { states[id] = .visitedCorrect }
        for id in session.missedPlaceIds { states[id] = .visitedMissed }
        return states
    }

    private func isPanelVisible(_ state: SessionState) -> Bool {
        switch state {
        case .questionShown, .answered: return true
        default: return false
        }
    }

    @ViewBuilder private var returnToCurrentButton: some View {
        if let session, session.state != .idle, session.state != .finished, let bbox = session.currentFrameBBox {
            Button {
                Task { await camera.animateTo(bbox, duration: 0.7) }
            } label: {
                Image(systemName: "location.circle.fill").font(.system(size: 26)).symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .orange).padding(10).background(.regularMaterial, in: Circle()).shadow(
                        radius: 4)
            }.padding(.top, 60).padding(.trailing, 16).transition(.scale.combined(with: .opacity))
        }
    }

    // MARK: - State machine

    private func handleStateChange(_ state: SessionState) {
        switch state {
        case .framingNode:
            guard let bbox = session?.currentFrameBBox else { return }
            let previousBBox = session?.previousFrameBBox
            Task {
                await camera.travelTo(bbox, from: previousBBox)
                session?.showQuestion()
            }
        case .answered:
            Task {
                try? await Task.sleep(for: Self.feedbackPauseDuration)
                session?.continueToNext()
            }
        case .finished: Task { await camera.animateTo(Self.europeBBox, paddingFraction: 0.05, duration: 1.5) }
        default: break
        }
    }

    // MARK: - Data loading

    private func loadAndStart() async {
        do {
            let course = try PlaceLoader.course(fromResource: "europe-countries")
            let placesById = try PlaceLoader.places(fromResource: "europe-places")
            mapPlaces = Array(placesById.values)
            let newSession = CourseSession(course: course, places: placesById)
            session = newSession
            newSession.start()
        } catch { camera.frame(Self.europeBBox, paddingFraction: 0.05) }
    }

    private static let europeBBox = BoundingBox(
        minLatitude: 34.0, maxLatitude: 72.0, minLongitude: -26.0, maxLongitude: 35.0)
}

#Preview { RootView() }
