import Foundation

/// A single playable course, with its own free/premium flag.
struct CourseEntry: Hashable {
    /// Bundle resource name (no extension) of the Course JSON file.
    let resource: String
    /// Short label shown in the category list (e.g. "Europe"), where the category already
    /// says what is being named.
    let title: String
    let symbol: String
    /// True if this course requires the IAP to play.
    let isPremium: Bool
    /// Route group this course shares its custom order with. Paired courses
    /// (e.g. a country course and its capital course) use the same value so a
    /// reorder of one reorders the other; standalone courses get a unique value.
    let routeGroupId: String
}

/// A run of courses within a category, optionally under a header.
struct CourseSection: Identifiable, Hashable {
    let id: String
    let title: String?
    let courses: [CourseEntry]
}

/// A top-level browse category, grouped by what the player is asked to name.
struct CourseCategory: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
    let subtitle: String
    let sections: [CourseSection]

    var courses: [CourseEntry] {
        sections.flatMap(\.courses)
    }
}

/// The catalogue is hardcoded here; wire to a JSON catalogue if it grows unwieldy.
enum CourseCatalogue {
    static let categories: [CourseCategory] = [countries, capitals, regions]

    static var allCourseEntries: [CourseEntry] {
        categories.flatMap(\.courses)
    }

    private static let countries = CourseCategory(
        id: "countries",
        title: "Countries",
        symbol: "globe.europe.africa.fill",
        subtitle: "Every continent",
        sections: [
            CourseSection(
                id: "countries",
                title: nil,
                courses: [
                    CourseEntry(
                        resource: "europe-countries",
                        title: "Europe",
                        symbol: "globe.europe.africa.fill",
                        isPremium: false,
                        routeGroupId: "europe-cc"
                    ),
                    CourseEntry(
                        resource: "north-america-countries",
                        title: "North America",
                        symbol: "globe.americas.fill",
                        isPremium: false,
                        routeGroupId: "na-cc"
                    ),
                    CourseEntry(
                        resource: "asia-countries",
                        title: "Asia",
                        symbol: "globe.asia.australia.fill",
                        isPremium: false,
                        routeGroupId: "asia-cc"
                    ),
                    CourseEntry(
                        resource: "africa-countries",
                        title: "Africa",
                        symbol: "globe.europe.africa.fill",
                        isPremium: false,
                        routeGroupId: "africa-cc"
                    ),
                    CourseEntry(
                        resource: "south-america-countries",
                        title: "South America",
                        symbol: "globe.americas.fill",
                        isPremium: false,
                        routeGroupId: "sa-cc"
                    ),
                    CourseEntry(
                        resource: "oceania-countries",
                        title: "Australia & Oceania",
                        symbol: "globe.asia.australia.fill",
                        isPremium: false,
                        routeGroupId: "oceania-cc"
                    )
                ]
            )
        ]
    )

    private static let capitals = CourseCategory(
        id: "capitals",
        title: "Capitals",
        symbol: "building.columns.fill",
        subtitle: "Countries, states & provinces",
        sections: [
            CourseSection(
                id: "country-capitals",
                title: "Country Capitals",
                courses: [
                    CourseEntry(
                        resource: "europe-capitals",
                        title: "Europe",
                        symbol: "globe.europe.africa.fill",
                        isPremium: false,
                        routeGroupId: "europe-cc"
                    ),
                    CourseEntry(
                        resource: "north-america-capitals",
                        title: "North America",
                        symbol: "globe.americas.fill",
                        isPremium: true,
                        routeGroupId: "na-cc"
                    ),
                    CourseEntry(
                        resource: "asia-capitals",
                        title: "Asia",
                        symbol: "globe.asia.australia.fill",
                        isPremium: true,
                        routeGroupId: "asia-cc"
                    ),
                    CourseEntry(
                        resource: "africa-capitals",
                        title: "Africa",
                        symbol: "globe.europe.africa.fill",
                        isPremium: true,
                        routeGroupId: "africa-cc"
                    ),
                    CourseEntry(
                        resource: "south-america-capitals",
                        title: "South America",
                        symbol: "globe.americas.fill",
                        isPremium: true,
                        routeGroupId: "sa-cc"
                    ),
                    CourseEntry(
                        resource: "oceania-capitals",
                        title: "Australia & Oceania",
                        symbol: "globe.asia.australia.fill",
                        isPremium: true,
                        routeGroupId: "oceania-cc"
                    )
                ]
            ),
            CourseSection(
                id: "state-province-capitals",
                title: "State & Province Capitals",
                courses: [
                    CourseEntry(
                        resource: "us-state-capitals",
                        title: "United States",
                        symbol: "map.fill",
                        isPremium: true,
                        routeGroupId: "us-states"
                    ),
                    CourseEntry(
                        resource: "canada-province-capitals",
                        title: "Canada",
                        symbol: "map.fill",
                        isPremium: true,
                        routeGroupId: "canada-provinces"
                    )
                ]
            )
        ]
    )

    private static let regions = CourseCategory(
        id: "regions",
        title: "Regions",
        symbol: "map.fill",
        subtitle: "States, provinces & counties",
        sections: [
            CourseSection(
                id: "regions",
                title: nil,
                courses: [
                    CourseEntry(
                        resource: "us-states",
                        title: "US States",
                        symbol: "map.fill",
                        isPremium: true,
                        routeGroupId: "us-states"
                    ),
                    CourseEntry(
                        resource: "canada-provinces",
                        title: "Canadian Provinces",
                        symbol: "map.fill",
                        isPremium: true,
                        routeGroupId: "canada-provinces"
                    ),
                    CourseEntry(
                        resource: "english-counties",
                        title: "English Counties",
                        symbol: "map.fill",
                        isPremium: true,
                        routeGroupId: "english-counties"
                    ),
                    CourseEntry(
                        resource: "welsh-counties",
                        title: "Welsh Counties",
                        symbol: "map.fill",
                        isPremium: true,
                        routeGroupId: "welsh-counties"
                    ),
                    CourseEntry(
                        resource: "scotland-councils",
                        title: "Scottish Council Areas",
                        symbol: "map.fill",
                        isPremium: true,
                        routeGroupId: "scotland-councils"
                    ),
                    CourseEntry(
                        resource: "ireland-counties",
                        title: "Irish Counties",
                        symbol: "map.fill",
                        isPremium: true,
                        routeGroupId: "ireland-counties"
                    )
                ]
            )
        ]
    )

    /// The route group a course belongs to, or nil if the resource isn't in the catalogue.
    static func routeGroupId(forResource resource: String) -> String? {
        entry(forResource: resource)?.routeGroupId
    }

    static func entry(forResource resource: String) -> CourseEntry? {
        allCourseEntries.first { $0.resource == resource }
    }
}
