import SwiftUI

struct RootView: View {
    @State private var camera = CameraState()
    @State private var session: CourseSession?
    @State private var mapPlaces: [Place] = []

    // How long the camera eases to each new node's bbox.
    private static let frameAnimationDuration: Duration = .seconds(1.0)
    // How long answer feedback is shown before auto-advancing.
    private static let feedbackPauseDuration: Duration = .seconds(1.5)

    // MARK: - Body

    var body: some View {
        ZStack(alignment: .bottom) {
            MapView(places: mapPlaces, visualStates: visualStates, camera: camera)

            if let session, isPanelVisible(session.state), let question = session.currentQuestion {
                QuestionPanelView(question: question) { placeId in session.submitAnswer(placeId) }.padding(.bottom, 48)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }.animation(.spring(duration: 0.35), value: session?.state).ignoresSafeArea().task { await loadAndStart() }
            .onChange(of: session?.state) { _, newState in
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

    // MARK: - State machine

    private func handleStateChange(_ state: SessionState) {
        switch state {
        case .framingNode:
            guard let bbox = session?.currentFrameBBox else { return }
            withAnimation(.easeInOut(duration: 1.0)) { camera.frame(bbox) }
            Task {
                try? await Task.sleep(for: Self.frameAnimationDuration)
                session?.showQuestion()
            }
        case .answered:
            Task {
                try? await Task.sleep(for: Self.feedbackPauseDuration)
                session?.continueToNext()
            }
        default: break
        }
    }

    // MARK: - Data loading

    private func loadAndStart() async {
        do {
            let course = try PlaceLoader.course(fromResource: "europe-countries")
            let places = Self.stubPlaceList
            mapPlaces = places
            let placesById = Dictionary(uniqueKeysWithValues: places.map { ($0.id, $0) })
            let newSession = CourseSession(course: course, places: placesById)
            session = newSession
            newSession.start()
        } catch {
            // Fall back to showing the map without a session if data is missing.
            mapPlaces = Self.stubPlaceList
            camera.frame(Self.europeBBox, paddingFraction: 0.05)
        }
    }

    // MARK: - Stub place data

    // Rectangular bbox polygons standing in for real Natural Earth geometry.
    // Replace TieredGeometry with loaded GeoJSON once the data pipeline is complete.
    private static let stubPlaceList: [Place] = stubSpec.map { id, lat, lon, s in
        let bbox = BoundingBox(minLatitude: s.1, maxLatitude: s.3, minLongitude: s.0, maxLongitude: s.2)
        let ring: Ring = [
            Coordinate(latitude: bbox.maxLatitude, longitude: bbox.minLongitude),
            Coordinate(latitude: bbox.maxLatitude, longitude: bbox.maxLongitude),
            Coordinate(latitude: bbox.minLatitude, longitude: bbox.maxLongitude),
            Coordinate(latitude: bbox.minLatitude, longitude: bbox.minLongitude),
        ]
        return Place(
            id: id, name: placeNames[id] ?? id, kind: .country, centroid: Coordinate(latitude: lat, longitude: lon),
            bbox: bbox, geometry: TieredGeometry(high: [Polygon(exterior: ring)], mid: nil, low: nil))
    }

    // (id, centroid lat, centroid lon, (minLon, minLat, maxLon, maxLat))
    private static let stubSpec: [(String, Double, Double, (Double, Double, Double, Double))] = [
        ("ISL", 64.90, -18.56, (-24.55, 63.40, -13.50, 66.55)), ("IRL", 53.00, -8.00, (-10.55, 51.45, -6.00, 55.40)),
        ("GBR", 54.00, -2.00, (-8.65, 49.90, 1.75, 60.85)), ("PRT", 39.50, -8.00, (-9.55, 36.85, -6.20, 42.20)),
        ("ESP", 40.00, -3.75, (-9.30, 35.95, 4.30, 43.80)), ("FRA", 46.50, 2.35, (-5.15, 42.35, 8.25, 51.10)),
        ("BEL", 50.50, 4.50, (2.55, 49.50, 6.40, 51.50)), ("NLD", 52.35, 5.25, (3.35, 50.75, 7.25, 53.60)),
        ("DEU", 51.00, 10.00, (5.85, 47.30, 15.05, 55.05)), ("CHE", 46.80, 8.25, (6.00, 45.80, 10.50, 47.80)),
        ("AUT", 47.50, 14.50, (9.55, 46.40, 17.15, 49.00)), ("ITA", 42.50, 12.60, (6.65, 36.60, 18.55, 47.10)),
        ("DNK", 56.00, 10.00, (8.00, 54.55, 15.25, 57.75)), ("NOR", 64.00, 8.50, (4.55, 57.95, 31.10, 71.20)),
        ("SWE", 63.00, 18.00, (11.00, 55.35, 24.15, 69.05)), ("FIN", 64.50, 25.00, (19.10, 59.85, 31.60, 70.10)),
        ("POL", 52.00, 19.50, (14.10, 49.00, 24.15, 54.90)), ("CZE", 49.75, 15.50, (12.10, 48.55, 18.85, 51.05)),
        ("SVK", 48.75, 19.00, (16.85, 47.75, 22.55, 49.60)), ("HUN", 47.00, 19.50, (16.10, 45.75, 22.90, 48.60)),
    ]

    private static let placeNames: [String: String] = [
        "ISL": "Iceland", "IRL": "Ireland", "GBR": "United Kingdom", "PRT": "Portugal", "ESP": "Spain", "FRA": "France",
        "BEL": "Belgium", "NLD": "Netherlands", "DEU": "Germany", "CHE": "Switzerland", "AUT": "Austria",
        "ITA": "Italy", "DNK": "Denmark", "NOR": "Norway", "SWE": "Sweden", "FIN": "Finland", "POL": "Poland",
        "CZE": "Czechia", "SVK": "Slovakia", "HUN": "Hungary",
    ]

    private static let europeBBox = BoundingBox(
        minLatitude: 34.0, maxLatitude: 72.0, minLongitude: -26.0, maxLongitude: 35.0)
}

#Preview { RootView() }
