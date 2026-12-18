import CoreGraphics
import Foundation
import Testing
@testable import KotobaCore

@Test func aHangingBallHoldsForAWhileThenMaySnapLoose() throws {
    var ball = Item(kind: .ball, position: .zero)
    ball.hangsFrom = "tree"
    // Never before the minimum, even on the luckiest roll.
    for _ in 1..<Item.tugsBeforeLoose {
        let snapped = ball.tug(roll: 0)
        #expect(!snapped)
    }
    #expect(ball.hangsFrom == "tree")
    let unlucky = ball.tug(roll: 0.99)             // an unlucky roll keeps it
    #expect(!unlucky)
    #expect(ball.tugs == Item.tugsBeforeLoose)
    let lucky = ball.tug(roll: 0)                  // a lucky one snaps it
    #expect(lucky)
    #expect(ball.hangsFrom == nil && ball.tugs == 0)
    let again = ball.tug(roll: 0)                  // a loose ball has nothing to snap
    #expect(!again)
}

@Test func hangingAndTugsSurviveSavingAndOldFilesHaveNone() throws {
    var ball = Item(kind: .ball, position: .zero)
    ball.hangsFrom = "tree"
    _ = ball.tug(roll: 1)
    let back = try JSONDecoder().decode(Item.self, from: JSONEncoder().encode(ball))
    #expect(back.hangsFrom == "tree" && back.tugs == 1)
    let old = try JSONDecoder().decode(Item.self, from: Data(#"{"kind":"ball","screen":0,"position":[1,0]}"#.utf8))
    #expect(old.hangsFrom == nil && old.tugs == 0)
}

private func cat(_ id: Int, x: CGFloat, mood: Mood = .happy) -> ItemPet {
    ItemPet(id: id, screen: 0, position: CGPoint(x: x, y: 0), isFree: true, isMoving: false, fullness: 80,
            mood: mood, activity: nil, activityStartedAt: nil)
}

@Test func catsBatTheHangingBallAndLeaveItAloneOtherwise() {
    let d = ItemDirector(rng: SeededRNG(seed: 5))
    d.chances = .init(ball: 1, box: 0, bedFromNap: 0, bedFromNapSluggish: 0, drink: 0, tree: 0, yarn: 1)
    let tree = Item(kind: .catTree, position: CGPoint(x: 300, y: 0))
    var ball = Item(kind: .ball, position: CGPoint(x: 300, y: 0))
    ball.hangsFrom = tree.id
    // Sluggish cats don't bother; the usual ball play skips a hanging ball.
    #expect(d.update(cats: [cat(0, x: 0, mood: .sluggish)], items: [tree, ball], rollingBalls: [], now: Date()).isEmpty)
    let out = d.update(cats: [cat(1, x: 0)], items: [tree, ball], rollingBalls: [], now: Date())
    guard let steps = out[1]?.steps else { Issue.record("nobody bats"); return }
    #expect(steps.first == .goToItem(.ball, .walk))
    guard case .batYarn(let n) = steps.last else { Issue.record("no batting"); return }
    #expect(ItemDirector.yarnBats.contains(n))
    #expect(d.target(of: 1) == ball.id)
    #expect(d.users[tree.id] == 1)          // nobody climbs the tree meanwhile
    d.release(cat: 1)
    #expect(d.users.isEmpty)
}

@Test func aThrownHangingBallIsNotChased() {
    let d = ItemDirector(rng: SeededRNG(seed: 5))
    d.chances = .init(ball: 0, box: 0, bedFromNap: 0, bedFromNapSluggish: 0, drink: 0, tree: 0, yarn: 0)
    var ball = Item(kind: .ball, position: .zero)
    ball.hangsFrom = "tree"
    d.ballThrown(ball.id)
    #expect(d.update(cats: [cat(0, x: 10)], items: [ball], rollingBalls: [], now: Date()).isEmpty)
}

@Test func theBallOnTheLeftOfThePerchIsBattedFromTheShelf() {
    let d = ItemDirector(rng: SeededRNG(seed: 5))
    d.chances = .init(ball: 0, box: 0, bedFromNap: 0, bedFromNapSluggish: 0, drink: 0, tree: 0, yarn: 1)
    let tree = Item(kind: .catTree, position: CGPoint(x: 300, y: 0))
    var ball = Item(kind: .ball, position: CGPoint(x: 300, y: 0))
    ball.hangsFrom = tree.id
    ball.hangSpot = .perchLeft
    let steps = d.update(cats: [cat(1, x: 0)], items: [tree, ball], rollingBalls: [], now: Date())[1]?.steps ?? []
    #expect(steps.prefix(3) == [.goToItem(.catTree, .walk), .climb(.upToShelf), .face(.left)])
    #expect(steps.last == .climb(.down))
    #expect(steps.contains { if case .batYarn = $0 { return true }; return false })
}

@Test func theHookIsSavedAndOldFilesHangUnderTheShelf() throws {
    var ball = Item(kind: .ball, position: .zero)
    ball.hangsFrom = "tree"
    ball.hangSpot = .perchRight
    #expect(try JSONDecoder().decode(Item.self, from: JSONEncoder().encode(ball)).hangSpot == .perchRight)
    let old = try JSONDecoder().decode(Item.self, from: Data(#"{"kind":"ball","screen":0,"position":[1,0],"hangsFrom":"t"}"#.utf8))
    #expect(old.hangSpot == .underShelf)
}
