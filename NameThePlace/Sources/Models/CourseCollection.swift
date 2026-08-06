import Foundation

/// A single course within a pack, with its own free/premium flag.
struct CourseEntry: Hashable {
    /// Bundle resource name (no extension) of the Course JSON file.
    let resource: String
    /// True if this course requires the IAP to play.
    let isPremium: Bool
    /// Route group this course shares its custom order with. Paired courses
    /// (e.g. a country course and its capital course) use the same value so a
    /// reorder of one reorders the other; standalone courses get a unique value.
    let routeGroupId: String
}

/// A top-level browse group containing related course packs.
struct CourseCatalogueGroup: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
    let subtitle: String
    let collections: [CourseCollection]
}

/// A pack grouping related courses.
/// The catalogue is hardcoded here; wire to a JSON catalogue if it grows unwieldy.
struct CourseCollection: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
    /// Short descriptor shown on the pack card (e.g. "Countries & Capitals").
    let subtitle: String
    let courses: [CourseEntry]

    static let catalogue: [CourseCatalogueGroup] = [
        CourseCatalogueGroup(
            id: "world-geography",
            title: "World Geography",
            symbol: "globe.europe.africa.fill",
            subtitle: "Countries & capitals",
            collections: worldGeography
        ),
        CourseCatalogueGroup(
            id: "states-counties",
            title: "States & Counties",
            symbol: "map.fill",
            subtitle: "Local regions & capitals",
            collections: statesAndCounties
        )
    ]

    static var allCollections: [CourseCollection] {
        catalogue.flatMap(\.collections)
    }

    static var allCourseEntries: [CourseEntry] {
        allCollections.flatMap(\.courses)
    }

    private static let worldGeography: [CourseCollection] = [
        CourseCollection(
            id: "europe",
            title: "Europe",
            symbol: "globe.europe.africa.fill",
            subtitle: "Countries & Capitals",
            courses: [
                CourseEntry(resource: "europe-countries", isPremium: false, routeGroupId: "europe-cc"),
                CourseEntry(resource: "europe-capitals", isPremium: false, routeGroupId: "europe-cc")
            ]
        ),
        CourseCollection(
            id: "north-america",
            title: "North America",
            symbol: "globe.americas.fill",
            subtitle: "Countries & Capitals",
            courses: [
                CourseEntry(
                    resource: "north-america-countries",
                    isPremium: false,
                    routeGroupId: "na-cc"
                ),
                CourseEntry(
                    resource: "north-america-capitals",
                    isPremium: true,
                    routeGroupId: "na-cc"
                )
            ]
        ),
        CourseCollection(
            id: "asia",
            title: "Asia",
            symbol: "globe.asia.australia.fill",
            subtitle: "Countries & Capitals",
            courses: [
                CourseEntry(resource: "asia-countries", isPremium: false, routeGroupId: "asia-cc"),
                CourseEntry(resource: "asia-capitals", isPremium: true, routeGroupId: "asia-cc")
            ]
        ),
        CourseCollection(
            id: "africa",
            title: "Africa",
            symbol: "globe.europe.africa.fill",
            subtitle: "Countries & Capitals",
            courses: [
                CourseEntry(
                    resource: "africa-countries",
                    isPremium: false,
                    routeGroupId: "africa-cc"
                ),
                CourseEntry(resource: "africa-capitals", isPremium: true, routeGroupId: "africa-cc")
            ]
        ),
        CourseCollection(
            id: "south-america",
            title: "South America",
            symbol: "globe.americas.fill",
            subtitle: "Countries & Capitals",
            courses: [
                CourseEntry(
                    resource: "south-america-countries",
                    isPremium: false,
                    routeGroupId: "sa-cc"
                ),
                CourseEntry(
                    resource: "south-america-capitals",
                    isPremium: true,
                    routeGroupId: "sa-cc"
                )
            ]
        ),
        CourseCollection(
            id: "oceania",
            title: "Australia & Oceania",
            symbol: "globe.asia.australia.fill",
            subtitle: "Countries & Capitals",
            courses: [
                CourseEntry(
                    resource: "oceania-countries",
                    isPremium: false,
                    routeGroupId: "oceania-cc"
                ),
                CourseEntry(
                    resource: "oceania-capitals",
                    isPremium: true,
                    routeGroupId: "oceania-cc"
                )
            ]
        )
    ]

    private static let statesAndCounties: [CourseCollection] = [
        CourseCollection(
            id: "united-states",
            title: "United States",
            symbol: "map.fill",
            subtitle: "States & Capitals",
            courses: [
                CourseEntry(resource: "us-states", isPremium: true, routeGroupId: "us-states"),
                CourseEntry(
                    resource: "us-state-capitals",
                    isPremium: true,
                    routeGroupId: "us-states"
                )
            ]
        ),
        CourseCollection(
            id: "canada",
            title: "Canada",
            symbol: "map.fill",
            subtitle: "Provinces & Capitals",
            courses: [
                CourseEntry(
                    resource: "canada-provinces",
                    isPremium: true,
                    routeGroupId: "canada-provinces"
                ),
                CourseEntry(
                    resource: "canada-province-capitals",
                    isPremium: true,
                    routeGroupId: "canada-provinces"
                )
            ]
        ),
        CourseCollection(
            id: "united-kingdom",
            title: "United Kingdom",
            symbol: "map.fill",
            subtitle: "Counties",
            courses: [
                CourseEntry(
                    resource: "english-counties",
                    isPremium: true,
                    routeGroupId: "english-counties"
                ),
                CourseEntry(
                    resource: "welsh-counties",
                    isPremium: true,
                    routeGroupId: "welsh-counties"
                ),
                CourseEntry(
                    resource: "scotland-councils",
                    isPremium: true,
                    routeGroupId: "scotland-councils"
                )
            ]
        ),
        CourseCollection(
            id: "ireland",
            title: "Ireland",
            symbol: "map.fill",
            subtitle: "Counties",
            courses: [
                CourseEntry(
                    resource: "ireland-counties",
                    isPremium: true,
                    routeGroupId: "ireland-counties"
                )
            ]
        )
    ]

    /// The route group a course belongs to, or nil if the resource isn't in the catalogue.
    static func routeGroupId(forResource resource: String) -> String? {
        for pack in allCollections {
            if let entry = pack.courses.first(where: { $0.resource == resource }) {
                return entry.routeGroupId
            }
        }
        return nil
    }

    static func entry(forResource resource: String) -> CourseEntry? {
        allCourseEntries.first { $0.resource == resource }
    }
}
