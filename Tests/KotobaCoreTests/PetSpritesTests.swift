import Testing
@testable import KotobaCore

@Test func everyFrameIs32x32WithKnownColors() {
    for frame in PetFrame.allCases {
        let grid = PetSprites.frames[frame]!
        #expect(grid.count == 32)
        for row in grid {
            #expect(row.count == 32)
            for ch in row { #expect(ch == "." || PetSprites.palette[ch] != nil, "bad char \(ch)") }
        }
    }
}

@Test func framesDifferFromIdle() {
    let idle = PetSprites.frames[.idle]!
    for frame in [PetFrame.blink, .talk, .tailFlick] {
        #expect(PetSprites.frames[frame]! != idle)
    }
}

@Test func animatorPicksFrames() {
    #expect(PetAnimator.frame(for: .idle, t: 1.0) == .idle)
    #expect(PetAnimator.frame(for: .idle, t: 4.05) == .blink)
    #expect(PetAnimator.frame(for: .idle, t: 5.4) == .tailFlick)
    #expect(PetAnimator.frame(for: .talking, t: 0.0) == .talk)
    #expect(PetAnimator.frame(for: .talking, t: 0.16) == .idle)
    #expect(PetAnimator.frame(for: .sleepy, t: 1.0) == .blink)
}

@Test func excitedHopRisesAndLands() {
    #expect(PetAnimator.hopOffset(for: .excited, elapsed: 0, t: 0) == 0)
    #expect(abs(PetAnimator.hopOffset(for: .excited, elapsed: 0.3, t: 0) + 8) < 0.001)
    #expect(PetAnimator.hopOffset(for: .excited, elapsed: 0.7, t: 0) == 0)
    #expect(PetAnimator.hopOffset(for: .idle, elapsed: 0.3, t: 0) == 0)
}

@Test func walkFramesAreDistinct() {
    let walks = [PetFrame.walk1, .walk2, .walk3, .walk4].map { PetSprites.frames[$0]! }
    #expect(Set(walks.map { $0.map { String($0) } }).count == 4)
}

@Test func walkCycleWhileWalking() {
    #expect(PetAnimator.frame(for: .idle, t: 0, isWalking: true) == .walk1)
    #expect(PetAnimator.frame(for: .idle, t: 0.13, isWalking: true) == .walk2)
    #expect(PetAnimator.frame(for: .excited, t: 0.26, isWalking: true) == .walk3)
    #expect(PetAnimator.frame(for: .idle, t: 0.5, isWalking: true) == .walk1)
    #expect(PetAnimator.frame(for: .talking, t: 0, isWalking: true) == .talk)
    #expect(PetAnimator.frame(for: .idle, t: 1.0) == .idle)
}
