import Foundation
import Testing
@testable import KotobaCore

private let c0 = Date(timeIntervalSince1970: 4_000_000)
private func at(_ s: TimeInterval) -> Date { c0.addingTimeInterval(s) }
private let calm = Chatter.Context(mood: .normal, hungry: false)

@Test func quietUntilTheFirstGapThenSpeaksForAWhile() {
    let c = Chatter(now: c0, rng: SeededRNG(seed: 3))
    #expect(c.update(now: at(Chatter.gap.lowerBound - 1), context: calm, allowed: true) == nil)
    // Somewhere within the gap range a line appears…
    var spokeAt: TimeInterval?
    for s in stride(from: Chatter.gap.lowerBound, through: Chatter.gap.upperBound + 1, by: 0.5) {
        if c.update(now: at(s), context: calm, allowed: true) != nil { spokeAt = s; break }
    }
    let start = try! #require(spokeAt)
    #expect(Chatter.lines(for: calm).contains(c.line!))
    // …stays for `showSeconds`, then goes.
    #expect(c.update(now: at(start + Chatter.showSeconds - 0.5), context: calm, allowed: true) != nil)
    #expect(c.update(now: at(start + Chatter.showSeconds + 0.5), context: calm, allowed: true) == nil)
}

@Test func hungryAndSadCatsSayHungryOrSadThings() {
    let ctx = Chatter.Context(mood: .sluggish, hungry: true)
    let pool = Chatter.lines(for: ctx)
    #expect(pool.contains { Chatter.hungryLines.contains($0) })
    #expect(pool.contains { Chatter.sadLines.contains($0) })
    #expect(!pool.contains { Chatter.happyLines.contains($0) })
}

@Test func notAllowedPostponesInsteadOfSpeaking() {
    let c = Chatter(now: c0, rng: SeededRNG(seed: 3))
    #expect(c.update(now: at(Chatter.gap.upperBound + 1), context: calm, allowed: false) == nil)
    // Allowed again: it speaks within the short retry, not a whole new gap.
    var spoke = false
    for s in stride(from: Chatter.gap.upperBound + 1, through: Chatter.gap.upperBound + 1 + Chatter.retry.upperBound + 1, by: 0.5)
    where c.update(now: at(s), context: calm, allowed: true) != nil { spoke = true; break }
    #expect(spoke)
}

@Test func eventsSpeakAtOnceAndPushTheNextChatterBack() {
    let c = Chatter(now: c0, rng: SeededRNG(seed: 3))
    c.say(.ate(treat: false), now: at(5))
    #expect(Chatter.eventLines(.ate(treat: false)).contains(c.line!))
    #expect(c.update(now: at(6), context: calm, allowed: true) != nil)
    #expect(c.update(now: at(5 + Chatter.showSeconds + 0.5), context: calm, allowed: true) == nil)
    // No idle chatter right after an event.
    #expect(c.update(now: at(5 + Chatter.gap.lowerBound - 1), context: calm, allowed: true) == nil)
}

@Test func hiddenWhileNotAllowed() {
    let c = Chatter(now: c0, rng: SeededRNG(seed: 3))
    c.say(.loved, now: at(1))
    #expect(c.update(now: at(2), context: calm, allowed: false) == nil)
}
