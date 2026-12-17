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

@Test func waterFillsTheBowlToTheBrimForFree() {
    var bowl = Item(kind: .bowl, position: .zero)
    #expect(bowl.fill(FoodCatalog.water) == .filled)
    #expect(bowl.portions == Item.bowlCapacity)
    #expect(bowl.hasWater && !bowl.hasFood)
    #expect(bowl.fill(FoodCatalog.water) == .full)
    #expect(bowl.fill(kibble) == .otherFood)
    #expect(bowl.takePortion() == FoodCatalog.water)
    #expect(bowl.fill(FoodCatalog.water) == .filled)          // topped up again
    #expect(bowl.portions == Item.bowlCapacity)
    var food = Item(kind: .bowl, position: .zero)
    food.fill(kibble)
    #expect(food.fill(FoodCatalog.water) == .otherFood)
}

@Test func waterIsNeitherInTheBagListNorDropped() {
    #expect(!FoodCatalog.all.contains(FoodCatalog.water))
    #expect(FoodCatalog.food(id: "water") == FoodCatalog.water)
}

@Test func itemsGetIdsAndOldFilesWithoutIdsStillLoad() throws {
    #expect(Item(kind: .ball, position: .zero).id != Item(kind: .ball, position: .zero).id)
    let old = #"[{"kind":"bowl","screen":0,"position":[1,2],"bowl":{"foodID":"kibble","portions":2}},{"kind":"bowl","screen":0,"position":[3,4]}]"#
    let items = try JSONDecoder().decode([Item].self, from: Data(old.utf8))
    #expect(items.count == 2 && items[0].id != items[1].id)
    #expect(items[0].portions == 2)
    let back = try JSONDecoder().decode([Item].self, from: JSONEncoder().encode(items))
    #expect(back == items)
}

@Test func feederRefillsToTheBrimOnlyOnceEmpty() {
    var feeder = Item(kind: .feeder, position: .zero)
    #expect(feeder.feederWants == 0)                    // no food chosen
    feeder.feederFood = "kibble"
    #expect(feeder.feederWants == Item.bowlCapacity)
    #expect(feeder.fill(kibble) == .filled)               // feeders hold food like bowls
    #expect(feeder.feederWants == 0)                      // still has some
    #expect(feeder.takePortion() == kibble)
    #expect(feeder.feederWants == Item.bowlCapacity)
    #expect(ItemKind.feeder.holdsFood && ItemKind.bowl.holdsFood && !ItemKind.ball.holdsFood)
}

@Test func feederChoiceSurvivesSaving() throws {
    var feeder = Item(kind: .feeder, position: .zero)
    feeder.feederFood = "fish"
    let back = try JSONDecoder().decode(Item.self, from: JSONEncoder().encode(feeder))
    #expect(back == feeder)
}

@Test func itemLinesFillInTheirNumbers() {
    let first = { (_: Int) in 0 }
    #expect(ItemChatter.line(.refilled(food: "Hạt", portions: 5, bagLeft: 12), pick: first).contains("túi còn 12"))
    #expect(ItemChatter.line(.eaten(left: 3, water: false), pick: first) == "Còn 3 phần")
    #expect(ItemChatter.line(.eaten(left: 0, water: false), pick: first) == "")
    #expect(ItemChatter.line(.bagEmpty(food: "Cá khô"), pick: first).contains("cá khô"))
}

@Test func fountainIsAlwaysFullOfWater() {
    var fountain = Item(kind: .fountain, position: .zero)
    #expect(fountain.hasWater && !fountain.hasFood)
    #expect(fountain.portions == Item.bowlCapacity)
    for _ in 0..<20 { #expect(fountain.takePortion() == FoodCatalog.water) }
    #expect(fountain.portions == Item.bowlCapacity)
    #expect(fountain.fill(kibble) == .full)
    #expect(fountain.feederWants == 0)
    #expect(ItemKind.fountain.talks && !ItemKind.fountain.holdsFood && !ItemKind.ball.talks)
}
