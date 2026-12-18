import Foundation
import Testing
@testable import KotobaCore

private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}
private let day0 = Date(timeIntervalSince1970: 20 * 86400 + 8 * 3600) // 08:00 UTC
private func at(_ s: TimeInterval) -> Date { day0.addingTimeInterval(s) }

@Test func newWordEntersBoxOneAndIsDueInTenMinutes() {
    var b = ReviewBook()
    b.shown("a", now: at(0), calendar: utc)
    #expect(b.card("a") == ReviewCard(box: 1, due: at(600)))
    #expect(!b.isDue("a", now: at(599)))
    #expect(b.isDue("a", now: at(600)))
}

@Test func rightAnswersClimbTheBoxesWrongOnesFallBack() {
    var b = ReviewBook()
    b.shown("a", now: at(0), calendar: utc)
    b.answered("a", correct: true, now: at(700))
    #expect(b.card("a") == ReviewCard(box: 2, due: at(700 + 3600)))
    b.answered("a", correct: true, now: at(5000))
    #expect(b.card("a")?.box == 3)
    for _ in 0..<5 { b.answered("a", correct: true, now: at(9000)) }
    #expect(b.card("a") == ReviewCard(box: 5, due: at(9000 + 7 * 86400)))   // capped
    b.answered("a", correct: false, now: at(10_000))
    #expect(b.card("a") == ReviewCard(box: 1, due: at(10_000 + 180)))
}

@Test func askedBeforeEverShownStillGetsACard() {
    var b = ReviewBook()
    b.answered("x", correct: true, now: at(0))
    #expect(b.card("x")?.box == 1)
}

@Test func showingADueWordSnoozesItWithoutChangingItsBox() {
    var b = ReviewBook()
    b.shown("a", now: at(0), calendar: utc)
    b.answered("a", correct: true, now: at(0))          // box 2, due +1h
    b.shown("a", now: at(100), calendar: utc)            // not due: unchanged
    #expect(b.card("a") == ReviewCard(box: 2, due: at(3600)))
    b.shown("a", now: at(4000), calendar: utc)           // due: snoozed
    #expect(b.card("a") == ReviewCard(box: 2, due: at(4000 + 600)))
}

@Test func newWordsAreCountedPerDay() {
    var b = ReviewBook()
    b.shown("a", now: at(0), calendar: utc)
    b.shown("b", now: at(10), calendar: utc)
    b.shown("a", now: at(20), calendar: utc)             // not new
    #expect(b.newLeft(limit: 5, now: at(30), calendar: utc) == 3)
    #expect(b.newLeft(limit: 5, now: at(86400), calendar: utc) == 5)   // next day
    b.shown("c", now: at(86400), calendar: utc)
    #expect(b.newLeft(limit: 5, now: at(86400), calendar: utc) == 4)
}

@Test func pickPrefersTheMostOverdueWord() {
    var b = ReviewBook()
    b.shown("a", now: at(0), calendar: utc)
    b.shown("b", now: at(100), calendar: utc)
    b.shown("c", now: at(5000), calendar: utc)
    // a due at 600, b at 700, c at 5600; at 1000 a and b are due.
    #expect(b.pick(from: ["c", "b", "a", "new"], now: at(1000)) == "a")
    #expect(b.pick(from: ["c", "b", "new"], now: at(1000)) == "b")
}

@Test func pickLeavesTheChoiceToTheDealerWhenNothingIsDue() {
    var b = ReviewBook()
    b.shown("a", now: at(0), calendar: utc)
    b.shown("b", now: at(50), calendar: utc)
    #expect(b.pick(from: ["a", "b", "new"], now: at(60)) == nil)
}

@Test func wordsPastTodaysNewLimitAreShownButNotScheduled() {
    var b = ReviewBook()
    b.shown("a", newLimit: 2, now: at(0), calendar: utc)
    b.shown("b", newLimit: 2, now: at(10), calendar: utc)
    b.shown("c", newLimit: 2, now: at(20), calendar: utc)      // extra
    #expect(b.card("c") == nil)
    #expect(b.newLeft(limit: 2, now: at(30), calendar: utc) == 0)
    b.shown("c", newLimit: 2, now: at(86400), calendar: utc)   // next day it counts
    #expect(b.card("c")?.box == 1)
}

@Test func summaryCountsNewLearningLearntAndDue() {
    var b = ReviewBook()
    b.shown("a", now: at(0), calendar: utc)
    b.shown("b", now: at(0), calendar: utc)
    for _ in 0..<4 { b.answered("b", correct: true, now: at(0)) }     // box 5
    let s = b.summary(of: ["a", "b", "c"], now: at(700))
    #expect(s == ReviewBook.Summary(new: 1, learning: 1, learnt: 1, due: 1))
}

@Test func reviewBookRoundTripsThroughJSON() throws {
    var b = ReviewBook()
    b.shown("a", now: at(0), calendar: utc)
    let back = try JSONDecoder().decode(ReviewBook.self, from: JSONEncoder().encode(b))
    #expect(back == b)
}

@Test func aTimedOutQuizKeepsTheBoxAndOnlyPutsTheWordOff() {
    var b = ReviewBook()
    b.shown("a", now: at(0), calendar: utc)
    b.answered("a", correct: true, now: at(0))              // box 2, due at 3600
    b.unanswered("a", now: at(4000))                        // due, nobody answered
    #expect(b.card("a") == ReviewCard(box: 2, due: at(4000 + ReviewBook.snooze)))
    b.unanswered("a", now: at(100))                         // not due yet: stays later
    #expect(b.card("a")?.due == at(4000 + ReviewBook.snooze))
    b.unanswered("never", now: at(0))
    #expect(b.card("never") == nil)
}
