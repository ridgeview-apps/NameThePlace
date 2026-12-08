import SwiftData
import SwiftUI

@main
@MainActor
struct NameThePlaceApp: App {
    private let modelContainer: ModelContainer
    @State private var appData: AppDataStore

    init() {
        let modelContainer = ModelContainer.appContainer()
        self.modelContainer = modelContainer
        _appData = State(
            initialValue: AppDataStore(dependencies: .live, modelContext: modelContainer.mainContext)
        )
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .appEnvironment(appData)
                .task { await appData.start() }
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
    }
}
