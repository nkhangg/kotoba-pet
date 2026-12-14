import Testing
@testable import KotobaCore

@Test func catalogWeightsSumToHundred() {
    #expect(FoodCatalog.totalWeight == 100)
    #expect(FoodCatalog.all.map(\.id) == ["kibble", "fish", "soup"])
}

@Test func rollFollowsWeights() {
    #expect(FoodCatalog.roll(pick: { _ in 0 }).id == "kibble")
    #expect(FoodCatalog.roll(pick: { _ in 79 }).id == "kibble")
    #expect(FoodCatalog.roll(pick: { _ in 80 }).id == "fish")
    #expect(FoodCatalog.roll(pick: { _ in 96 }).id == "fish")
    #expect(FoodCatalog.roll(pick: { _ in 97 }).id == "soup")
    #expect(FoodCatalog.roll(pick: { _ in 99 }).id == "soup")
}

@Test func rollAsksForTotalWeight() {
    var asked = 0
    _ = FoodCatalog.roll(pick: { asked = $0; return 0 })
    #expect(asked == 100)
}

@Test func lookUpFoodById() {
    #expect(FoodCatalog.food(id: "fish")?.fullness == 30)
    #expect(FoodCatalog.food(id: "soup")?.isTreat == true)
    #expect(FoodCatalog.food(id: "nope") == nil)
}
