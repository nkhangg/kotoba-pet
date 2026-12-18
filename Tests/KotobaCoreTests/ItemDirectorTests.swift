import CoreGraphics
import Foundation
import Testing
@testable import KotobaCore

private let i0 = Date(timeIntervalSince1970: 9_000_000)

private func pet(_ id: Int, x: CGFloat, fullness: Double = 80, mood: Mood = .normal, screen: Int = 0,
                 free: Bool = true, activity: String? = nil, startedAt: Date? = nil) -> ItemPet {
    ItemPet(id: id, screen: screen, position: CGPoint(x: x, y: 0), isFree: free, isMoving: false,
            fullness: fullness, mood: mood, activity: activity, activityStartedAt: startedAt)
}

private func fullBowl(screen: Int = 0) -> Item {
    var b = Item(kind: .bowl, screen: screen, position: CGPoint(x: 500, y: 0))
    b.fill(FoodCatalog.food(id: "kibble")!)
    return b
}

private func quiet() -> ItemDirector {
    let d = ItemDirector(rng: SeededRNG(seed: 1))
    d.chances = .init(ball: 0, box: 0, bedFromNap: 0, bedFromNapSluggish: 0, drink: 0)
    return d
}

@Test func hungriestCatGoesToTheBowl() {
    let d = quiet()
    let bowl = fullBowl()
    let out = d.update(cats: [pet(0, x: 0, fullness: 40), pet(1, x: 900, fullness: 20), pet(2, x: 450, fullness: 80)],
                       items: [bowl], rollingBalls: [], now: i0)
    #expect(out.keys.sorted() == [1])
    #expect(out[1]?.steps == [.goToItem(.bowl, .walk), .eatFromBowl])
    #expect(d.users[bowl.id] == 1)
    #expect(d.target(of: 1) == bowl.id)
}

@Test func eachBowlFeedsOneHungryCatTheNearestOne() {
    let d = quiet()
    var far = fullBowl(); far.position.x = 1000
    let near = fullBowl()                                  // x 500
    let out = d.update(cats: [pet(0, x: 1100, fullness: 30), pet(1, x: 400, fullness: 10), pet(2, x: 0, fullness: 40)],
                       items: [far, near], rollingBalls: [], now: i0)
    #expect(out.keys.sorted() == [0, 1])                   // two bowls, two hungriest
    #expect(d.target(of: 1) == near.id)
    #expect(d.target(of: 0) == far.id)
}

@Test func waterBowlsAreForDrinkingNotForHunger() {
    let d = quiet()
    var water = Item(kind: .bowl, position: CGPoint(x: 100, y: 0))
    water.fill(FoodCatalog.water)
    #expect(d.update(cats: [pet(0, x: 0, fullness: 10)], items: [water], rollingBalls: [], now: i0).isEmpty)
    d.chances.drink = 1
    let out = d.update(cats: [pet(1, x: 0, fullness: 90)], items: [water], rollingBalls: [], now: i0)
    #expect(out[1]?.steps == [.goToItem(.bowl, .walk), .eatFromBowl])
    #expect(d.target(of: 1) == water.id)
}

@Test func severalBallsAndBoxesAreUsedAtOnce() {
    let d = quiet()
    d.chances.ball = 1
    d.chances.box = 1
    let items = [Item(kind: .ball, position: .zero), Item(kind: .ball, position: CGPoint(x: 200, y: 0)),
                 Item(kind: .box, position: .zero), Item(kind: .box, position: CGPoint(x: 300, y: 0))]
    let out = d.update(cats: (0..<4).map { pet($0, x: CGFloat($0) * 50) }, items: items, rollingBalls: [], now: i0)
    #expect(out.count == 4)
    #expect(Set(out.keys.compactMap { d.target(of: $0) }) == Set(items.map(\.id)))
}

@Test func hungerWakesADozingCatForTheBowlButNothingElse() {
    let d = ItemDirector(rng: SeededRNG(seed: 1))
    d.chances = .init(ball: 1, box: 1, bedFromNap: 1, bedFromNapSluggish: 1, drink: 0)
    var hungry = pet(0, x: 0, fullness: 20, free: false); hungry.isDozing = true
    var full = pet(1, x: 10, fullness: 90, free: false); full.isDozing = true
    let out = d.update(cats: [hungry, full], items: [fullBowl(), Item(kind: .ball, position: .zero),
                                                     Item(kind: .box, position: .zero)],
                       rollingBalls: [], now: i0)
    #expect(out.keys.sorted() == [0])
    #expect(out[0]?.steps == [.goToItem(.bowl, .walk), .eatFromBowl])
}

@Test func emptyBowlDrawsNoOne() {
    let d = quiet()
    let out = d.update(cats: [pet(0, x: 0, fullness: 10)], items: [Item(kind: .bowl, position: .zero)],
                       rollingBalls: [], now: i0)
    #expect(out.isEmpty)
}

