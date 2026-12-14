import CoreGraphics
import Foundation
import Testing
@testable import KotobaCore

private let s0 = Date(timeIntervalSince1970: 4_000_000)
private func at(_ s: Double) -> Date { s0.addingTimeInterval(s) }
private let strip = CGRect(x: 0, y: 0, width: 2000, height: 0)

private func cat(_ id: Int, x: CGFloat, y: CGFloat = 0, moving: Bool = false, free: Bool = true,
                 activity: String? = nil, start: Date? = nil, end: Date? = nil,
                 legTarget: CGPoint? = nil, legStart: Date? = nil, age: TimeInterval? = 30) -> SocialPet {
    SocialPet(id: id, position: CGPoint(x: x, y: y), facing: .right, isMoving: moving, gait: .walk,
              legTarget: legTarget, legStartedAt: legStart, isFree: free, activity: activity,
              activityStartedAt: start, activityEndsAt: end, wordAge: age)
}

private func director(swap: Double = 0, play: Double = 0, nap: Double = 0, follow: Double = 0) -> SocialDirector {
    let d = SocialDirector(rng: SeededRNG(seed: 9))
    d.chances = .init(swap: swap, play: play, nap: nap, follow: follow)
    return d
}

@Test func closeCatsGreetFacingEachOther() {
    let out = director().update(cats: [cat(0, x: 100), cat(1, x: 200)], mode: .bottomEdge, bounds: strip, now: s0)
    #expect(out[0]?.kind == .greet && out[0]?.partner == 1)
    #expect(out[0]?.steps.first == .face(.right))
    #expect(out[1]?.steps.first == .face(.left))
    // The pack's meow faces the viewer, so they first sit sideways looking at each other.
    #expect(Array(out[0]!.steps.prefix(3)) == [.face(.right), .play(SpriteAnimator.sitSide(.right), 1.5), .play(SpriteAnimator.meow, 1.2)])
    #expect(Array(out[1]!.steps.prefix(3)) == [.face(.left), .play(SpriteAnimator.sitSide(.left), 1.5), .play(SpriteAnimator.meow, 1.2)])
}

@Test func farOrBusyCatsDoNotGreet() {
    let d = director()
    #expect(d.update(cats: [cat(0, x: 100), cat(1, x: 300)], mode: .bottomEdge, bounds: strip, now: s0).isEmpty)
    #expect(d.update(cats: [cat(0, x: 100), cat(1, x: 150, free: false)], mode: .bottomEdge, bounds: strip, now: s0).isEmpty)
}

@Test func greetHasACooldownPerPair() {
    let d = director()
    let cats = [cat(0, x: 100), cat(1, x: 200)]
    #expect(!d.update(cats: cats, mode: .bottomEdge, bounds: strip, now: s0).isEmpty)
    #expect(d.update(cats: cats, mode: .bottomEdge, bounds: strip, now: at(30)).isEmpty)
    #expect(!d.update(cats: cats, mode: .bottomEdge, bounds: strip, now: at(61)).isEmpty)
}

@Test func swapNeedsOldEnoughWords() {
    let d = director(swap: 1)
    let young = d.update(cats: [cat(0, x: 100, age: 5), cat(1, x: 200)], mode: .bottomEdge, bounds: strip, now: s0)
    #expect(young[0]?.steps.contains(.swapWords(with: 1)) == false)
    let old = director(swap: 1).update(cats: [cat(0, x: 100), cat(1, x: 200)], mode: .bottomEdge, bounds: strip, now: s0)
    #expect(old[0]?.steps.contains(.swapWords(with: 1)) == true)
}

@Test func playEndsWithAChaseAwayFromTheSwiper() {
    let out = director(play: 1).update(cats: [cat(0, x: 100), cat(1, x: 200)], mode: .bottomEdge, bounds: strip, now: s0)
    guard case .goTo(let away, .run)? = out[1]?.steps.first(where: { if case .goTo = $0 { return true }; return false }),
          case .goTo(let chase, .run)? = out[0]?.steps.first(where: { if case .goTo = $0 { return true }; return false })
    else { Issue.record("missing chase"); return }
    #expect(away.x >= 350 && away.x <= 450)     // 150–250 pt to the right of x=200
    #expect(abs(chase.x - (away.x - SocialDirector.chaseGap)) < 0.001)
    #expect(out[0]?.steps.contains(.play(SpriteAnimator.swipe(.right), 1.2)) == true)
}

