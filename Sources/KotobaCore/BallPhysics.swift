import CoreGraphics
import Foundation

/// The yarn ball: rolls after a kick, slows down at a constant rate, bounces off the edges of
/// its area (origins, overlay coordinates) and stops when slow.
public struct BallPhysics: Equatable, Sendable {
    public static let deceleration: CGFloat = 220
    public static let stopSpeed: CGFloat = 10
    public static let bounce: CGFloat = 0.6

    public var position: CGPoint
    public private(set) var velocity = CGVector.zero

    public init(position: CGPoint) { self.position = position }

    public var speed: CGFloat { hypot(velocity.dx, velocity.dy) }
    public var isRolling: Bool { velocity != .zero }

    public mutating func kick(direction: CGVector, speed: CGFloat) {
        let length = hypot(direction.dx, direction.dy)
        guard length > 0, speed > 0 else { return }
        velocity = CGVector(dx: direction.dx / length * speed, dy: direction.dy / length * speed)
    }

    public mutating func step(dt: TimeInterval, bounds: CGRect, horizontalOnly: Bool) {
        if horizontalOnly {
            velocity.dy = 0
            position.y = bounds.minY
        }
        guard isRolling, dt > 0 else { return }
        let t = CGFloat(dt)
        position.x += velocity.dx * t
        position.y += velocity.dy * t
        if position.x < bounds.minX { position.x = bounds.minX; velocity.dx = abs(velocity.dx) * Self.bounce }
        if position.x > bounds.maxX { position.x = bounds.maxX; velocity.dx = -abs(velocity.dx) * Self.bounce }
        if position.y < bounds.minY { position.y = bounds.minY; velocity.dy = abs(velocity.dy) * Self.bounce }
        if position.y > bounds.maxY { position.y = bounds.maxY; velocity.dy = -abs(velocity.dy) * Self.bounce }
        let s = speed
        let slower = s - Self.deceleration * t
        if slower < Self.stopSpeed {
            velocity = .zero
        } else {
            velocity = CGVector(dx: velocity.dx * slower / s, dy: velocity.dy * slower / s)
        }
    }
}
