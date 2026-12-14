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
