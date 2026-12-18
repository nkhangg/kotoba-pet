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

@Test func pinnedSignStaysAndOthersMoveAboveIt() {
    // A quiz card (pinned) is placed first even though its cat is to the right / higher.
    let quiz = SignStacker.Item(id: 0, origin: CGPoint(x: 150, y: 10), width: 216, signHeight: 200, pinned: true)
    let lifts = SignStacker.lifts([item(1, x: 100, y: 0), quiz], catHeight: 72)
    #expect(lifts[0] == 0)
    #expect(lifts[1]! > 0)
}

@Test func liftNeverPushesASignPastTheTop() {
    // Three tall signs on one spot: without a cap the third would go ~2×120 up.
    let tall = (0..<3).map { SignStacker.Item(id: $0, origin: CGPoint(x: 0, y: 0), width: 100, signHeight: 120) }
    let lifts = SignStacker.lifts(tall, catHeight: 72, maxHeight: 320)
    for (id, lift) in lifts {
        #expect(72 + lift + 120 <= 320, "sign \(id) lifted \(lift)")
    }
    #expect(lifts[1]! > 0) // still moved as far as it can
}

@Test func signTallerThanTheRoomIsNotLifted() {
    let big = SignStacker.Item(id: 1, origin: CGPoint(x: 0, y: 0), width: 100, signHeight: 300)
    let lifts = SignStacker.lifts([item(0, x: 0, y: 0), big], catHeight: 72, maxHeight: 320)
    #expect(lifts[1] == 0)
}
