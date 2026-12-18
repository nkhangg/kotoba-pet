import Foundation
import Testing
@testable import KotobaCore

private struct Seq: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; return state }
}

@Test func aBedRestLiesDownSettlesSleepsAndWakesWithAYawn() {
    for seed in 0..<200 {
        var rng = Seq(state: UInt64(seed))
        let steps = BedRoutine.plan(sluggish: seed % 2 == 0, using: &rng)
        let poses = steps.map(\.pose)
        #expect(poses.first == .lieDown)
        #expect(poses.last == .yawn)
        let awake = poses.dropFirst().prefix { BedPose.settling.contains($0) }
        #expect((1...2).contains(awake.count))
        let asleep = poses.dropFirst(1 + awake.count).dropLast()
        #expect((1...2).contains(asleep.count))
        #expect(asleep.allSatisfy(BedPose.sleeping.contains))
        #expect(Set(asleep).count == asleep.count)       // turns over: a second pose is a new one
        #expect(Set(awake).count == awake.count)
        #expect(steps.allSatisfy { $0.seconds > 0 })
    }
}

@Test func sluggishCatsSleepLonger() {
    func sleepTime(_ sluggish: Bool) -> TimeInterval {
        (0..<100).reduce(0) { sum, seed in
            var rng = Seq(state: UInt64(seed))
            return sum + BedRoutine.plan(sluggish: sluggish, using: &rng)
                .filter { BedPose.sleeping.contains($0.pose) }.map(\.seconds).reduce(0, +)
        }
    }
    #expect(sleepTime(true) > sleepTime(false))
}

@Test func everyBedPoseHasAClipForBothSides() {
    for pose in [BedPose.lieDown, .loaf, .groom, .yawn] + BedPose.sleeping {
        let l = SpriteAnimator.bed(pose, .left), r = SpriteAnimator.bed(pose, .right)
        #expect(l.frames >= 1 && r.frames >= 1)
        #expect(l.row < 66 && r.row < 66)
    }
    #expect(SpriteAnimator.bed(.curl, .left).row != SpriteAnimator.bed(.curl, .right).row)
}
