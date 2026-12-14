import Foundation
import Testing
@testable import KotobaCore

private let n0 = Date(timeIntervalSince1970: 1_000_000)
private func h(_ hours: Double) -> Date { n0.addingTimeInterval(hours * 3600) }
private let kibble = FoodCatalog.food(id: "kibble")!
private let soup = FoodCatalog.food(id: "soup")!

@Test func newCatStartsAtSixty() {
    #expect(CatNeeds(at: n0).fullness(at: n0) == 60)
}

@Test func dropsFivePerHourAndStopsAtZero() {
    let n = CatNeeds(fullness: 60, at: n0)
    #expect(n.fullness(at: h(2)) == 50)
    #expect(n.fullness(at: h(100)) == 0)
    #expect(n.fullness(at: h(-1)) == 60) // clock went backwards: no change
}

@Test func moodThresholds() {
    #expect(CatNeeds(fullness: 70, at: n0).mood(at: n0) == .happy)
    #expect(CatNeeds(fullness: 69, at: n0).mood(at: n0) == .normal)
    #expect(CatNeeds(fullness: 30, at: n0).mood(at: n0) == .normal)
    #expect(CatNeeds(fullness: 29, at: n0).mood(at: n0) == .hungry)
}

@Test func feedingAddsFromCurrentValueAndClamps() {
    var n = CatNeeds(fullness: 50, at: n0)
    #expect(n.feed(kibble, now: h(2)) == .ate) // 40 + 15
    #expect(n.fullness(at: h(2)) == 55)
    #expect(n.feed(soup, now: h(2)) == .ate)
    #expect(n.fullness(at: h(2)) == 100)
}

@Test func fullCatRefusesAndNothingChanges() {
    var n = CatNeeds(fullness: 99.5, at: n0)
    #expect(n.feed(kibble, now: n0) == .full)
    #expect(n.fullness(at: n0) == 99.5)
}

@Test func initClampsToRange() {
    #expect(CatNeeds(fullness: 150, at: n0).fullness == 100)
    #expect(CatNeeds(fullness: -5, at: n0).fullness == 0)
}
