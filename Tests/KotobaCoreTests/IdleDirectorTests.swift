import Foundation
import Testing
@testable import KotobaCore

private let d0 = Date(timeIntervalSince1970: 3_000_000)
private func at(_ s: Double) -> Date { d0.addingTimeInterval(s) }

@Test func nothingWhileMoving() {
    let d = IdleDirector(rng: SeededRNG(seed: 1))
    for i in 0..<200 {
        #expect(d.update(now: at(Double(i) * 0.25), resting: false, facing: .right) == nil)
    }
    #expect(!d.holdsWalk)
}

@Test func restingStartsAnActivitySoonAndHoldsUntilDone() {
    let d = IdleDirector(rng: SeededRNG(seed: 2))
    var firstClip: Double?
    var t = 0.0
    while t < 10 {
        if d.update(now: at(t), resting: true, facing: .left) != nil { firstClip = t; break }
        t += 0.25
    }
    let start = try! #require(firstClip)
    #expect(start >= IdleDirector.firstDelay.lowerBound && start <= IdleDirector.firstDelay.upperBound + 0.25)
    #expect(d.holdsWalk)
    // Runs to completion, then returns to the default sit with a gap before the next one.
    var t2 = start
    while d.update(now: at(t2), resting: true, facing: .left) != nil { t2 += 0.25 }
    #expect(!d.holdsWalk)
    #expect(t2 - start <= IdleDirector.maxActivityLength + 0.25)
}

@Test func movingCancelsTheActivity() {
    let d = IdleDirector(rng: SeededRNG(seed: 3))
    var t = 0.0
    while d.update(now: at(t), resting: true, facing: .right) == nil { t += 0.25 }
    #expect(d.update(now: at(t + 0.25), resting: false, facing: .right) == nil)
    #expect(!d.holdsWalk)
}

@Test func manyDifferentActivitiesShowUp() {
    let d = IdleDirector(rng: SeededRNG(seed: 4))
    var names: [String] = []
    var t = 0.0
    while t < 3600 {
        _ = d.update(now: at(t), resting: true, facing: .right)
        if let n = d.currentName, names.last != n { names.append(n) }
        t += 0.25
    }
    #expect(Set(names).count >= 10)
    #expect(zip(names, names.dropFirst()).allSatisfy { $0 != $1 }) // never the same twice in a row
}

@Test func sidewaysActivitiesFaceTheWalkDirection() {
    for facing in [Facing.left, .right] {
        for activity in IdleDirector.catalog(facing: facing) {
            for step in activity.steps where step.clip.row == 39 || step.clip.row == 41 {
                #expect(step.clip.row == (facing == .left ? 39 : 41))
            }
        }
    }
}

@Test func exposesActivityTiming() {
    let d = IdleDirector(rng: SeededRNG(seed: 2))
    var t = 0.0
    while d.update(now: at(t), resting: true, facing: .left) == nil { t += 0.25 }
    #expect(d.currentStart == at(t))
    #expect(d.currentEnd! > at(t))
}

@Test func moodChangesActivityWeights() {
    let all = IdleDirector.catalog(facing: .right)
    func w(_ name: String, _ mood: Mood) -> Int {
        IdleDirector.weight(of: all.first { $0.name == name }!, mood: mood)
    }
    #expect(w("jump", .normal) == 2)
    #expect(w("jump", .happy) == 6)
    #expect(w("jump", .sluggish) == 0)
    #expect(w("nap", .sluggish) == 6)
    #expect(w("lie", .sluggish) == 9)
    #expect(w("lick", .happy) == 4)
    #expect(w("lick", .sluggish) == 4)
}

@Test func sluggishCatNapsMoreAndNeverJumps() {
    let d = IdleDirector(rng: SeededRNG(seed: 9))
    d.mood = .sluggish
    var names: [String] = []
    var t = 0.0
    while t < 3600 {
        _ = d.update(now: at(t), resting: true, facing: .right)
        if let n = d.currentName, names.last != n { names.append(n) }
        t += 0.25
    }
    #expect(!names.contains("jump"))
    #expect(!names.contains("hindLegs"))
    #expect(names.filter { $0 == "nap" || $0 == "lie" }.count * 4 >= names.count) // ≥ 25 %
}
