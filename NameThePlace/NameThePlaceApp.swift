import SwiftData
import SwiftUI

@main struct NameThePlaceApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: [CourseRecord.self, RouteOrder.self, SavedCourseSession.self])
    }
}
