import Foundation
import Testing
@testable import KotobaCore

private let n0 = Date(timeIntervalSince1970: 1_000_000)
private func h(_ hours: Double) -> Date { n0.addingTimeInterval(hours * 3600) }
private let kibble = FoodCatalog.food(id: "kibble")!
private let soup = FoodCatalog.food(id: "soup")!

@Test func newCatStartsAtSixty() {
    #expect(PetNeeds(at: n0).fullness(at: n0) == 60)
}

@Test func dropsFivePerHourAndStopsAtZero() {
    let n = PetNeeds(fullness: 60, at: n0)
    #expect(n.fullness(at: h(2)) == 50)
    #expect(n.fullness(at: h(100)) == 0)
    #expect(n.fullness(at: h(-1)) == 60) // clock went backwards: no change
}

@Test func feedingAddsFromCurrentValueAndClamps() {
    var n = PetNeeds(fullness: 50, at: n0)
    #expect(n.feed(kibble, now: h(2)) == .ate) // 40 + 15
    #expect(n.fullness(at: h(2)) == 55)
    #expect(n.feed(soup, now: h(2)) == .ate)
    #expect(n.fullness(at: h(2)) == 100)
}

@Test func fullCatRefusesAndNothingChanges() {
    var n = PetNeeds(fullness: 99.5, at: n0)
    #expect(n.feed(kibble, now: n0) == .full)
    #expect(n.fullness(at: n0) == 99.5)
}

@Test func initClampsToRange() {
    #expect(PetNeeds(fullness: 150, at: n0).fullness == 100)
    #expect(PetNeeds(fullness: -5, at: n0).fullness == 0)
}

@Test func moodFollowsHappiness() {
    #expect(PetNeeds(fullness: 10, happiness: 70, at: n0).mood(at: n0) == .happy)
    #expect(PetNeeds(fullness: 90, happiness: 69, at: n0).mood(at: n0) == .normal)
    #expect(PetNeeds(fullness: 90, happiness: 30, at: n0).mood(at: n0) == .normal)
    #expect(PetNeeds(fullness: 90, happiness: 29, at: n0).mood(at: n0) == .sluggish)
}

@Test func happinessStartsFull() {
    #expect(PetNeeds(at: n0).happiness(at: n0) == 100)
}

@Test func happinessDropsOnlyWhileHungry() {
    // Fullness 40 → hungry (below 30) after 2 h; 5 h later that is 3 hungry hours = −12.
    let n = PetNeeds(fullness: 40, happiness: 80, at: n0)
    #expect(n.happiness(at: h(2)) == 80)
    #expect(n.happiness(at: h(5)) == 68)
    #expect(!n.isHungry(at: h(1)))
    #expect(n.isHungry(at: h(2.5)))
}

@Test func eventsChangeHappinessAndClamp() {
    var n = PetNeeds(fullness: 60, happiness: 95, at: n0)
    n.apply(.kickedBall, now: n0)
    #expect(n.happiness(at: n0) == 100)
    n.apply(.wrongAnswer, now: n0)
    n.apply(.timedOut, now: n0)
    #expect(n.happiness(at: n0) == 85)
    n.apply(.ate(soup), now: n0)
    #expect(n.happiness(at: n0) == 100)
    var low = PetNeeds(fullness: 60, happiness: 3, at: n0)
    low.apply(.wrongAnswer, now: n0)
    #expect(low.happiness(at: n0) == 0)
}

@Test func eventKeepsFullnessDecay() {
    var n = PetNeeds(fullness: 60, happiness: 50, at: n0)
    n.apply(.petted, now: h(2))
    #expect(n.fullness(at: h(2)) == 50)
    #expect(n.happiness(at: h(2)) == 52)
}

@Test func oldFileWithoutHappinessDecodesFull() throws {
    let json = #"{"fullness": 40, "at": "2026-12-14T08:00:00Z"}"#
    let d = JSONDecoder()
    d.dateDecodingStrategy = .iso8601
    let n = try d.decode(PetNeeds.self, from: Data(json.utf8))
    #expect(n.happiness == 100)
    #expect(n.fullness == 40)
}
