import CoreGraphics
import Foundation
import Testing
@testable import KotobaCore

private let w0 = Date(timeIntervalSince1970: 2_000_000)
private let wide = CGRect(x: 0, y: 0, width: 10_000, height: 0)
private func at(_ s: Double) -> Date { w0.addingTimeInterval(s) }

private func planner(_ mode: DisplayMode = .bottomEdge, _ bounds: CGRect = wide,
                     start: CGPoint = CGPoint(x: 5000, y: 0), seed: UInt64 = 1,
                     runChance: Double = 0) -> WalkPlanner {
    WalkPlanner(mode: mode, bounds: bounds, start: start, now: w0, runChance: runChance,
                rng: SeededRNG(seed: seed))
}

@Test func bottomEdgeStaysOnBottomInsideBounds() {
    let b = CGRect(x: 0, y: 50, width: 1000, height: 700)
    let p = planner(.bottomEdge, b, start: CGPoint(x: 500, y: 400), seed: 3)
    #expect(p.position == CGPoint(x: 500, y: 50))
    var ok = true
    for i in 1...12_000 {
        let s = p.tick(now: at(Double(i) * 0.1))
        ok = ok && s.position.y == 50 && s.position.x >= 0 && s.position.x <= 1000
    }
    #expect(ok)
}

@Test func wanderStaysInsideBounds() {
    let b = CGRect(x: 10, y: 20, width: 800, height: 600)
    let p = planner(.wander, b, start: CGPoint(x: 100, y: 100), seed: 5)
    var ok = true
    var ys = Set<Int>()
    for i in 1...12_000 {
        let s = p.tick(now: at(Double(i) * 0.1))
        ok = ok && b.insetBy(dx: -0.001, dy: -0.001).contains(s.position)
        ys.insert(Int(s.position.y))
    }
    #expect(ok)
    #expect(ys.count > 10) // really moves vertically
}

@Test func walksAtFortyPointsPerSecond() {
    let p = planner()
    #expect(p.tick(now: w0).isMoving)
    let s = p.tick(now: at(1))
    #expect(abs(abs(s.position.x - 5000) - 40) < 0.001)
}

@Test func legLengthAndRestInRange() {
    for seed in UInt64(0)..<10 {
        let p = planner(seed: seed)
        var t = w0
        var s = p.tick(now: t)
        while s.isMoving { t = t.addingTimeInterval(0.05); s = p.tick(now: t) }
        let leg = abs(s.position.x - 5000)
        #expect(leg >= 200 && leg <= 600)
        let stopped = t
        while !s.isMoving { t = t.addingTimeInterval(0.05); s = p.tick(now: t) }
        let rest = t.timeIntervalSince(stopped)
        #expect(rest >= 4 && rest <= 10.1)
    }
}

@Test func wanderRestInRange() {
    let p = planner(.wander, CGRect(x: 0, y: 0, width: 800, height: 600), start: .zero, seed: 9)
    var t = w0
    var s = p.tick(now: t)
    while s.isMoving { t = t.addingTimeInterval(0.05); s = p.tick(now: t) }
    let stopped = t
    while !s.isMoving { t = t.addingTimeInterval(0.05); s = p.tick(now: t) }
    let rest = t.timeIntervalSince(stopped)
    #expect(rest >= 6 && rest <= 15.1)
}

@Test func turnsAroundAtEdge() {
    let p = planner(.bottomEdge, CGRect(x: 0, y: 0, width: 1000, height: 0), start: CGPoint(x: 990, y: 0), seed: 2)
    #expect(p.tick(now: w0).facing == .left)
    #expect(p.tick(now: at(1)).position.x < 990)
}

@Test func holdFreezesAndReleaseResumesAfterDelay() {
    let p = planner(seed: 4)
    _ = p.tick(now: w0)
    let moving = p.tick(now: at(1))
    p.hold(now: at(1))
    let held = p.tick(now: at(6))
    #expect(!held.isMoving)
    #expect(held.position == moving.position)
    p.release(now: at(6))
    #expect(!p.tick(now: at(7)).isMoving)
    #expect(p.tick(now: at(7.6)).isMoving)
    #expect(p.tick(now: at(8.6)).position != moving.position)
}

@Test func reenteringDuringDelayCancelsResume() {
    let p = planner()
    p.hold(now: w0)
    p.release(now: at(1))
    p.hold(now: at(2))
    #expect(!p.tick(now: at(5)).isMoving)
}

