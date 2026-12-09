import CoreGraphics
import Testing

@testable import NameThePlace

/// `MapView.clearingPin` at the 14pt context label's size (a pill about 120 × 24pt).
struct ContextLabelTests {
    private let pin = CGPoint(x: 100, y: 100)
    private let half = CGSize(width: 60, height: 12)

    @Test func labelOnThePinIsPushedBelowIt() {
        let center = MapView.clearingPin(CGPoint(x: 100, y: 100), half: half, pin: pin)
        // Pill top edge sits the clearance (11pt) below the pin.
        #expect(center == CGPoint(x: 100, y: 123))
    }

    @Test func labelLeaningAboveThePinIsPushedAboveIt() {
        let center = MapView.clearingPin(CGPoint(x: 100, y: 95), half: half, pin: pin)
        #expect(center == CGPoint(x: 100, y: 77))
    }

    @Test func wideLabelCoveringThePinOffCentreIsPushedClear() {
        // Centred 50pt right of the pin, but the wider pill still reaches over it.
        let center = MapView.clearingPin(CGPoint(x: 150, y: 104), half: half, pin: pin)
        #expect(center == CGPoint(x: 150, y: 123))
    }

    @Test func labelAlreadyClearOfThePinStays() {
        let original = CGPoint(x: 100, y: 140)
        #expect(MapView.clearingPin(original, half: half, pin: pin) == original)
    }

    @Test func labelWithNoPinStays() {
        let original = CGPoint(x: 100, y: 100)
        #expect(MapView.clearingPin(original, half: half, pin: nil) == original)
    }
}
