import Foundation
import SwiftData

@Model final class CourseRecord {
    var courseResource: String
    var bestCorrect: Int
    var bestTotal: Int
    var lastPlayedDate: Date
    var lastPlaybackModeRawValue: String = PlaybackMode.inOrder.rawValue

    init(
        courseResource: String,
        bestCorrect: Int,
        bestTotal: Int,
        lastPlayedDate: Date,
        lastPlaybackMode: PlaybackMode
    ) {
        self.courseResource = courseResource
        self.bestCorrect = bestCorrect
        self.bestTotal = bestTotal
        self.lastPlayedDate = lastPlayedDate
        self.lastPlaybackModeRawValue = lastPlaybackMode.rawValue
    }

    var lastPlaybackMode: PlaybackMode {
        PlaybackMode(rawValue: lastPlaybackModeRawValue) ?? .inOrder
    }
}
