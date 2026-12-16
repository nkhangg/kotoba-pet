import Foundation
import Testing
@testable import KotobaCore

private let s0 = Date(timeIntervalSince1970: 2_000_000)

@Test func recordCountsAndRemembersTheFirstDay() {
    let store = PetLifeStore(fileURL: makeTempDir().appendingPathComponent("pet-life.json"))
    store.record(.fed, for: "orange", now: s0)
    store.record(.fed, for: "orange", now: s0.addingTimeInterval(60))
    store.record(.wrong, for: "orange", now: s0.addingTimeInterval(90))
    let st = store.stats(for: "orange")
    #expect(st.count(.fed) == 2)
    #expect(st.count(.wrong) == 1)
    #expect(st.count(.correct) == 0)
    #expect(st.since == s0)
    #expect(store.stats(for: "black") == PetStats())
}

@Test func statsSurviveReload() {
    let url = makeTempDir().appendingPathComponent("pet-life.json")
    PetLifeStore(fileURL: url).record(.kickedBall, for: "cow", now: s0)
    let st = PetLifeStore(fileURL: url).stats(for: "cow")
    #expect(st.count(.kickedBall) == 1)
    #expect(st.since == s0)
}

@Test func firstSeenFallsBackToNeedsDate() {
    // Cats from before stats existed: their needs date is the best "since" there is.
    let store = PetLifeStore(fileURL: makeTempDir().appendingPathComponent("pet-life.json"))
    _ = store.needs(for: "white", now: s0)
    #expect(store.firstSeen("white") == s0)
    #expect(store.firstSeen("nobody") == nil)
}
