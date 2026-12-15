import Foundation
import Testing
@testable import KotobaCore

let t0 = Date(timeIntervalSince1970: 1_000_000)

private func seq(_ n: Int, known: Set<String> = [], start: Int? = nil) -> WordDealer {
    WordDealer(set: makeSet(n), known: known, order: .sequential, startIndex: start)
}

@Test func sequentialStartsAtFirstAndWraps() {
    let r = seq(3)
    var seen = [r.current?.word]
    for _ in 0..<3 { r.next(now: t0); seen.append(r.current?.word) }
    #expect(seen == ["w0", "w1", "w2", "w0"])
}

@Test func sequentialHonoursStartIndex() {
    #expect(seq(3, start: 2).current?.word == "w2")
}

@Test func prevWalksBackAndNextReplaysForward() {
    let r = seq(4)
    r.next(now: t0); r.next(now: t0)              // w2
    r.prev(now: t0); #expect(r.current?.word == "w1")
    r.prev(now: t0); #expect(r.current?.word == "w0")
    r.prev(now: t0); #expect(r.current?.word == "w0") // no history left
    r.next(now: t0); #expect(r.current?.word == "w1")
    r.next(now: t0); #expect(r.current?.word == "w2")
    r.next(now: t0); #expect(r.current?.word == "w3")
}

@Test func randomCycleCoversEveryWordOnce() {
    let r = WordDealer(set: makeSet(6), order: .random, rng: SeededRNG(seed: 42))
    for _ in 0..<5 {
        var cycle: Set<String> = [r.current!.word]
        for _ in 0..<5 { r.next(now: t0); cycle.insert(r.current!.word) }
        #expect(cycle.count == 6)
        r.next(now: t0)
    }
}

@Test func randomNeverRepeatsBackToBack() {
    for seed in UInt64(0)..<20 {
        let r = WordDealer(set: makeSet(4), order: .random, rng: SeededRNG(seed: seed))
        var previous = r.current!.word
        for _ in 0..<40 {
            r.next(now: t0)
            #expect(r.current!.word != previous)
            previous = r.current!.word
        }
    }
}

@Test func randomHonoursStartIndex() {
    let r = WordDealer(set: makeSet(6), order: .random, startIndex: 4, rng: SeededRNG(seed: 1))
    #expect(r.currentIndex == 4)
}

@Test func setOrderKeepsCurrentWord() {
    let r = seq(5)
    r.next(now: t0); r.next(now: t0)
    r.setOrder(.random)
    #expect(r.current?.word == "w2")
    r.setOrder(.sequential)
    #expect(r.current?.word == "w2")
    r.next(now: t0)
    #expect(r.current?.word == "w3")
}

@Test func replaceSetKeepsCurrentWordWhenPresent() {
    let r = seq(3)
    r.next(now: t0) // w1
    let reordered = VocabSet(fileName: "t.json", name: "T", words: [
        VocabWord(word: "w9", meaning: "m9"), VocabWord(word: "w1", meaning: "m1"), VocabWord(word: "w0", meaning: "m0"),
    ])
    r.replaceSet(reordered, now: t0)
    #expect(r.current?.word == "w1")
    #expect(r.currentIndex == 1)

    let without = VocabSet(fileName: "t.json", name: "T", words: [VocabWord(word: "w7", meaning: "m7")])
    r.replaceSet(without, now: t0)
    #expect(r.current?.word == "w7")
}

// MARK: - Known words & countdown

@Test func hideKnownSkipsKnownWords() {
    let r = seq(3, known: ["w1|"])
    var seen = [r.current?.word]
    for _ in 0..<2 { r.next(now: t0); seen.append(r.current?.word) }
    #expect(seen == ["w0", "w2", "w0"])
}

@Test func showsKnownWordsWhenHideKnownOff() {
    let r = WordDealer(set: makeSet(2), known: ["w0|", "w1|"], order: .sequential, hideKnown: false)
    #expect(r.current?.word == "w0")
    #expect(r.currentIsKnown)
}

@Test func markingKnownDoesNotJumpButIsSkippedLater() {
    let r = seq(3)
    #expect(r.toggleKnown() == true)
    #expect(r.current?.word == "w0")
    #expect(r.currentIsKnown)
    var seen: [String?] = []
    for _ in 0..<3 { r.next(now: t0); seen.append(r.current?.word) }
    #expect(seen == ["w1", "w2", "w1"])
    #expect(r.knownCount == 1)
}

@Test func unmarkingKnownRestoresWord() {
    let r = seq(2)
    r.toggleKnown()
    #expect(r.toggleKnown() == false)
    #expect(r.knownCount == 0)
}

@Test func markingLastEligibleWordMeansAllKnown() {
    let r = seq(2)
    r.toggleKnown()       // w0
    r.next(now: t0)       // w1
    r.toggleKnown()
    #expect(r.isAllKnown)
    #expect(r.current == nil)
    r.next(now: t0)
    #expect(r.isAllKnown)

    r.setHideKnown(false)
    #expect(r.current != nil)
}

@Test func resetKnownBringsWordsBack() {
    let r = seq(1)
    r.toggleKnown()
    #expect(r.isAllKnown)
    r.resetKnown()
    #expect(r.current?.word == "w0")
    #expect(r.knownCount == 0)
}

