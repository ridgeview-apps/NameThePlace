import SwiftData
import SwiftUI

@main struct NameThePlaceApp: App {
    @State private var appData = AppDataStore(dependencies: .live)

    var body: some Scene {
        WindowGroup {
            RootView()
                .appEnvironment(appData)
                .task { await appData.start() }
        }
        .modelContainer(for: [CourseRecord.self, SavedCourseSession.self])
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
