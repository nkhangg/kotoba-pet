import CoreGraphics
import Foundation
import Testing
@testable import KotobaCore

private let w0 = Date(timeIntervalSince1970: 5_000_000)

/// `x` is the cat's centre (feet).
private func cat(_ id: Int, x: CGFloat, y: CGFloat = 0, mood: Mood = .normal, screen: Int = 0, free: Bool = true) -> ItemPet {
    ItemPet(id: id, screen: screen, position: CGPoint(x: x, y: y), isFree: free, isMoving: false,
            fullness: 80, mood: mood, activity: nil, activityStartedAt: nil)
}

private func wand(x: CGFloat, y: CGFloat = 60, movedAt: Date = w0, screen: Int = 0, horizontal: Bool = false) -> Wand {
    Wand(screen: screen, point: CGPoint(x: x, y: y), movedAt: movedAt, horizontalOnly: horizontal)
}

private func eager() -> WandDirector {
    let d = WandDirector(rng: SeededRNG(seed: 2))
    d.normalChance = 1
    return d
}

@Test func twoNearestLivelyCatsChaseAMovingWand() {
    let d = eager()
    let out = d.update(cats: [cat(0, x: 0), cat(1, x: 480), cat(2, x: 560), cat(3, x: 520, mood: .sluggish),
                              cat(4, x: 530, screen: 1)],
                       wand: wand(x: 500), now: w0)
    #expect(Set(out.keys) == [1, 2])
    #expect(out[1]?.steps == [.chaseWand(.run), .pounceWand])
}

@Test func farCatsAndAStillWandAreIgnored() {
    let d = eager()
    #expect(d.update(cats: [cat(0, x: 0)], wand: wand(x: WandDirector.radius + 50), now: w0).isEmpty)
    let still = wand(x: 100, movedAt: w0.addingTimeInterval(-WandDirector.stillAfter - 1))
    #expect(d.update(cats: [cat(0, x: 0)], wand: still, now: w0).isEmpty)
    #expect(d.update(cats: [cat(0, x: 0)], wand: nil, now: w0).isEmpty)
}

@Test func atMostTwoChasersAndARestAfterPlaying() {
    let d = eager()
    _ = d.update(cats: [cat(0, x: 10), cat(1, x: 20)], wand: wand(x: 0), now: w0)
    // Both busy: a third waits.
    #expect(d.update(cats: [cat(2, x: 5)], wand: wand(x: 0), now: w0).isEmpty)
    d.release(cat: 0, now: w0)
    // Cat 0 just played: it rests a moment; cat 2 may take the free place.
    let next = d.update(cats: [cat(0, x: 1), cat(2, x: 5)], wand: wand(x: 0), now: w0.addingTimeInterval(1))
    #expect(Set(next.keys) == [2])
    d.release(cat: 2, now: w0.addingTimeInterval(1))
    let later = d.update(cats: [cat(0, x: 1)], wand: wand(x: 0, movedAt: w0.addingTimeInterval(5)),
                         now: w0.addingTimeInterval(1 + WandDirector.restAfterPlay + 0.1))
    #expect(Set(later.keys) == [0])
}

@Test func reachDependsOnTheMode() {
    let feet = CGPoint(x: 100, y: 0)
    #expect(WandDirector.canReach(from: feet, feather: CGPoint(x: 130, y: 40), horizontalOnly: false))
    #expect(!WandDirector.canReach(from: feet, feather: CGPoint(x: 100, y: 300), horizontalOnly: false))
    // Along the bottom only x counts, as long as the feather hangs low enough to jump at.
    #expect(WandDirector.canReach(from: feet, feather: CGPoint(x: 140, y: 90), horizontalOnly: true))
    #expect(!WandDirector.canReach(from: feet, feather: CGPoint(x: 140, y: WandDirector.jumpHeight + 1),
                                   horizontalOnly: true))
}

@Test func catchingTheFeatherMakesTheCatHappier() {
    #expect(HappinessEvent.playedWand.amount == 5)
}
