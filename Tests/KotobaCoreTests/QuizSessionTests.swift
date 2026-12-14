import Foundation
import Testing
@testable import KotobaCore

private let q0 = Date(timeIntervalSince1970: 7_000_000)
private func at(_ s: Double) -> Date { q0.addingTimeInterval(s) }
private let quizSet = makeSet(6)
private func session() -> QuizSession {
    // pick 0 → correct answer at index 0
    QuizSession(quiz: QuizMaker.make(for: quizSet.words[2], in: quizSet, pick: { _ in 0 })!, now: q0, timeout: 30)
}

@Test func correctAnswerLocksTheResult() {
    let s = session()
    #expect(s.answer(0, now: at(5)) == .correct)
    #expect(s.phase == .correct)
    #expect(s.resolvedAt == at(5))
    #expect(s.answer(1, now: at(6)) == nil)
    #expect(s.phase == .correct)
}

@Test func wrongAnswerRemembersTheChoice() {
    let s = session()
    #expect(s.answer(2, now: at(1)) == .wrong(chosen: 2))
}

@Test func outOfRangeChoiceIsIgnored() {
    let s = session()
    #expect(s.answer(7, now: at(1)) == nil)
    #expect(s.phase == .asking)
}

@Test func timesOutAfterTheTimeout() {
    let s = session()
    #expect(s.remaining(now: at(10)) == 20)
    s.tick(now: at(29.9))
    #expect(s.phase == .asking)
    s.tick(now: at(30))
    #expect(s.phase == .timedOut)
    #expect(s.resolvedAt == at(30))
    #expect(s.remaining(now: at(31)) == 0)
    #expect(s.answer(0, now: at(31)) == nil)
}

@Test func lateAnswerCountsAsTimeout() {
    let s = session()
    #expect(s.answer(0, now: at(45)) == nil)
    #expect(s.phase == .timedOut)
}

@Test func finishedThreeSecondsAfterTheResult() {
    let s = session()
    s.answer(0, now: at(5))
    #expect(!s.isFinished(now: at(7.9)))
    #expect(s.isFinished(now: at(8)))
    let t = session()
    #expect(!t.isFinished(now: at(32)))
    #expect(t.isFinished(now: at(33)))
}

@Test func deskStartsOnlyWhenTheRollHits() {
    let desk = QuizDesk()
    #expect(!desk.maybeStart(slot: 0, word: quizSet.words[0], in: quizSet, chance: 0.15, timeout: 30,
                             now: q0, roll: 0.15))
    #expect(desk.slot == nil)
    #expect(desk.maybeStart(slot: 0, word: quizSet.words[0], in: quizSet, chance: 0.15, timeout: 30,
                            now: q0, roll: 0.149))
    #expect(desk.slot == 0)
    #expect(desk.session(for: 0) != nil)
    #expect(desk.session(for: 1) == nil)
}

@Test func deskNeverRunsTwoQuizzes() {
    let desk = QuizDesk()
    #expect(desk.maybeStart(slot: 0, word: quizSet.words[0], in: quizSet, chance: 1, timeout: 30, now: q0, roll: 0))
    #expect(!desk.maybeStart(slot: 1, word: quizSet.words[1], in: quizSet, chance: 1, timeout: 30, now: q0, roll: 0))
    #expect(desk.slot == 0)
}

@Test func deskFinishesThenAllowsTheNextQuiz() {
    let desk = QuizDesk()
    desk.maybeStart(slot: 2, word: quizSet.words[0], in: quizSet, chance: 1, timeout: 30, now: q0, roll: 0)
    #expect(desk.finishIfDone(now: at(32)) == nil)
    #expect(desk.finishIfDone(now: at(33)) == 2)
    #expect(desk.slot == nil)
    #expect(desk.maybeStart(slot: 1, word: quizSet.words[1], in: quizSet, chance: 1, timeout: 30, now: at(34), roll: 0))
}

@Test func deskCancelReturnsTheSlot() {
    let desk = QuizDesk()
    #expect(desk.cancel() == nil)
    desk.maybeStart(slot: 3, word: quizSet.words[0], in: quizSet, chance: 1, timeout: 30, now: q0, roll: 0)
    #expect(desk.cancel() == 3)
    #expect(desk.session == nil)
}

@Test func deskSkipsSetsTooSmallToQuiz() {
    let desk = QuizDesk()
    let small = makeSet(3)
    #expect(!desk.maybeStart(slot: 0, word: small.words[0], in: small, chance: 1, timeout: 30, now: q0, roll: 0))
}
