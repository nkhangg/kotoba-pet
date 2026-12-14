import Testing
@testable import KotobaCore

@Test func statesPickSheetRows() {
    func row(_ s: PetState, walking: Bool = false) -> Int {
        SpriteAnimator.clip(for: s, motion: walking ? PetMotion(gait: .walk, heading: .right) : nil,
                         facing: .right, activity: nil).row
    }
    #expect(row(.idle) == 19)
    #expect(row(.excited, walking: true) == 5)
    #expect(row(.talking, walking: true) == 14) // talking stops the walk cycle
    #expect(row(.happy) == 12)
    #expect(row(.poked("hi")) == 36)
    #expect(row(.celebrate) == 65)
}

@Test func loopingClipWrapsAndPauses() {
    let clip = SpriteClip(row: 0, frames: 3, fps: 10, pauseFrames: 2, loops: true)
    #expect(SpriteAnimator.frameIndex(clip, elapsed: 0) == 0)
    #expect(SpriteAnimator.frameIndex(clip, elapsed: 0.25) == 2)
    #expect(SpriteAnimator.frameIndex(clip, elapsed: 0.35) == 0) // pause holds frame 0
    #expect(SpriteAnimator.frameIndex(clip, elapsed: 0.45) == 0)
    #expect(SpriteAnimator.frameIndex(clip, elapsed: 0.55) == 0) // next cycle
    #expect(SpriteAnimator.frameIndex(clip, elapsed: 0.65) == 1)
    #expect(SpriteAnimator.frameIndex(clip, elapsed: -1) == 0)
}

@Test func oneShotClipHoldsLastFrame() {
    let clip = SpriteClip(row: 0, frames: 4, fps: 10, pauseFrames: 0, loops: false)
    #expect(SpriteAnimator.frameIndex(clip, elapsed: 0.35) == 3)
    #expect(SpriteAnimator.frameIndex(clip, elapsed: 9) == 3)
}

@Test func excitedHopRisesAndLands() {
    #expect(PetAnimator.hopOffset(for: .excited, elapsed: 0, t: 0) == 0)
    #expect(abs(PetAnimator.hopOffset(for: .excited, elapsed: 0.3, t: 0) + 8) < 0.001)
    #expect(PetAnimator.hopOffset(for: .excited, elapsed: 0.7, t: 0) == 0)
    #expect(PetAnimator.hopOffset(for: .idle, elapsed: 0.3, t: 0) == 0)
}

@Test func motionPicksGaitAndHeadingRows() {
    func row(_ g: Gait, _ h: Heading) -> Int {
        SpriteAnimator.clip(for: .idle, motion: PetMotion(gait: g, heading: h), facing: .right, activity: nil).row
    }
    #expect(row(.walk, .left) == 4 && row(.walk, .right) == 5)
    #expect(row(.walk, .down) == 2 && row(.walk, .up) == 3)
    #expect(row(.run, .right) == 10 && row(.run, .left) == 11)
    #expect(row(.run, .down) == 8 && row(.run, .up) == 9)
}

@Test func headingFollowsDominantAxis() {
    #expect(Heading(dx: 10, dy: 3) == .right)
    #expect(Heading(dx: -10, dy: 3) == .left)
    #expect(Heading(dx: 2, dy: 30) == .up)   // screen y grows upward
    #expect(Heading(dx: 2, dy: -30) == .down)
}

@Test func activityShowsOnlyWhenIdleAndStill() {
    let lick = SpriteAnimator.lickPaw
    #expect(SpriteAnimator.clip(for: .idle, motion: nil, facing: .left, activity: lick) == lick)
    #expect(SpriteAnimator.clip(for: .talking, motion: nil, facing: .left, activity: lick) == SpriteAnimator.meow)
    #expect(SpriteAnimator.clip(for: .idle, motion: PetMotion(gait: .walk, heading: .left), facing: .left,
                             activity: lick).row == 4)
    #expect(SpriteAnimator.clip(for: .idle, motion: nil, facing: .left, activity: nil) == SpriteAnimator.idle)
}

@Test func sleepyFacesTheWayItWalked() {
    #expect(SpriteAnimator.clip(for: .sleepy, motion: nil, facing: .left, activity: nil).row == 44)
    #expect(SpriteAnimator.clip(for: .sleepy, motion: nil, facing: .right, activity: nil).row == 45)
}

@Test func verticalWalksSitLowerInTheirFrames() {
    #expect(SpriteAnimator.idle.baseline == 48)
    #expect(SpriteAnimator.walkDown.baseline == 55 && SpriteAnimator.walkUp.baseline == 53)
    #expect(SpriteAnimator.runDown.baseline == 56 && SpriteAnimator.runUp.baseline == 54)
}

@Test func newStatesPickSheetRows() {
    func row(_ s: PetState, _ f: Facing = .right) -> Int {
        SpriteAnimator.clip(for: s, motion: nil, facing: f, activity: nil).row
    }
    #expect(row(.quizzing) == 19)
    #expect(row(.eating(treat: false), .left) == 58)
    #expect(row(.eating(treat: true), .right) == 59)
    #expect(row(.refusing) == 20)
}

@Test func quizzingCatHopsEveryFourSeconds() {
    func hop(_ e: Double) -> Double { PetAnimator.hopOffset(for: .quizzing, elapsed: e, t: 0) }
    #expect(hop(0.3) < 0)
    #expect(hop(1) == 0)
    #expect(hop(4.3) < 0)
}
