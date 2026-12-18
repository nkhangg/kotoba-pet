import CoreGraphics
import Foundation
import Testing
@testable import KotobaCore

private struct Seq: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; return state }
}

@Test func aTreeVisitEitherScratchesOrClimbsUpAndBackDown() {
    var scratchOnly = 0, climbs = 0, naps = 0
    for seed in 0..<300 {
        var rng = Seq(state: UInt64(seed))
        let steps = TreeRoutine.plan(using: &rng)
        #expect(steps.first == .goToItem(.catTree, .walk))
        let moves = steps.compactMap { step -> TreeMove? in if case .climb(let m) = step { return m }; return nil }
        if moves.isEmpty {
            scratchOnly += 1
            #expect(steps.count == 2)
            guard case .scratchPost(let s) = steps[1] else { Issue.record("no scratch"); continue }
            #expect(TreeRoutine.scratchSeconds.contains(s))
        } else {
            climbs += 1
            #expect(moves == [.upToShelf, .upToTop, .down])
            #expect(steps.last == .climb(.down))
            // Up top it either sits looking around or naps (ending with a yawn) before jumping down.
            let top = steps.firstIndex(of: .climb(.upToTop))!
            let perch = steps[(top + 1)..<(steps.count - 1)]
            #expect(!perch.isEmpty)
            if perch.contains(where: { if case .onBed = $0 { return true }; return false }) {
                naps += 1
                #expect(perch.last == .onBed(BedStep(.yawn, BedRoutine.yawnSeconds)))
            }
        }
    }
    #expect(scratchOnly > 50 && climbs > 100 && naps > 20)
}

@Test func calmLivelyCatsUseTheTreeButSluggishOnesDoNot() {
    let d = ItemDirector(rng: SeededRNG(seed: 3))
    d.chances = .init(ball: 0, box: 0, bedFromNap: 0, bedFromNapSluggish: 0, drink: 0, tree: 1)
    let tree = Item(kind: .catTree, position: CGPoint(x: 300, y: 0))
    let tired = ItemPet(id: 0, screen: 0, position: .zero, isFree: true, isMoving: false, fullness: 80,
                        mood: .sluggish, activity: nil, activityStartedAt: nil)
    #expect(d.update(cats: [tired], items: [tree], rollingBalls: [], now: Date()).isEmpty)
    let lively = ItemPet(id: 1, screen: 0, position: .zero, isFree: true, isMoving: false, fullness: 80,
                         mood: .happy, activity: nil, activityStartedAt: nil)
    let out = d.update(cats: [tired, lively], items: [tree], rollingBalls: [], now: Date())
    #expect(Set(out.keys) == [1])
    #expect(out[1]?.steps.first == .goToItem(.catTree, .walk))
    #expect(d.users[tree.id] == 1)
}

@Test func theTreeHasAName() {
    #expect(ItemKind.catTree.name == "Trụ cào")
    #expect(!ItemKind.catTree.talks)
}
