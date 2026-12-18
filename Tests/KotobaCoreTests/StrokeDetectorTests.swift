import CoreGraphics
import Foundation
import Testing
@testable import KotobaCore

private let k0 = Date(timeIntervalSince1970: 3_000_000)

/// Feeds x positions 1/15 s apart (the hover poll rate); true if any sample recognised a stroke.
private func run(_ d: inout StrokeDetector, _ xs: [CGFloat], start: TimeInterval = 0, step: TimeInterval = 1.0 / 15) -> Bool {
    var hit = false
    for (i, x) in xs.enumerated() where d.feed(x: x, now: k0.addingTimeInterval(start + Double(i) * step)) { hit = true }
    return hit
}

private let backAndForth: [CGFloat] = [0, 8, 16, 24, 16, 8, 0, 8, 16, 24]

@Test func backAndForthIsPetting() {
    var d = StrokeDetector()
    #expect(run(&d, backAndForth))
}

@Test func oneLongMoveIsNot() {
    var d = StrokeDetector()
    #expect(!run(&d, stride(from: 0, through: 200, by: 8).map { CGFloat($0) }))
}

@Test func jitterIsNot() {
    var d = StrokeDetector()
    #expect(!run(&d, [0, 3, 0, 3, 0, 3, 0, 3, 0, 3, 0, 3]))
}

@Test func slowStrokesAreNot() {
    var d = StrokeDetector()
    #expect(!run(&d, [0, 24, 0, 24], step: 1.0))
}

@Test func keepsRecognisingWhileStroking() {
    var d = StrokeDetector()
    #expect(run(&d, backAndForth))
    #expect(run(&d, [16, 8, 0, 8, 16, 24, 16, 8, 0], start: 1))
}

@Test func resetForgetsStrokes() {
    var d = StrokeDetector()
    #expect(!run(&d, [0, 8, 16, 24, 16, 8, 0]))
    d.reset()
    #expect(!run(&d, [8, 16, 24], start: 0.5))
}

@Test func lovedCatLiesDownThenRollsSideToSide() {
    #expect(SpriteAnimator.loved(elapsed: 0.2) == SpriteAnimator.lie(.right))
    let a = SpriteAnimator.loved(elapsed: 0.8), b = SpriteAnimator.loved(elapsed: 1.6)
    #expect(a.row != b.row)
    #expect([52, 53].contains(a.row) && [52, 53].contains(b.row))
}

@Test func strokingKeepsTheCatLovedAndAwake() {
    let brain = PetBrain(now: k0)
    brain.stroked(now: k0)
    #expect(brain.state == .loved)
    brain.stroked(now: k0.addingTimeInterval(3))
    brain.tick(now: k0.addingTimeInterval(6))
    #expect(brain.state == .loved)            // extended by the second stroke
    #expect(brain.stateSince == k0)           // same roll, not restarted
    brain.tick(now: k0.addingTimeInterval(3 + PetBrain.lovedSeconds + 0.1))
    #expect(brain.state == .idle)
}