@Test func oneCatPerItemUntilReleased() {
    let d = quiet()
    let bowl = fullBowl()
    _ = d.update(cats: [pet(0, x: 0, fullness: 10)], items: [bowl], rollingBalls: [], now: i0)
    let second = d.update(cats: [pet(1, x: 0, fullness: 10)], items: [bowl], rollingBalls: [], now: i0)
    #expect(second.isEmpty)
    d.release(cat: 0)
    let third = d.update(cats: [pet(1, x: 0, fullness: 10)], items: [bowl], rollingBalls: [], now: i0)
    #expect(third[1] != nil)
}

@Test func catsOnAnotherScreenOrBusyAreIgnored() {
    let d = quiet()
    let out = d.update(cats: [pet(0, x: 0, fullness: 10, screen: 1), pet(1, x: 0, fullness: 10, free: false)],
                       items: [fullBowl(screen: 0)], rollingBalls: [], now: i0)
    #expect(out.isEmpty)
}

@Test func sluggishCatsNeverPlayBall() {
    let d = quiet()
    d.chances.ball = 1
    let ball = Item(kind: .ball, position: CGPoint(x: 300, y: 0))
    #expect(d.update(cats: [pet(0, x: 0, mood: .sluggish)], items: [ball], rollingBalls: [], now: i0).isEmpty)
    let out = d.update(cats: [pet(1, x: 0, mood: .happy)], items: [ball], rollingBalls: [], now: i0)
    #expect(out[1]?.steps.first == .goToItem(.ball, .walk))
    #expect(out[1]?.steps.contains(.kickBall) == true)
}

@Test func noBallPlayWhileItRolls() {
    let d = quiet()
    d.chances.ball = 1
    let ball = Item(kind: .ball, position: CGPoint(x: 300, y: 0))
    #expect(d.update(cats: [pet(0, x: 0)], items: [ball], rollingBalls: [ball.id], now: i0).isEmpty)
}

@Test func thrownBallIsChasedByTheTwoNearest() {
    let d = quiet()
    let ball = Item(kind: .ball, position: CGPoint(x: 300, y: 0))
    d.ballThrown(ball.id)
    let out = d.update(cats: [pet(0, x: 0), pet(1, x: 280), pet(2, x: 350), pet(3, x: 290, mood: .sluggish)],
                       items: [ball], rollingBalls: [ball.id], now: i0)
    #expect(Set(out.keys) == [1, 2])
    #expect(out[1]?.steps.contains(.kickBall) == true)   // nearest kicks
    #expect(out[2]?.steps.contains(.kickBall) == false)  // the other only runs after it
    #expect(d.users[ball.id] == 1)
    #expect(d.target(of: 2) == ball.id)
}

@Test func napperMovesToTheBed() {
    let d = quiet()
    d.chances.bedFromNap = 1
    let bed = Item(kind: .bed, position: CGPoint(x: 600, y: 0))
    let out = d.update(cats: [pet(0, x: 0, activity: "nap", startedAt: i0)], items: [bed], rollingBalls: [],
                       now: i0.addingTimeInterval(0.5))
    let steps = out[0]?.steps ?? []
    #expect(steps.first == .goToItem(.bed, .walk))
    #expect(steps.dropFirst().first == .onBed(BedStep(.lieDown, BedRoutine.lieDownSeconds)))
    guard case .onBed(let last)? = steps.last, last.pose == .yawn else { Issue.record("no bed routine"); return }
    // The same nap is not sent twice.
    d.release(cat: 0)
    #expect(d.update(cats: [pet(0, x: 0, activity: "nap", startedAt: i0)], items: [bed], rollingBalls: [],
                     now: i0.addingTimeInterval(1)).isEmpty)
}

@Test func calmCatSometimesSitsInTheBox() {
    let d = quiet()
    d.chances.box = 1
    let box = Item(kind: .box, position: CGPoint(x: 600, y: 0))
    let out = d.update(cats: [pet(0, x: 0)], items: [box], rollingBalls: [], now: i0)
    guard case .sitInBox(let s)? = out[0]?.steps.last else { Issue.record("no box script"); return }
    #expect(ItemDirector.boxSeconds.contains(s))
}

@Test func hungryCatsEatFromAFeederToo() {
    let d = quiet()
    var feeder = Item(kind: .feeder, position: CGPoint(x: 100, y: 0))
    feeder.feederFood = "kibble"
    feeder.fill(FoodCatalog.food(id: "kibble")!)
    let out = d.update(cats: [pet(0, x: 0, fullness: 20)], items: [feeder], rollingBalls: [], now: i0)
    #expect(out[0]?.steps == [.goToItem(.feeder, .walk), .eatFromBowl])
    #expect(d.target(of: 0) == feeder.id)
}

@Test func catsDrinkFromAFountainButHungerIgnoresIt() {
    let d = quiet()
    let fountain = Item(kind: .fountain, position: CGPoint(x: 100, y: 0))
    #expect(d.update(cats: [pet(0, x: 0, fullness: 10)], items: [fountain], rollingBalls: [], now: i0).isEmpty)
    d.chances.drink = 1
    let out = d.update(cats: [pet(1, x: 0)], items: [fountain], rollingBalls: [], now: i0)
    #expect(out[1]?.steps == [.goToItem(.fountain, .walk), .eatFromBowl])
}
