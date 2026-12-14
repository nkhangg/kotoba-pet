import CoreGraphics
import Testing
@testable import KotobaCore

private func item(_ id: Int, x: CGFloat, y: CGFloat, width: CGFloat = 100, sign: CGFloat = 40) -> SignStacker.Item {
    SignStacker.Item(id: id, origin: CGPoint(x: x, y: y), width: width, signHeight: sign)
}

@Test func farApartVerticallyNoLift() {
    // Same column, one cat high above the other: signs don't touch.
    let lifts = SignStacker.lifts([item(0, x: 100, y: 0), item(1, x: 120, y: 400)], catHeight: 72)
    #expect(lifts[0] == 0)
    #expect(lifts[1] == 0)
}

@Test func sideBySideOverlappingSignsStack() {
    let lifts = SignStacker.lifts([item(0, x: 100, y: 0), item(1, x: 150, y: 0)], catHeight: 72)
    #expect(lifts[0] == 0)
    #expect(lifts[1] == 44) // above the first sign (40) plus the 4 pt gap
}

@Test func notOverlappingHorizontallyNoLift() {
    let lifts = SignStacker.lifts([item(0, x: 0, y: 0), item(1, x: 200, y: 0)], catHeight: 72)
    #expect(lifts[1] == 0)
}

@Test func threeInARowStackHigher() {
    let lifts = SignStacker.lifts([item(0, x: 0, y: 0), item(1, x: 30, y: 0), item(2, x: 60, y: 0)], catHeight: 72)
    #expect(lifts[1] == 44)
    #expect(lifts[2] == 88)
}

@Test func slightlyLowerCatOnlyLiftsAsFarAsNeeded() {
    // Cat 1 stands 20 pt higher: its sign starts 20 pt up, so it needs 24 pt less.
    let lifts = SignStacker.lifts([item(0, x: 100, y: 0), item(1, x: 150, y: 20)], catHeight: 72)
    #expect(lifts[1] == 24)
}
