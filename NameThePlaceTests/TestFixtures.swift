import Foundation
import Testing
@testable import NameThePlace

// MARK: - Shared test fixtures

let testGeometry = TieredGeometry(high: nil, mid: nil, low: nil)
let testBBox = BoundingBox(minLatitude: 0, maxLatitude: 1, minLongitude: 0, maxLongitude: 1)

func makePlace(
    id: String,
    name: String,
    kind: PlaceKind = .country,
    lat: Double = 0,
    lon: Double = 0
) -> Place {
    Place(
        id: id,
        name: name,
        kind: kind,
        centroid: Coordinate(latitude: lat, longitude: lon),
        bbox: testBBox,
        geometry: testGeometry,
        labelAnchor: nil,
        isoAlpha2: nil,
        subtitle: nil,
        labelDirection: .below
    )
}

func makeNode(
    placeId: String,
    questionType: QuestionType = .mcqCountryName,
    distractorPoolOverride: [String]? = nil,
    distractorExcludeIds: [String]? = nil,
    contextPlaceIds: [String]? = nil
) -> Node {
    Node(
        placeId: placeId,
        questionType: questionType,
        cameraOverride: nil,
        startAnimationDuration: nil,
        distractorPoolOverride: distractorPoolOverride,
        distractorExcludeIds: distractorExcludeIds,
        contextPlaceIds: contextPlaceIds
    )
}

@MainActor
func makeCourse(nodes: [Node], showContextLabels: Bool = false) throws -> Course {
    let nodesJSON = String(decoding: try JSONEncoder().encode(nodes), as: UTF8.self)
    let json = """
        {"id":"test","title":"Test","region":"Test","placesResource":"","showContextLabels":\(showContextLabels),"nodes":\(nodesJSON)}
        """
    return try JSONDecoder().decode(Course.self, from: Data(json.utf8))
}

/// Five geographically spread country places — enough for a full 3-distractor pool.
let fivePlaces: [String: Place] = {
    let all: [Place] = [
        makePlace(id: "A", name: "Alpha", lat: 0, lon: 0),
        makePlace(id: "B", name: "Beta", lat: 5, lon: 5),
        makePlace(id: "C", name: "Gamma", lat: 10, lon: 10),
        makePlace(id: "D", name: "Delta", lat: 15, lon: 15),
        makePlace(id: "E", name: "Epsilon", lat: 20, lon: 20)
    ]
    return Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}()
