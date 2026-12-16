#if DEBUG
    import Foundation
    import StoreKit
    import SwiftData

    enum UITestScenario: String {
        case europeCountries
        case usStates
        case asiaCapitals
        case africaCountriesLastQuestion

        static let launchArgument = "-ui-test-scenario"

        static var current: UITestScenario? {
            let arguments = ProcessInfo.processInfo.arguments
            guard let index = arguments.firstIndex(of: launchArgument) else { return nil }
            guard arguments.indices.contains(index + 1),
                let scenario = UITestScenario(rawValue: arguments[index + 1])
            else {
                preconditionFailure("Unknown UI test scenario: \(arguments.dropFirst(index + 1).first ?? "none")")
            }
            return scenario
        }

        @MainActor
        func makeDependencies() -> AppDependencies {
            let suiteName = "ui-tests"
            guard let userDefaults = UserDefaults(suiteName: suiteName) else {
                preconditionFailure("Couldn't create the UI test UserDefaults")
            }
            userDefaults.removePersistentDomain(forName: suiteName)
            let flags = FeatureFlags(isFastPlayEnabled: true, isPaywallBypassed: true)
            if let data = try? JSONEncoder().encode(flags) {
                userDefaults.set(data, forKey: FeatureFlagsStore.userDefaultsKey)
            }
            return AppDependencies(
                userDefaults: userDefaults,
                fullVersionProductID: AppDependencies.live.fullVersionProductID,
                // `.xcode` (not the install record), so the bypass applies without StoreKit
                readInstallEnvironment: { .xcode }
            )
        }

        @MainActor
        func seed(into modelContext: ModelContext) {
            let game = savedGame
            let course = Self.course(game.resource)
            let placeIds = course.nodes.map(\.placeId)
            let answeredIds = placeIds.prefix(game.currentNodeIndex)
            let missedIds = Set(game.missedPlaceIds)
            modelContext.insert(
                SavedCourseSession(
                    courseResource: game.resource,
                    playbackMode: .inOrder,
                    playOrderPlaceIds: placeIds,
                    currentNodeIndex: game.currentNodeIndex,
                    correctPlaceIds: answeredIds.filter { !missedIds.contains($0) },
                    missedPlaceIds: game.missedPlaceIds,
                    updatedAt: .now
                )
            )

            for (resource, missedCount) in Self.bestScores {
                let total = Self.course(resource).nodes.count
                modelContext.insert(
                    CourseRecord(
                        courseResource: resource,
                        bestCorrect: total - missedCount,
                        bestTotal: total,
                        lastPlayedDate: .now
                    )
                )
            }
            try? modelContext.save()
        }

        private var savedGame: (resource: String, currentNodeIndex: Int, missedPlaceIds: [String]) {
            switch self {
            case .europeCountries: ("europe-countries", 6, ["AND"])
            case .usStates: ("us-states", 11, ["ID"])
            case .asiaCapitals: ("asia-capitals", 9, ["ARM-cap"])
            case .africaCountriesLastQuestion: ("africa-countries", 54, ["DJI", "CAF"])
            }
        }

        // Misses (not scores), so they stay right if a course's length changes
        private static let bestScores: [(resource: String, missedCount: Int)] = [
            ("europe-countries", 2),
            ("us-states", 3),
            ("canada-provinces", 0),
            ("english-counties", 7),
            ("scotland-councils", 4),
            ("ireland-counties", 2)
        ]

        private static func course(_ resource: String) -> Course {
            do {
                return try PlaceLoader.course(fromResource: resource)
            } catch {
                preconditionFailure("Couldn't load \(resource) for a UI test scenario: \(error)")
            }
        }
    }
#endif
