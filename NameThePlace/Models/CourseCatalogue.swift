import Foundation

/// A single playable course, with its own free/premium flag.
struct CourseEntry: Hashable {
    /// Bundle resource name (no extension) of the Course JSON file.
    let resource: String
    /// Short label shown in the category list (e.g. "Europe"), where the category already
    /// says what is being named.
    let title: LocalizedStringResource
    let symbol: String
    /// True if this course requires the IAP to play.
    let isPremium: Bool
}

/// A run of courses within a category, optionally under a header.
struct CourseSection: Identifiable, Hashable {
    let id: String
    let title: LocalizedStringResource?
    let courses: [CourseEntry]
}

/// A top-level browse category, grouped by what the player is asked to name.
struct CourseCategory: Identifiable, Hashable {
    let id: String
    let title: LocalizedStringResource
    let symbol: String
    let subtitle: LocalizedStringResource
    let sections: [CourseSection]

    var courses: [CourseEntry] {
        sections.flatMap(\.courses)
    }
}

// `LocalizedStringResource` isn't `Hashable`, so these compare and hash by their unique IDs.
extension CourseEntry {
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.resource == rhs.resource }
    func hash(into hasher: inout Hasher) { hasher.combine(resource) }
}

extension CourseSection {
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

extension CourseCategory {
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// The catalogue is hardcoded here; wire to a JSON catalogue if it grows unwieldy.
enum CourseCatalogue {
    static let categories: [CourseCategory] = [countries, capitals, regions]

    static var allCourseEntries: [CourseEntry] {
        categories.flatMap(\.courses)
    }

    private static let countries = CourseCategory(
        id: "countries",
        title: .catalogueCategoryCountriesTitle,
        symbol: "globe.europe.africa.fill",
        subtitle: .catalogueCategoryCountriesSubtitle,
        sections: [
            CourseSection(
                id: "countries",
                title: nil,
                courses: [
                    CourseEntry(
                        resource: "europe-countries",
                        title: .catalogueCourseEurope,
                        symbol: "globe.europe.africa.fill",
                        isPremium: false
                    ),
                    CourseEntry(
                        resource: "north-america-countries",
                        title: .catalogueCourseNorthAmerica,
                        symbol: "globe.americas.fill",
                        isPremium: false
                    ),
                    CourseEntry(
                        resource: "asia-countries",
                        title: .catalogueCourseAsia,
                        symbol: "globe.asia.australia.fill",
                        isPremium: false
                    ),
                    CourseEntry(
                        resource: "africa-countries",
                        title: .catalogueCourseAfrica,
                        symbol: "globe.europe.africa.fill",
                        isPremium: false
                    ),
                    CourseEntry(
                        resource: "south-america-countries",
                        title: .catalogueCourseSouthAmerica,
                        symbol: "globe.americas.fill",
                        isPremium: false
                    ),
                    CourseEntry(
                        resource: "oceania-countries",
                        title: .catalogueCourseOceania,
                        symbol: "globe.asia.australia.fill",
                        isPremium: false
                    )
                ]
            )
        ]
    )

    private static let capitals = CourseCategory(
        id: "capitals",
        title: .catalogueCategoryCapitalsTitle,
        symbol: "building.columns.fill",
        subtitle: .catalogueCategoryCapitalsSubtitle,
        sections: [
            CourseSection(
                id: "country-capitals",
                title: .catalogueSectionCountryCapitals,
                courses: [
                    CourseEntry(
                        resource: "europe-capitals",
                        title: .catalogueCourseEurope,
                        symbol: "globe.europe.africa.fill",
                        isPremium: false
                    ),
                    CourseEntry(
                        resource: "north-america-capitals",
                        title: .catalogueCourseNorthAmerica,
                        symbol: "globe.americas.fill",
                        isPremium: true
                    ),
                    CourseEntry(
                        resource: "asia-capitals",
                        title: .catalogueCourseAsia,
                        symbol: "globe.asia.australia.fill",
                        isPremium: true
                    ),
                    CourseEntry(
                        resource: "africa-capitals",
                        title: .catalogueCourseAfrica,
                        symbol: "globe.europe.africa.fill",
                        isPremium: true
                    ),
                    CourseEntry(
                        resource: "south-america-capitals",
                        title: .catalogueCourseSouthAmerica,
                        symbol: "globe.americas.fill",
                        isPremium: true
                    ),
                    CourseEntry(
                        resource: "oceania-capitals",
                        title: .catalogueCourseOceania,
                        symbol: "globe.asia.australia.fill",
                        isPremium: true
                    )
                ]
            ),
            CourseSection(
                id: "state-province-capitals",
                title: .catalogueSectionStateProvinceCapitals,
                courses: [
                    CourseEntry(
                        resource: "us-state-capitals",
                        title: .catalogueCourseUnitedStates,
                        symbol: "map.fill",
                        isPremium: true
                    ),
                    CourseEntry(
                        resource: "canada-province-capitals",
                        title: .catalogueCourseCanada,
                        symbol: "map.fill",
                        isPremium: true
                    )
                ]
            )
        ]
    )

    private static let regions = CourseCategory(
        id: "regions",
        title: .catalogueCategoryRegionsTitle,
        symbol: "map.fill",
        subtitle: .catalogueCategoryRegionsSubtitle,
        sections: [
            CourseSection(
                id: "regions",
                title: nil,
                courses: [
                    CourseEntry(
                        resource: "us-states",
                        title: .catalogueCourseUsStates,
                        symbol: "map.fill",
                        isPremium: true
                    ),
                    CourseEntry(
                        resource: "canada-provinces",
                        title: .catalogueCourseCanadianProvinces,
                        symbol: "map.fill",
                        isPremium: true
                    ),
                    CourseEntry(
                        resource: "english-counties",
                        title: .catalogueCourseEnglishCounties,
                        symbol: "map.fill",
                        isPremium: true
                    ),
                    CourseEntry(
                        resource: "welsh-counties",
                        title: .catalogueCourseWelshCounties,
                        symbol: "map.fill",
                        isPremium: true
                    ),
                    CourseEntry(
                        resource: "scotland-councils",
                        title: .catalogueCourseScottishCouncilAreas,
                        symbol: "map.fill",
                        isPremium: true
                    ),
                    CourseEntry(
                        resource: "ireland-counties",
                        title: .catalogueCourseIrishCounties,
                        symbol: "map.fill",
                        isPremium: true
                    )
                ]
            )
        ]
    )

    static func entry(forResource resource: String) -> CourseEntry? {
        allCourseEntries.first { $0.resource == resource }
    }
}
