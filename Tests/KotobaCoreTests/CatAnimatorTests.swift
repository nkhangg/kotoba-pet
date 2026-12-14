import Testing
@testable import KotobaCore

@Test func walkingUsesDirectionalRows() {
    #expect(CatAnimator.clip(for: .idle, isWalking: true, facing: .right) == CatAnimator.walkRight)
    #expect(CatAnimator.clip(for: .excited, isWalking: true, facing: .left) == CatAnimator.walkLeft)
    #expect(CatAnimator.walkLeft.row == 4 && CatAnimator.walkRight.row == 5) // the pack labels these the other way round
}

@Test func statesPickSheetRows() {
    #expect(CatAnimator.clip(for: .idle, isWalking: false, facing: .right).row == 19)
    #expect(CatAnimator.clip(for: .talking, isWalking: true, facing: .right).row == 14) // talking stops the walk cycle
    #expect(CatAnimator.clip(for: .happy, isWalking: false, facing: .right).row == 12)
    #expect(CatAnimator.clip(for: .poked("hi"), isWalking: false, facing: .right).row == 36)
    #expect(CatAnimator.clip(for: .sleepy, isWalking: false, facing: .right).row == 44)
    #expect(CatAnimator.clip(for: .celebrate, isWalking: false, facing: .right).row == 65)
}

@Test func loopingClipWrapsAndPauses() {
    let clip = CatClip(row: 0, frames: 3, fps: 10, pauseFrames: 2, loops: true)
    #expect(CatAnimator.frameIndex(clip, elapsed: 0) == 0)
    #expect(CatAnimator.frameIndex(clip, elapsed: 0.25) == 2)
    #expect(CatAnimator.frameIndex(clip, elapsed: 0.35) == 0) // pause holds frame 0
    #expect(CatAnimator.frameIndex(clip, elapsed: 0.45) == 0)
    #expect(CatAnimator.frameIndex(clip, elapsed: 0.55) == 0) // next cycle
    #expect(CatAnimator.frameIndex(clip, elapsed: 0.65) == 1)
    #expect(CatAnimator.frameIndex(clip, elapsed: -1) == 0)
}

@Test func oneShotClipHoldsLastFrame() {
    let clip = CatClip(row: 0, frames: 4, fps: 10, pauseFrames: 0, loops: false)
    #expect(CatAnimator.frameIndex(clip, elapsed: 0.35) == 3)
    #expect(CatAnimator.frameIndex(clip, elapsed: 9) == 3)
}

@Test func excitedHopRisesAndLands() {
    #expect(PetAnimator.hopOffset(for: .excited, elapsed: 0, t: 0) == 0)
    #expect(abs(PetAnimator.hopOffset(for: .excited, elapsed: 0.3, t: 0) + 8) < 0.001)
    #expect(PetAnimator.hopOffset(for: .excited, elapsed: 0.7, t: 0) == 0)
    #expect(PetAnimator.hopOffset(for: .idle, elapsed: 0.3, t: 0) == 0)
}

@Test func breedsHaveResourceNames() {
    #expect(CatBreed.allCases.map(\.resourceName) == ["cat-orange", "cat-black", "cat-white"])
}
