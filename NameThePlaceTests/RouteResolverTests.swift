import Testing
@testable import NameThePlace

struct RouteResolverTests {

    /// Country-style nodes key on their own placeId.
    private func countryNodes(_ ids: [String]) -> [Node] {
        ids.map { makeNode(placeId: $0) }
    }

    /// Capital-style nodes key on their parent country (first contextPlaceIds entry).
    private func capitalNodes(_ countryIds: [String]) -> [Node] {
        countryIds.map {
            makeNode(placeId: "\($0)-cap", contextPlaceIds: [$0])
        }
    }

    @Test func emptySavedKeysReturnsAuthoredOrder() {
        let nodes = countryNodes(["A", "B", "C"])
        let result = RouteResolver.ordered(nodes, by: [])
        #expect(result.map(\.placeId) == ["A", "B", "C"])
    }

    @Test func reordersByGroupKey() {
        let nodes = countryNodes(["A", "B", "C", "D"])
        let result = RouteResolver.ordered(nodes, by: ["C", "A", "D", "B"])
        #expect(result.map(\.placeId) == ["C", "A", "D", "B"])
    }

    @Test func capitalNodesFollowCountryOrder() {
        // Saved order is in country keys; the capital course resolves against the same keys.
        let nodes = capitalNodes(["A", "B", "C"])
        let result = RouteResolver.ordered(nodes, by: ["C", "A", "B"])
        #expect(result.map(\.placeId) == ["C-cap", "A-cap", "B-cap"])
    }

    @Test func keyMissingFromCourseIsIgnored() {
        // "VAT" is in the saved order (from a country course) but the capital course lacks it.
        let nodes = capitalNodes(["A", "B", "C"])
        let result = RouteResolver.ordered(nodes, by: ["C", "VAT", "A", "B"])
        #expect(result.map(\.placeId) == ["C-cap", "A-cap", "B-cap"])
    }

    @Test func nodeAbsentFromSavedOrderSortsToEndInAuthoredOrder() {
        // "D" isn't in the saved order (e.g. order authored from a course that lacked it);
        // it should trail the ranked nodes in its authored position.
        let nodes = countryNodes(["A", "B", "C", "D"])
        let result = RouteResolver.ordered(nodes, by: ["C", "A"])
        #expect(result.map(\.placeId) == ["C", "A", "B", "D"])
    }
}
