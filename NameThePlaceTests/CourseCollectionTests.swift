import Testing
@testable import NameThePlace

struct CourseCollectionTests {
    @Test func allCountryCoursesAreFree() {
        let countryResources = CourseCollection.allCourseEntries.filter {
            $0.resource.hasSuffix("-countries")
        }

        #expect(!countryResources.isEmpty)
        #expect(countryResources.allSatisfy { !$0.isPremium })
    }

    @Test func onlyEuropeCapitalCourseIsFree() {
        let capitalResources = Dictionary(
            uniqueKeysWithValues: CourseCollection.allCourseEntries
                .filter { $0.resource.hasSuffix("-capitals") }
                .map { ($0.resource, $0.isPremium) }
        )

        #expect(capitalResources["europe-capitals"] == false)
        #expect(capitalResources["africa-capitals"] == true)
        #expect(capitalResources["asia-capitals"] == true)
        #expect(capitalResources["north-america-capitals"] == true)
        #expect(capitalResources["oceania-capitals"] == true)
        #expect(capitalResources["south-america-capitals"] == true)
    }

    @Test func subnationalCoursesArePremium() {
        let premiumByResource = Dictionary(
            uniqueKeysWithValues: CourseCollection.allCourseEntries.map {
                ($0.resource, $0.isPremium)
            }
        )

        #expect(premiumByResource["us-states"] == true)
        #expect(premiumByResource["us-state-capitals"] == true)
        #expect(premiumByResource["canada-provinces"] == true)
        #expect(premiumByResource["canada-province-capitals"] == true)
        #expect(premiumByResource["english-counties"] == true)
        #expect(premiumByResource["welsh-counties"] == true)
        #expect(premiumByResource["scotland-councils"] == true)
        #expect(premiumByResource["ireland-counties"] == true)
    }

    @Test func catalogueGroupsSeparateWorldAndSubnationalCourses() {
        let groupsById = Dictionary(uniqueKeysWithValues: CourseCollection.catalogue.map { ($0.id, $0) })

        #expect(groupsById["world-geography"]?.collections.map(\.id).contains("europe") == true)
        #expect(groupsById["world-geography"]?.collections.map(\.id).contains("north-america") == true)
        #expect(groupsById["states-counties"]?.collections.map(\.id).contains("united-states") == true)
        #expect(groupsById["states-counties"]?.collections.map(\.id).contains("canada") == true)
        #expect(groupsById["states-counties"]?.collections.map(\.id).contains("united-kingdom") == true)
    }
}
