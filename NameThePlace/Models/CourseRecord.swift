import Foundation
import SwiftData

@Model final class CourseRecord {
    var courseResource: String
    var bestCorrect: Int
    var bestTotal: Int
    var lastPlayedDate: Date

    init(
        courseResource: String,
        bestCorrect: Int,
        bestTotal: Int,
        lastPlayedDate: Date
    ) {
        self.courseResource = courseResource
        self.bestCorrect = bestCorrect
        self.bestTotal = bestTotal
        self.lastPlayedDate = lastPlayedDate
    }
}