@Test func relocateSnapsAndClamps() {
    let bottom = planner(.bottomEdge, CGRect(x: 0, y: 50, width: 1000, height: 500))
    bottom.relocate(to: CGPoint(x: 300, y: 500), now: w0)
    #expect(bottom.position == CGPoint(x: 300, y: 50))

    let wander = planner(.wander, CGRect(x: 0, y: 0, width: 800, height: 600), start: .zero)
    wander.relocate(to: CGPoint(x: 2000, y: -5), now: w0)
    #expect(wander.position == CGPoint(x: 800, y: 0))
}

@Test func updateBoundsClampsPosition() {
    let p = planner(.bottomEdge, CGRect(x: 0, y: 0, width: 1000, height: 0), start: CGPoint(x: 900, y: 0))
    p.updateBounds(CGRect(x: 0, y: 0, width: 500, height: 0))
    #expect(p.position.x == 500)
}

@Test func negativeBoundsDoNotCrash() {
    let p = planner(.wander, CGRect(x: 0, y: 0, width: -50, height: -10), start: .zero)
    _ = p.tick(now: w0)
    #expect(p.position == .zero)
}

@Test func targetExposedOnlyWhileMoving() {
    let p = planner(.bottomEdge, CGRect(x: 0, y: 30, width: 10_000, height: 400))
    #expect(p.target == nil) // resting before first tick
    _ = p.tick(now: w0)
    let target = p.target
    #expect(target != nil)
    #expect(target?.y == 30)
    p.hold(now: at(1))
    #expect(p.target == nil)
}

@Test func runningLegsMoveFasterThanWalking() {
    let walker = planner(runChance: 0)
    let runner = planner(runChance: 1)
    _ = walker.tick(now: w0)
    _ = runner.tick(now: w0)
    #expect(walker.gait == .walk && runner.gait == .run)
    let w = walker.tick(now: at(1)).position.x, r = runner.tick(now: at(1)).position.x
    #expect(abs(abs(w - 5000) - WalkPlanner.speed) < 0.001)
    #expect(abs(abs(r - 5000) - WalkPlanner.runSpeed) < 0.001)
    #expect(runner.currentSpeed == WalkPlanner.runSpeed)
}

@Test func goToOverridesRestWithGivenGait() {
    let p = planner()
    #expect(p.isResting)
    p.hold(now: w0)
    p.goTo(CGPoint(x: 5100, y: 999), gait: .run, now: w0)    // clamped to the bottom edge
    #expect(p.target == CGPoint(x: 5100, y: 0) && p.gait == .run && p.facing == .right)
    #expect(!p.isResting)
    let s = p.tick(now: at(1))
    #expect(s.position.x == 5100 && !s.isMoving)
    #expect(p.isResting)
}

@Test func legsNeverEndOnTopOfAnotherCat() {
    // A neighbour sits in the left corner; this cat keeps walking near it for a long time.
    for mode in [DisplayMode.bottomEdge, .wander] {
        let b = CGRect(x: 0, y: 0, width: 600, height: mode == .wander ? 300 : 0)
        let p = planner(mode, b, start: CGPoint(x: 300, y: 0), seed: 9)
        let other = CGPoint(x: 0, y: 0)
        p.neighbours = { [other] }
        var ends: [CGPoint] = []
        for i in 1...20_000 {
            let s = p.tick(now: at(Double(i) * 0.1))
            if !s.isMoving, ends.last != s.position { ends.append(s.position) }
        }
        #expect(ends.count > 10)
        #expect(ends.allSatisfy { hypot($0.x - other.x, $0.y - other.y) >= WalkPlanner.personalSpace - 0.5 }, "\(mode)")
    }
}

@Test func bottomEdgeStopsShortOfACatInTheCorner() {
    // Facing left from x=100 with a cat at 0: the leg ends at personalSpace, or turns around.
    let b = CGRect(x: 0, y: 0, width: 1000, height: 0)
    let p = planner(.bottomEdge, b, start: CGPoint(x: 100, y: 0), seed: 2)
    p.neighbours = { [CGPoint(x: 0, y: 0)] }
    _ = p.tick(now: w0)
    let t = p.target!
    #expect(t.x >= WalkPlanner.personalSpace)
}

