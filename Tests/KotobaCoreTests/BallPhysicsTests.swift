import CoreGraphics
import Testing
@testable import KotobaCore

private let field = CGRect(x: 0, y: 0, width: 1000, height: 600)

private func roll(_ b: inout BallPhysics, seconds: Double, horizontalOnly: Bool = false) {
    for _ in 0..<Int(seconds * 60) { b.step(dt: 1.0 / 60, bounds: field, horizontalOnly: horizontalOnly) }
}

@Test func kickedBallSlowsDownAndStops() {
    var b = BallPhysics(position: CGPoint(x: 100, y: 100))
    b.kick(direction: CGVector(dx: 1, dy: 0), speed: 220)
    #expect(b.isRolling)
    roll(&b, seconds: 2)
    #expect(!b.isRolling)
    // v² / 2a = 110 pt; stepping adds about half a step, the stop speed cuts a little.
    #expect(b.position.x > 190 && b.position.x <= 215)
}

@Test func bouncesOffTheEdge() {
    var b = BallPhysics(position: CGPoint(x: 990, y: 100))
    b.kick(direction: CGVector(dx: 1, dy: 0), speed: 300)
    b.step(dt: 0.1, bounds: field, horizontalOnly: false)
    #expect(b.position.x == 1000)
    #expect(b.velocity.dx < 0)
}

@Test func bottomEdgeBallStaysOnTheFloor() {
    var b = BallPhysics(position: CGPoint(x: 500, y: 40))
    b.kick(direction: CGVector(dx: 1, dy: 1), speed: 300)
    roll(&b, seconds: 2, horizontalOnly: true)
    #expect(b.position.y == 0)
}

@Test func alwaysInsideTheField() {
    var b = BallPhysics(position: CGPoint(x: 10, y: 10))
    b.kick(direction: CGVector(dx: -1, dy: -3), speed: 900)
    for _ in 0..<300 {
        b.step(dt: 1.0 / 60, bounds: field, horizontalOnly: false)
        #expect(b.position.x >= field.minX && b.position.x <= field.maxX)
        #expect(b.position.y >= field.minY && b.position.y <= field.maxY)
    }
}

@Test func zeroKickDoesNothing() {
    var b = BallPhysics(position: .zero)
    b.kick(direction: .zero, speed: 300)
    #expect(!b.isRolling)
}
