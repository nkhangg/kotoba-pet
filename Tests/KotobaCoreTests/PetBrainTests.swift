import Foundation
import Testing
@testable import KotobaCore

private let base = Date(timeIntervalSince1970: 5_000)
private func at(_ s: TimeInterval) -> Date { base.addingTimeInterval(s) }

@Test func startsIdle() {
    #expect(PetBrain(now: base).state == .idle)
}

@Test func wordChangeHopsThenReturnsToIdle() {
    let b = PetBrain(now: base)
    b.wordChanged(now: at(1))
    #expect(b.state == .excited)
    #expect(b.stateSince == at(1))
    b.tick(now: at(1.7))
    #expect(b.state == .idle)
}

@Test func fallsAsleepAfterTenMinutesWithoutInteraction() {
    let b = PetBrain(now: base)
    b.tick(now: at(599))
    #expect(b.state == .idle)
    b.tick(now: at(600))
    #expect(b.state == .sleepy)
}

@Test func autoRotationDoesNotWakeButInteractionDoes() {
    let b = PetBrain(now: base)
    b.tick(now: at(700))
    b.wordChanged(now: at(701))
    #expect(b.state == .sleepy)
    b.userInteracted(now: at(702))
    #expect(b.state == .idle)
}

@Test func pokeShowsPhraseForTwoSeconds() {
    let b = PetBrain(now: base, pick: { _ in 1 })
    b.poked(now: at(1))
    #expect(b.state == .poked("すごい！"))
    b.tick(now: at(3.1))
    #expect(b.state == .idle)
}

@Test func markedKnownIsHappy() {
    let b = PetBrain(now: base)
    b.markedKnown(now: at(1))
    #expect(b.state == .happy)
    b.tick(now: at(2.3))
    #expect(b.state == .idle)
}

@Test func talkingWhileSpeaking() {
    let b = PetBrain(now: base)
    b.speakingStarted(now: at(1))
    #expect(b.state == .talking)
    b.speakingEnded(now: at(2))
    #expect(b.state == .idle)
}

@Test func celebrateOverridesExceptPoke() {
    let b = PetBrain(now: base, pick: { _ in 0 })
    b.setCelebrating(true, now: at(1))
    #expect(b.state == .celebrate)
    b.wordChanged(now: at(2))
    #expect(b.state == .celebrate)
    b.poked(now: at(3))
    #expect(b.state == .poked("がんばって！"))
    b.tick(now: at(5.1))
    #expect(b.state == .celebrate)
    b.setCelebrating(false, now: at(6))
    #expect(b.state == .idle)
}