@Test func countdownAdvancesWhenElapsed() {
    let r = seq(3)
    r.start(now: t0)
    #expect(r.remaining(now: t0.addingTimeInterval(10)) == 50)
    #expect(r.tick(now: t0.addingTimeInterval(59)) == false)
    #expect(r.tick(now: t0.addingTimeInterval(60)) == true)
    #expect(r.current?.word == "w1")
    #expect(r.remaining(now: t0.addingTimeInterval(70)) == 50)
}

@Test func manualNextResetsCountdown() {
    let r = seq(3)
    r.start(now: t0)
    r.next(now: t0.addingTimeInterval(30))
    #expect(r.remaining(now: t0.addingTimeInterval(30)) == 60)
}

@Test func pauseFreezesCountdown() {
    let r = seq(3)
    r.start(now: t0)
    r.pause(now: t0.addingTimeInterval(20))
    #expect(r.isPaused)
    #expect(r.remaining(now: t0.addingTimeInterval(500)) == 40)
    #expect(r.tick(now: t0.addingTimeInterval(500)) == false)
    r.resume(now: t0.addingTimeInterval(500))
    #expect(r.remaining(now: t0.addingTimeInterval(510)) == 30)
    #expect(r.tick(now: t0.addingTimeInterval(540)) == true)
}

@Test func setIntervalRestartsCountdown() {
    let r = seq(3)
    r.start(now: t0)
    r.setInterval(120, now: t0.addingTimeInterval(10))
    #expect(r.remaining(now: t0.addingTimeInterval(10)) == 120)
}

private func dealer(_ n: Int, slots: Int, known: Set<String> = []) -> WordDealer {
    WordDealer(set: makeSet(n), known: known, order: .sequential, slotCount: slots)
}

@Test func slotsGetDistinctWords() {
    let d = dealer(5, slots: 3)
    #expect((0..<3).map { d.word($0)?.word } == ["w0", "w1", "w2"])
}

@Test func extraSlotsStayEmptyWhenWordsRunOut() {
    let d = dealer(2, slots: 3)
    #expect(d.word(2) == nil)
}

@Test func deadlinesAreStaggered() {
    let d = dealer(9, slots: 3)
    d.start(now: t0)
    #expect((0..<3).map { d.remaining(slot: $0, now: t0) } == [20, 40, 60])
    #expect(d.tickSlots(now: t0.addingTimeInterval(20)) == [0])
    #expect(d.remaining(slot: 0, now: t0.addingTimeInterval(20)) == 60)
}

@Test func nextSkipsWordsHeldByOtherSlots() {
    let d = dealer(4, slots: 2)            // w0 | w1
    d.next(slot: 0, now: t0); #expect(d.word(0)?.word == "w2")
    d.next(slot: 0, now: t0); #expect(d.word(0)?.word == "w3")
    d.next(slot: 0, now: t0); #expect(d.word(0)?.word == "w0")   // w1 is held by slot 1
}

@Test func prevSkipsWordsHeldByOtherSlots() {
    let d = dealer(4, slots: 2)            // w0 | w1
    d.next(slot: 0, now: t0)               // w2 | w1
    d.next(slot: 1, now: t0)               // w2 | w3
    d.next(slot: 1, now: t0)               // w2 | w0
    d.prev(slot: 0, now: t0)               // w0 is held → stays on w2
    #expect(d.word(0)?.word == "w2")
}

@Test func swapNeedsTenSecondsAndExchangesWords() {
    let d = dealer(5, slots: 2)
    d.start(now: t0)
    #expect(!d.swap(0, 1, now: t0.addingTimeInterval(5)))
    #expect(d.swap(0, 1, now: t0.addingTimeInterval(10)))
    #expect(d.word(0)?.word == "w1" && d.word(1)?.word == "w0")
    #expect(d.remaining(slot: 0, now: t0.addingTimeInterval(10)) == 60)
    #expect(!d.swap(0, 1, now: t0.addingTimeInterval(11)))     // fresh words again
}

@Test func allKnownEmptiesEverySlot() {
    let d = dealer(2, slots: 2)
    d.toggleKnown(slot: 0)
    #expect(d.word(0)?.word == "w0" && d.isKnown(0))           // stays with its badge
    d.toggleKnown(slot: 1)
    #expect(d.isAllKnown && d.word(0) == nil && d.word(1) == nil)
}

@Test func growingSlotCountDealsNewWords() {
    let d = dealer(5, slots: 1)
    d.setSlotCount(3, now: t0)
    #expect(Set((0..<3).compactMap { d.word($0)?.word }).count == 3)
    d.setSlotCount(1, now: t0)
    #expect(d.slotCount == 1 && d.word(0)?.word == "w0")
}

@Test func preferredWordComesBeforeTheOrderButNeverOneAnotherCatHolds() {
    let words = (0..<6).map { VocabWord(word: "w\($0)", meaning: "m\($0)") }
    let d = WordDealer(set: VocabSet(fileName: "s.csv", name: "s", words: words), order: .sequential, slotCount: 2)
    #expect(d.index(0) == 0 && d.index(1) == 1)
    d.preferred = { _ in 4 }
    d.next(slot: 0, now: Date())
    #expect(d.index(0) == 4)
    d.preferred = { _ in 4 }          // held by slot 0: slot 1 falls back to the order
    d.next(slot: 1, now: Date())
    #expect(d.index(1) == 2)
    d.preferred = { excluded in excluded.contains(4) ? nil : 4 }
    d.next(slot: 0, now: Date())      // the word it just had is excluded
    #expect(d.index(0) != 4)
}