@Test func napBuddyLiesDownBesideTheNapper() {
    let napper = cat(0, x: 500, activity: "nap", start: s0, end: at(20))
    let d = director(nap: 1)
    let out = d.update(cats: [napper, cat(1, x: 900)], mode: .bottomEdge, bounds: strip, now: s0)
    #expect(out[1]?.kind == .napTogether)
    #expect(out[1]?.steps.first == .goTo(CGPoint(x: 570, y: 0), .walk))
    #expect(out[1]?.steps.contains(.face(.left)) == true)
    // Only once per nap.
    #expect(d.update(cats: [napper, cat(1, x: 900)], mode: .bottomEdge, bounds: strip, now: at(1))[1] == nil)
}

@Test func followerGoesBehindTheLeader() {
    let leader = cat(0, x: 100, moving: true, legTarget: CGPoint(x: 600, y: 0), legStart: s0)
    let out = director(follow: 1).update(cats: [leader, cat(1, x: 1500)], mode: .bottomEdge, bounds: strip, now: s0)
    #expect(out[1]?.kind == .follow)
    #expect(out[1]?.steps == [.wait(0.8), .goTo(CGPoint(x: 530, y: 0), .walk)])
}

@Test func disabledInteractionsNeverHappen() {
    let d = director(swap: 1, play: 1, nap: 1, follow: 1)
    d.enabled = []
    let cats = [cat(0, x: 100), cat(1, x: 200)]
    #expect(d.update(cats: cats, mode: .bottomEdge, bounds: strip, now: s0).values.allSatisfy { $0.kind == nil })
}

@Test func restingCatsTooCloseSpreadOut() {
    let d = director()
    d.enabled = []
    let out = d.update(cats: [cat(0, x: 100), cat(1, x: 120)], mode: .bottomEdge, bounds: strip, now: s0)
    guard case .goTo(let p, .walk)? = out[1]?.steps.first else { Issue.record("no separation"); return }
    #expect(p.x - 120 >= 80 && p.x - 120 <= 150)
    #expect(out[0] == nil)
}

@Test func napBuddyMustArriveInTime() {
    // 1000 pt away, 20 s of nap left: walking (25 s) is too slow, running (10 s) makes it.
    let napper = cat(0, x: 500, activity: "nap", start: s0, end: at(20))
    let out = director(nap: 1).update(cats: [napper, cat(1, x: 1570)], mode: .bottomEdge, bounds: strip, now: s0)
    #expect(out[1]?.steps.first == .goTo(CGPoint(x: 570, y: 0), .run))
    // Too far even running: nobody joins.
    let short = cat(0, x: 500, activity: "nap", start: s0, end: at(10))
    #expect(director(nap: 1).update(cats: [short, cat(1, x: 1570)], mode: .bottomEdge, bounds: strip, now: s0)[1] == nil)
}

@Test func overlappingCatsSpreadOutEvenMidActivity() {
    // Both sat down in the same corner and are licking / sitting: one walks away.
    let d = director()
    d.enabled = [] // no greeting, only separation
    let out = d.update(cats: [cat(0, x: 0, activity: "lick", start: s0, end: at(5)),
                              cat(1, x: 10, activity: "sit", start: s0, end: at(5))],
                       mode: .bottomEdge, bounds: strip, now: s0)
    guard case .goTo(let p, _)? = out[1]?.steps.first else { Issue.record("no separation"); return }
    #expect(p.x >= 60)
}

@Test func nappingCatIsNotMovedAway() {
    let d = director()
    d.enabled = []
    let out = d.update(cats: [cat(0, x: 0, activity: "nap", start: s0, end: at(20)),
                              cat(1, x: 10, activity: "nap", start: s0, end: at(20))],
                       mode: .bottomEdge, bounds: strip, now: s0)
    #expect(out.isEmpty)
}
