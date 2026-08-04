import Foundation
import SwiftData

@Model final class SavedCourseSession {
    @Attribute(.unique) var courseResource: String
    var playbackModeRawValue: String
    var playOrderPlaceIds: [String]
    var currentNodeIndex: Int
    var correctPlaceIds: [String]
    var missedPlaceIds: [String]
    var updatedAt: Date

    init(
        courseResource: String,
        playbackMode: PlaybackMode,
        playOrderPlaceIds: [String],
        currentNodeIndex: Int,
        correctPlaceIds: [String],
        missedPlaceIds: [String],
        updatedAt: Date
    ) {
        self.courseResource = courseResource
        self.playbackModeRawValue = playbackMode.rawValue
        self.playOrderPlaceIds = playOrderPlaceIds
        self.currentNodeIndex = currentNodeIndex
        self.correctPlaceIds = correctPlaceIds
        self.missedPlaceIds = missedPlaceIds
        self.updatedAt = updatedAt
    }

    var playbackMode: PlaybackMode {
        PlaybackMode(rawValue: playbackModeRawValue) ?? .inOrder
    }
}
