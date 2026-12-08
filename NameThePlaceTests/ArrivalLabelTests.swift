import CoreGraphics
import Testing

@testable import NameThePlace

struct ArrivalLabelTests {

    @Test(arguments: [(0.0, 2.0), (0.25, 1.75), (0.5, 1.5), (1.0, 1.0)])
    func scaleShrinksFromDoubleToNormalAcrossTheFlight(progress: Double, expected: Double) {
        #expect(ArrivalLabel.scale(flightProgress: progress) == expected)
    }

    @Test func scaleClampsProgressOutsideTheFlight() {
        #expect(ArrivalLabel.scale(flightProgress: -0.5) == 2.0)
        #expect(ArrivalLabel.scale(flightProgress: 1.5) == 1.0)
    }

    @Test func shortLabelsKeepTheirScale() {
        #expect(ArrivalLabel.cappedScale(2.0, labelWidth: 60, availableWidth: 358) == 2.0)
    }

    @Test func longLabelsAreCappedToFitTheScreen() {
        #expect(ArrivalLabel.cappedScale(2.0, labelWidth: 200, availableWidth: 300) == 1.5)
    }

    @Test func cappingNeverShrinksBelowNormalSize() {
        #expect(ArrivalLabel.cappedScale(2.0, labelWidth: 400, availableWidth: 300) == 1.0)
    }
}
