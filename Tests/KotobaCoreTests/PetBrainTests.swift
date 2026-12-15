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

@Test func quizzingHoldsUntilTurnedOff() {
    let b = PetBrain(now: base)
    b.setQuizzing(true, now: at(1))
    #expect(b.state == .quizzing)
    b.wordChanged(now: at(2))
    #expect(b.state == .quizzing)
    b.tick(now: at(700)) // never falls asleep mid-quiz
    #expect(b.state == .quizzing)
    b.setQuizzing(false, now: at(701))
    #expect(b.state == .sleepy)
}

@Test func quizzingBeatsCelebrate() {
    let b = PetBrain(now: base)
    b.setCelebrating(true, now: at(1))
    b.setQuizzing(true, now: at(2))
    #expect(b.state == .quizzing)
}

@Test func eatingLastsTwoSecondsAndWakes() {
    let b = PetBrain(now: base)
    b.tick(now: at(700))
    #expect(b.state == .sleepy)
    b.ate(treat: true, now: at(701))
    #expect(b.state == .eating(treat: true))
    b.tick(now: at(703.1))
    #expect(b.state == .idle)
}

@Test func refusingIsShort() {
    let b = PetBrain(now: base)
    b.setQuizzing(true, now: at(1))
    b.refused(now: at(2))
    #expect(b.state == .refusing)
    b.tick(now: at(3.3))
    #expect(b.state == .quizzing)
}

@Test func restingCatSleepsButStillReactsToTheUser() {
    let t0 = Date(timeIntervalSince1970: 0)
    let b = PetBrain(now: t0, pick: { _ in 0 })
    b.setResting(true, now: t0)
    #expect(b.state == .sleepy)
    b.wordChanged(now: t0.addingTimeInterval(1))
    #expect(b.state == .sleepy)               // a new word doesn't wake it
    b.speakingStarted(now: t0.addingTimeInterval(2))
    #expect(b.state == .sleepy)
    b.speakingEnded(now: t0.addingTimeInterval(2))
    b.stroked(now: t0.addingTimeInterval(3))
    #expect(b.state == .loved)                // petting still works…
    b.tick(now: t0.addingTimeInterval(3 + PetBrain.lovedSeconds + 0.1))
    #expect(b.state == .sleepy)               // …then back to sleep
    b.setResting(false, now: t0.addingTimeInterval(10))
    #expect(b.state == .idle)                 // just interacted: awake
}

@Test func pokingOverAndOverMakesTheCatAngryThenGrumpy() {
    let b = PetBrain(now: base, pick: { _ in 0 })
    for i in 0..<3 { #expect(!b.poked(now: at(Double(i)))) }
    #expect(b.state == .poked(PetBrain.phrases[0]))
    #expect(b.poked(now: at(3)))                       // 4th poke within 4 s
    #expect(b.state == .angry)
    b.tick(now: at(3 + PetBrain.angrySeconds + 0.1))
    #expect(b.state == .idle)
    #expect(b.isGrumpy(at(10)))
    #expect(!b.stroked(now: at(10)))                   // won't be petted while cross
    #expect(b.state == .refusing)
    #expect(b.poked(now: at(12)))                      // any poke while cross: angry again
    #expect(!b.isGrumpy(at(12 + PetBrain.grumpySeconds)))
    #expect(b.stroked(now: at(12 + PetBrain.grumpySeconds + 1)))
    #expect(b.state == .loved)
}

@Test func slowPokesNeverMakeItAngry() {
    let b = PetBrain(now: base, pick: { _ in 0 })
    for i in 0..<10 { #expect(!b.poked(now: at(Double(i) * 2))) }   // 2 s apart: ≤ 2 in any 4 s
}
