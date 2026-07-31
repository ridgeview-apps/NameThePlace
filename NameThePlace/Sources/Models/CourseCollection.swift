import Foundation

/// A single course within a pack, with its own free/premium flag.
struct CourseEntry: Hashable {
    /// Bundle resource name (no extension) of the Course JSON file.
    let resource: String
    /// True if this course requires the IAP to play.
    let isPremium: Bool
}

/// A continent-level pack grouping related courses.
/// The catalogue is hardcoded here; wire to a JSON catalogue if it grows unwieldy.
struct CourseCollection: Identifiable, Hashable {
    let id: String
    let title: String
    let symbol: String
    /// Short descriptor shown on the pack card (e.g. "Countries & Capitals").
    let subtitle: String
    let courses: [CourseEntry]

    // Stub: replace with StoreKit receipt check once IAP is wired.
    static let purchased = true

    static let catalogue: [CourseCollection] = [
        CourseCollection(
            id: "europe",
            title: "Europe",
            symbol: "globe.europe.africa.fill",
            subtitle: "Countries & Capitals",
            courses: [
                CourseEntry(resource: "europe-countries", isPremium: false),
                CourseEntry(resource: "europe-capitals", isPremium: false)
            ]
        ),
        CourseCollection(
            id: "north-america",
            title: "North America",
            symbol: "globe.americas.fill",
            subtitle: "Countries, Capitals & States",
            courses: [
                CourseEntry(resource: "north-america-countries", isPremium: false),
                CourseEntry(resource: "north-america-capitals", isPremium: false),
                CourseEntry(resource: "us-states", isPremium: true),
                CourseEntry(resource: "us-state-capitals", isPremium: true)
            ]
        ),
        CourseCollection(
            id: "asia",
            title: "Asia",
            symbol: "globe.asia.australia.fill",
            subtitle: "Countries & Capitals",
            courses: [
                CourseEntry(resource: "asia-countries", isPremium: false),
                CourseEntry(resource: "asia-capitals", isPremium: false)
            ]
        ),
        CourseCollection(
            id: "africa",
            title: "Africa",
            symbol: "globe.europe.africa.fill",
            subtitle: "Countries & Capitals",
            courses: [
                CourseEntry(resource: "africa-countries", isPremium: false),
                CourseEntry(resource: "africa-capitals", isPremium: false)
            ]
        ),
        CourseCollection(
            id: "south-america",
            title: "South America",
            symbol: "globe.americas.fill",
            subtitle: "Countries & Capitals",
            courses: [
                CourseEntry(resource: "south-america-countries", isPremium: false),
                CourseEntry(resource: "south-america-capitals", isPremium: false)
            ]
        ),
        CourseCollection(
            id: "oceania",
            title: "Oceania",
            symbol: "globe.asia.australia.fill",
            subtitle: "Countries & Capitals",
            courses: [
                CourseEntry(resource: "oceania-countries", isPremium: false),
                CourseEntry(resource: "oceania-capitals", isPremium: false)
            ]
        )
    ]
}
