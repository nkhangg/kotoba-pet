import CoreGraphics
import Foundation
import Testing
@testable import KotobaCore

private let kibble = FoodCatalog.food(id: "kibble")!
private let fish = FoodCatalog.food(id: "fish")!

@Test func bowlFillsUpToFivePortionsOfOneFood() {
    var bowl = Item(kind: .bowl, position: .zero)
    for _ in 0..<5 { #expect(bowl.fill(kibble) == .filled) }
    #expect(bowl.portions == 5)
    #expect(bowl.fill(kibble) == .full)
}

@Test func bowlRefusesAnotherFoodUntilEmpty() {
    var bowl = Item(kind: .bowl, position: .zero)
    bowl.fill(kibble)
    #expect(bowl.fill(fish) == .otherFood)
    #expect(bowl.takePortion() == kibble)
    #expect(bowl.bowl == nil)
    #expect(bowl.takePortion() == nil)
    #expect(bowl.fill(fish) == .filled)
}

@Test func onlyBowlsTakeFood() {
    var ball = Item(kind: .ball, position: .zero)
    #expect(ball.fill(kibble) == .full)
    #expect(ball.portions == 0)
}

@Test func itemsRoundTripThroughTheStore() {
    let url = makeTempDir().appendingPathComponent("pet-life.json")
    var bowl = Item(kind: .bowl, screen: 1, position: CGPoint(x: 120, y: 0))
    bowl.fill(fish)
    PetLifeStore(fileURL: url).setItems([bowl, Item(kind: .ball, position: CGPoint(x: 5, y: 6))])
    let items = PetLifeStore(fileURL: url).items
    #expect(items.count == 2)
    #expect(items[0] == bowl)
    #expect(items[1].position == CGPoint(x: 5, y: 6))
}

@Test func oldLifeFileWithoutItemsStillLoads() throws {
    let dir = makeTempDir()
    let url = dir.appendingPathComponent("pet-life.json")
    try #"{"inventory": {"kibble": 3}, "cats": {}}"#.write(to: url, atomically: true, encoding: .utf8)
    let s = PetLifeStore(fileURL: url)
    #expect(s.count("kibble") == 3)
    #expect(s.items.isEmpty)
}