@Test func bottomEdgeLegPastADoorLeavesTheScreen() {
    let b = CGRect(x: 0, y: 0, width: 1000, height: 0)
    let p = planner(.bottomEdge, b, start: CGPoint(x: 990, y: 0), seed: 4)
    p.exits = [Exit(edge: .right, span: 0...0)]
    var exited: Exit?
    for i in 1...6000 where exited == nil {
        exited = p.tick(now: at(Double(i) * 0.1)).exited
    }
    #expect(exited == Exit(edge: .right, span: 0...0))
    #expect(p.position.x == 1000)
}

@Test func withoutExitsTheEdgeIsAWall() {
    let b = CGRect(x: 0, y: 0, width: 1000, height: 0)
    let p = planner(.bottomEdge, b, start: CGPoint(x: 990, y: 0), seed: 4)
    var any = false
    for i in 1...6000 { any = any || p.tick(now: at(Double(i) * 0.1)).exited != nil }
    #expect(!any)
}

@Test func wanderPicksADoorPoint() {
    let b = CGRect(x: 0, y: 0, width: 800, height: 600)
    let p = planner(.wander, b, start: CGPoint(x: 100, y: 100), seed: 6)
    p.exitChance = 1
    p.exits = [Exit(edge: .left, span: 200...300)]
    _ = p.tick(now: w0)
    let t = p.target!
    #expect(t.x == 0 && (200...300).contains(t.y))
    #expect(p.exiting?.edge == .left)
}

@Test func goToCancelsAnExitLeg() {
    let b = CGRect(x: 0, y: 0, width: 800, height: 600)
    let p = planner(.wander, b, start: CGPoint(x: 100, y: 100), seed: 6)
    p.exitChance = 1
    p.exits = [Exit(edge: .left, span: 200...300)]
    _ = p.tick(now: w0)
    p.goTo(CGPoint(x: 400, y: 400), gait: .walk, now: w0)
    #expect(p.exiting == nil)
}

@Test func bottomEdgeHeadsForTheCursorColumn() {
    let b = CGRect(x: 0, y: 0, width: 2000, height: 0)
    let p = planner(.bottomEdge, b, start: CGPoint(x: 100, y: 0), seed: 3)
    p.lureChance = 1
    p.lure = { .point(CGPoint(x: 900, y: 500)) }
    _ = p.tick(now: w0)
    #expect(p.target == CGPoint(x: 900 - WalkPlanner.lureDistance, y: 0))
}

@Test func wanderStopsShortOfTheCursor() {
    let b = CGRect(x: 0, y: 0, width: 1500, height: 900)
    let p = planner(.wander, b, start: CGPoint(x: 100, y: 100), seed: 3)
    p.lureChance = 1
    let cursor = CGPoint(x: 700, y: 500)
    p.lure = { .point(cursor) }
    _ = p.tick(now: w0)
    let t = p.target!
    #expect(abs(hypot(t.x - cursor.x, t.y - cursor.y) - WalkPlanner.lureDistance) < 0.5)
}

@Test func alreadyNearTheCursorStaysPut() {
    let b = CGRect(x: 0, y: 0, width: 1500, height: 900)
    let p = planner(.wander, b, start: CGPoint(x: 650, y: 500), seed: 3)
    p.lureChance = 1
    p.lure = { .point(CGPoint(x: 700, y: 500)) }
    _ = p.tick(now: w0)
    #expect(p.target == nil)
}

@Test func cursorOnTheNextScreenLeadsThroughItsDoor() {
    let b = CGRect(x: 0, y: 0, width: 1500, height: 0)
    let p = planner(.bottomEdge, b, start: CGPoint(x: 700, y: 0), seed: 3)
    p.lureChance = 1
    let door = Exit(edge: .right, span: 0...0)
    p.exits = [door]
    p.lure = { .door(door) }
    _ = p.tick(now: w0)
    #expect(p.target == CGPoint(x: 1500, y: 0))
    #expect(p.exiting == door)
}

@Test func withoutALureLegsStayRandom() {
    let b = CGRect(x: 0, y: 0, width: 1500, height: 900)
    let p = planner(.wander, b, start: CGPoint(x: 100, y: 100), seed: 3)
    p.lureChance = 1
    _ = p.tick(now: w0)
    #expect(p.target != nil)
}

@Test func speedFactorSlowsTheWalk() {
    let p = planner()
    p.speedFactor = 0.5
    #expect(p.tick(now: w0).isMoving)
    let s = p.tick(now: at(1))
    #expect(abs(abs(s.position.x - 5000) - 20) < 0.001)
    #expect(p.currentSpeed == 20)
}
