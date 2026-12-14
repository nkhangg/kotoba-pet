import Foundation
import Testing
@testable import KotobaCore

private let l0 = Date(timeIntervalSince1970: 1_000_000)
private let kibble = FoodCatalog.food(id: "kibble")!
private let fish = FoodCatalog.food(id: "fish")!

@Test func freshLifeStoreIsEmpty() {
    let s = PetLifeStore(fileURL: makeTempDir().appendingPathComponent("sub/pet-life.json"))
    #expect(s.count("kibble") == 0)
    #expect(s.data.cats.isEmpty)
}

@Test func addAndTakeRoundTripThroughDisk() {
    let url = makeTempDir().appendingPathComponent("sub/pet-life.json")
    let a = PetLifeStore(fileURL: url)
    a.add(kibble)
    a.add(kibble)
    a.add(fish)
    #expect(a.take(kibble))
    let b = PetLifeStore(fileURL: url)
    #expect(b.count("kibble") == 1)
    #expect(b.count("fish") == 1)
}

@Test func takeFromEmptyBagFails() {
    let s = PetLifeStore(fileURL: makeTempDir().appendingPathComponent("pet-life.json"))
    #expect(!s.take(fish))
    #expect(s.count("fish") == 0)
}

@Test func unknownCatStartsAtSixtyAndIsRemembered() {
    let url = makeTempDir().appendingPathComponent("pet-life.json")
    let a = PetLifeStore(fileURL: url)
    #expect(a.needs(for: "orange", now: l0) == CatNeeds(fullness: 60, at: l0))
    // Asked later: the stored value has been decaying since l0.
    let later = l0.addingTimeInterval(3600)
    #expect(PetLifeStore(fileURL: url).needs(for: "orange", now: later).fullness(at: later) == 55)
}

@Test func setNeedsPersists() {
    let url = makeTempDir().appendingPathComponent("pet-life.json")
    PetLifeStore(fileURL: url).setNeeds(CatNeeds(fullness: 90, at: l0), for: "white")
    #expect(PetLifeStore(fileURL: url).needs(for: "white", now: l0).fullness(at: l0) == 90)
}

@Test func corruptLifeFileIsBackedUp() throws {
    let dir = makeTempDir()
    let url = dir.appendingPathComponent("pet-life.json")
    try "garbage".write(to: url, atomically: true, encoding: .utf8)
    let s = PetLifeStore(fileURL: url, now: Date(timeIntervalSince1970: 1234))
    #expect(s.count("kibble") == 0)
    #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("pet-life.corrupt-1234.json").path))
    #expect(!FileManager.default.fileExists(atPath: url.path))
}
