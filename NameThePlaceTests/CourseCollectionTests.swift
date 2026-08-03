import Testing
@testable import NameThePlace

struct CourseCollectionTests {
    @Test func allCountryCoursesAreFree() {
        let countryResources = CourseCollection.catalogue.flatMap(\.courses).filter {
            $0.resource.hasSuffix("-countries")
        }

        #expect(!countryResources.isEmpty)
        #expect(countryResources.allSatisfy { !$0.isPremium })
    }

    @Test func onlyEuropeCapitalCourseIsFree() {
        let capitalResources = Dictionary(
            uniqueKeysWithValues: CourseCollection.catalogue.flatMap(\.courses)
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
            uniqueKeysWithValues: CourseCollection.catalogue.flatMap(\.courses).map {
                ($0.resource, $0.isPremium)
            }
        )

        #expect(premiumByResource["us-states"] == true)
        #expect(premiumByResource["us-state-capitals"] == true)
        #expect(premiumByResource["canada-provinces"] == true)
        #expect(premiumByResource["canada-province-capitals"] == true)
    }
}
