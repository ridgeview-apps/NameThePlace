import Testing
@testable import NameThePlace

struct CourseCatalogueTests {
    @Test func allCountryCoursesAreFree() {
        let countryResources = CourseCatalogue.allCourseEntries.filter {
            $0.resource.hasSuffix("-countries")
        }

        #expect(!countryResources.isEmpty)
        #expect(countryResources.allSatisfy { !$0.isPremium })
    }

    @Test func onlyEuropeCapitalCourseIsFree() {
        let capitalResources = Dictionary(
            uniqueKeysWithValues: CourseCatalogue.allCourseEntries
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
            uniqueKeysWithValues: CourseCatalogue.allCourseEntries.map {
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

    @Test func categoriesGroupCoursesByWhatIsNamed() {
        let resourcesByCategory = Dictionary(
            uniqueKeysWithValues: CourseCatalogue.categories.map {
                ($0.id, $0.courses.map(\.resource))
            }
        )

        #expect(CourseCatalogue.categories.map(\.id) == ["countries", "capitals", "regions"])
        #expect(resourcesByCategory["countries"]?.allSatisfy { $0.hasSuffix("-countries") } == true)
        #expect(resourcesByCategory["capitals"]?.allSatisfy { $0.hasSuffix("-capitals") } == true)
        #expect(resourcesByCategory["regions"]?.contains("us-states") == true)
        #expect(resourcesByCategory["regions"]?.contains("ireland-counties") == true)
    }

    @Test func eachCourseAppearsOnce() {
        let resources = CourseCatalogue.allCourseEntries.map(\.resource)

        #expect(Set(resources).count == resources.count)
    }
}
