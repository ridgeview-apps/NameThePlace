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

    // MARK: - Frame

    @Test(arguments: [
        (LabelDirection.right, CGRect(x: 100, y: 90, width: 60, height: 20)),
        (LabelDirection.left, CGRect(x: 40, y: 90, width: 60, height: 20)),
        (LabelDirection.below, CGRect(x: 70, y: 100, width: 60, height: 20)),
        (LabelDirection.above, CGRect(x: 70, y: 80, width: 60, height: 20))
    ])
    func frameSitsOnTheAnchorsSide(direction: LabelDirection, expected: CGRect) {
        let frame = ArrivalLabel.frame(
            size: CGSize(width: 60, height: 20),
            direction: direction,
            anchor: CGPoint(x: 100, y: 100)
        )
        #expect(frame == expected)
    }

    // MARK: - Keeping the label on screen

    /// An iPhone-sized map with the 16pt margin.
    private let bounds = CGRect(x: 16, y: 16, width: 358, height: 812)

    @Test func labelInsideTheScreenDoesNotMove() {
        let frame = CGRect(x: 100, y: 100, width: 120, height: 40)
        let normalFrame = CGRect(x: 100, y: 110, width: 60, height: 20)

        #expect(ArrivalLabel.inwardShift(for: frame, normalFrame: normalFrame, within: bounds) == .zero)
    }

    @Test func labelPastTheRightEdgeMovesLeft() {
        // Dublin: a label to the right of a pin near the right edge.
        let frame = CGRect(x: 300, y: 500, width: 120, height: 40)
        let normalFrame = CGRect(x: 300, y: 510, width: 60, height: 20)

        let shift = ArrivalLabel.inwardShift(for: frame, normalFrame: normalFrame, within: bounds)

        #expect(shift == CGSize(width: -46, height: 0))
    }

    @Test func labelPastTheLeftEdgeMovesRight() {
        let frame = CGRect(x: -30, y: 500, width: 120, height: 40)
        let normalFrame = CGRect(x: 30, y: 510, width: 60, height: 20)

        let shift = ArrivalLabel.inwardShift(for: frame, normalFrame: normalFrame, within: bounds)

        #expect(shift == CGSize(width: 46, height: 0))
    }

    @Test func labelPastTheTopOrBottomMovesIn() {
        let nearTop = CGRect(x: 100, y: 4, width: 120, height: 40)
        let nearBottom = CGRect(x: 100, y: 810, width: 120, height: 40)
        let normalFrame = CGRect(x: 100, y: 400, width: 60, height: 20)

        #expect(
            ArrivalLabel.inwardShift(for: nearTop, normalFrame: normalFrame, within: bounds)
                == CGSize(width: 0, height: 12)
        )
        #expect(
            ArrivalLabel.inwardShift(for: nearBottom, normalFrame: normalFrame, within: bounds)
                == CGSize(width: 0, height: -22)
        )
    }

    @Test func labelMovesNoFurtherInThanTheNormalSizeLabel() {
        // The Canvas label already overhangs the right margin by 10pt, so the enlarged one may
        // too; it hands back at normal size without a jump.
        let frame = CGRect(x: 340, y: 500, width: 120, height: 40)
        let normalFrame = CGRect(x: 324, y: 510, width: 60, height: 20)

        let shift = ArrivalLabel.inwardShift(for: frame, normalFrame: normalFrame, within: bounds)

        #expect(shift == CGSize(width: -76, height: 0))
    }

    @Test func normalSizeLabelNeverMoves() {
        let normalFrame = CGRect(x: 360, y: 820, width: 60, height: 20)

        #expect(ArrivalLabel.inwardShift(for: normalFrame, normalFrame: normalFrame, within: bounds) == .zero)
    }

    @Test func labelWiderThanTheScreenKeepsItsLeadingEdgeIn() {
        let frame = CGRect(x: 200, y: 500, width: 400, height: 40)
        let normalFrame = CGRect(x: 200, y: 510, width: 200, height: 20)

        let shift = ArrivalLabel.inwardShift(for: frame, normalFrame: normalFrame, within: bounds)

        #expect(shift == CGSize(width: -184, height: 0))
    }
}
