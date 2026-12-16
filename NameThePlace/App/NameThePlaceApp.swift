import SwiftData
import SwiftUI

@main
@MainActor
struct NameThePlaceApp: App {
    private let modelContainer: ModelContainer
    @State private var appData: AppDataStore

    init() {
        var dependencies = AppDependencies.live
        var isStoredInMemoryOnly = ProcessInfo.isRunningUnitTests
        #if DEBUG
            let uiTestScenario = UITestScenario.current
            if let uiTestScenario {
                dependencies = uiTestScenario.makeDependencies()
                isStoredInMemoryOnly = true
            }
        #endif

        let modelContainer = ModelContainer.appContainer(isStoredInMemoryOnly: isStoredInMemoryOnly)
        #if DEBUG
            uiTestScenario?.seed(into: modelContainer.mainContext)
        #endif
        self.modelContainer = modelContainer
        _appData = State(
            initialValue: AppDataStore(dependencies: dependencies, modelContext: modelContainer.mainContext)
        )
    }

    var body: some Scene {
        WindowGroup {
            // Unit tests run inside the app, so skip the game (StoreKit, map loading, saving)
            // while they're running.
            if ProcessInfo.isRunningUnitTests {
                // Never seen by players, so kept out of the string catalog.
                Text(verbatim: "Running unit tests…")
            } else {
                GameScreen()
                    .appEnvironment(appData)
                    .task { await appData.start() }
            }
        }
        // ProgressStore writes through the same container that the views' @Query lists read.
        .modelContainer(modelContainer)
    }
}

extension View {
    /// Shares the app's data stores with every view.
    func appEnvironment(_ appData: AppDataStore) -> some View {
        self
            .environment(appData)
            .environment(appData.purchases)
            .environment(appData.featureFlags)
            .environment(appData.game)
    }
}
