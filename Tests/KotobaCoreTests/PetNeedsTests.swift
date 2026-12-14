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

@Test func moodThresholds() {
    #expect(PetNeeds(fullness: 70, at: n0).mood(at: n0) == .happy)
    #expect(PetNeeds(fullness: 69, at: n0).mood(at: n0) == .normal)
    #expect(PetNeeds(fullness: 30, at: n0).mood(at: n0) == .normal)
    #expect(PetNeeds(fullness: 29, at: n0).mood(at: n0) == .hungry)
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
