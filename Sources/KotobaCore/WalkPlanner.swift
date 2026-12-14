import CoreGraphics
import Foundation

public enum DisplayMode: String, CaseIterable, Sendable {
    case corner, bottomEdge, wander
    public var isWalking: Bool { self != .corner }
}

public enum Facing: Sendable { case left, right }

public struct WalkSnapshot: Equatable, Sendable {
    public let position: CGPoint
    public let facing: Facing
    public let isMoving: Bool
}

/// Walking state machine for the pet window. `bounds` is the range of allowed window origins.
/// Time is passed in and randomness injected, so it is fully testable.
public final class WalkPlanner {
    public static let speed: CGFloat = 40
    public static let runSpeed: CGFloat = 100
    public static let legLength: ClosedRange<CGFloat> = 200...600
    public static let minLeg: CGFloat = 40
    public static let bottomRest: ClosedRange<TimeInterval> = 4...10
    public static let wanderRest: ClosedRange<TimeInterval> = 6...15
    public static let releaseDelay: TimeInterval = 1.5
    /// A leg never ends closer than this to another cat (so two cats never sit on one spot).
    public static let personalSpace: CGFloat = 70

    /// Where the other cats are or are heading (their leg ends). Legs avoid ending near them.
    public var neighbours: (() -> [CGPoint])?

    public let mode: DisplayMode
    public private(set) var bounds: CGRect
    public private(set) var position: CGPoint = .zero
    public private(set) var facing: Facing = .right
    /// Gait of the current/last leg; some legs are run.
    public private(set) var gait: Gait = .walk
    public var currentSpeed: CGFloat { gait == .run ? Self.runSpeed : Self.speed }
    private let runChance: Double

    private enum Phase {
        case resting(until: Date)
        case moving(target: CGPoint, lastTick: Date)
    }

    private var phase: Phase
    private var held = false
    private var resumeAt: Date?
    private var rng: any RandomNumberGenerator

    public init(mode: DisplayMode, bounds: CGRect, start: CGPoint, now: Date, runChance: Double = 0.25,
                rng: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        self.mode = mode
        self.runChance = runChance
        self.bounds = Self.sanitize(bounds)
        self.rng = rng
        self.phase = .resting(until: now)
        self.position = clamp(start)
    }

    /// Where the current leg is heading; nil while resting, held or waiting to resume.
    public var target: CGPoint? {
        guard !held, resumeAt == nil, case .moving(let t, _) = phase else { return nil }
        return t
    }

    public func tick(now: Date) -> WalkSnapshot {
        if held { return snapshot(moving: false) }
        if let resume = resumeAt {
            guard now >= resume else { return snapshot(moving: false) }
            resumeAt = nil
            phase = .resting(until: now)
        }
        switch phase {
        case .resting(let until):
            guard now >= until else { return snapshot(moving: false) }
            startLeg(now: now)
            return snapshot(moving: true)
        case .moving(let target, let last):
            let step = currentSpeed * CGFloat(max(0, now.timeIntervalSince(last)))
            let dx = target.x - position.x, dy = target.y - position.y
            let distance = (dx * dx + dy * dy).squareRoot()
            if step >= distance {
                position = target
                phase = .resting(until: now.addingTimeInterval(restDuration()))
                return snapshot(moving: false)
            }
            position = CGPoint(x: position.x + dx / distance * step, y: position.y + dy / distance * step)
            phase = .moving(target: target, lastTick: now)
            return snapshot(moving: true)
        }
    }

    /// Resting, not held and not waiting to resume.
    public var isResting: Bool {
        guard !held, resumeAt == nil, case .resting = phase else { return false }
        return true
    }

    /// Walk (or run) to a point now, overriding any rest or hold (used by interactions).
    public func goTo(_ point: CGPoint, gait: Gait, now: Date) {
        held = false
        resumeAt = nil
        self.gait = gait
        let target = clamp(point)
        if target.x > position.x { facing = .right } else if target.x < position.x { facing = .left }
        phase = .moving(target: target, lastTick: now)
    }

    /// Freeze in place (hover, hidden, pet busy).
    public func hold(now: Date) {
        held = true
        resumeAt = nil
    }

    /// Resume walking after `releaseDelay`. Calling `hold` again before that cancels it.
    public func release(now: Date) {
        guard held else { return }
        held = false
        resumeAt = now.addingTimeInterval(Self.releaseDelay)
    }

    /// The user dragged the window somewhere else.
    public func relocate(to point: CGPoint, now: Date) {
        position = clamp(point)
        phase = .resting(until: now)
    }

    public func updateBounds(_ newBounds: CGRect) {
        bounds = Self.sanitize(newBounds)
        position = clamp(position)
        if case .moving(let target, let last) = phase {
            phase = .moving(target: clamp(target), lastTick: last)
        }
    }

    // MARK: Private

    private func startLeg(now: Date) {
        let others = neighbours?() ?? []
        let target: CGPoint
        switch mode {
        case .wander:
            guard let t = wanderTarget(avoiding: others) else { return restAgain(now) }
            target = t
        case .bottomEdge, .corner:
            let length = CGFloat.random(in: Self.legLength, using: &rng)
            let direction: CGFloat = facing == .right ? 1 : -1
            guard let t = edgeTarget(direction, length, avoiding: others)
                    ?? edgeTarget(-direction, length, avoiding: others)
            else { return restAgain(now) }
            target = t
        }
        if runChance > 0 {
            gait = Double.random(in: 0..<1, using: &rng) < runChance ? .run : .walk
        }
        if target.x > position.x { facing = .right } else if target.x < position.x { facing = .left }
        phase = .moving(target: target, lastTick: now)
    }

    /// Nowhere free to go: stay put a little longer.
    private func restAgain(_ now: Date) {
        phase = .resting(until: now.addingTimeInterval(restDuration()))
    }

    private func isFree(_ p: CGPoint, _ others: [CGPoint]) -> Bool {
        others.allSatisfy { hypot($0.x - p.x, $0.y - p.y) >= Self.personalSpace }
    }

    private func wanderTarget(avoiding others: [CGPoint]) -> CGPoint? {
        for _ in 0..<12 {
            let p = CGPoint(x: CGFloat.random(in: bounds.minX...bounds.maxX, using: &rng),
                            y: CGFloat.random(in: bounds.minY...bounds.maxY, using: &rng))
            if isFree(p, others) { return p }
        }
        return nil
    }

    /// Leg end along the edge; pulled back (toward the cat) until it is clear of the others.
    private func edgeTarget(_ direction: CGFloat, _ length: CGFloat, avoiding others: [CGPoint]) -> CGPoint? {
        var x = clamp(CGPoint(x: position.x + direction * length, y: bounds.minY)).x
        for _ in 0...others.count {
            guard let blocker = others.first(where: { abs($0.x - x) < Self.personalSpace }) else { break }
            x = blocker.x - direction * Self.personalSpace
        }
        let p = CGPoint(x: x, y: bounds.minY)
        guard (x - position.x) * direction >= Self.minLeg, bounds.minX <= x, x <= bounds.maxX,
              isFree(p, others) else { return nil }
        return p
    }

    private func restDuration() -> TimeInterval {
        TimeInterval.random(in: mode == .wander ? Self.wanderRest : Self.bottomRest, using: &rng)
    }

    private func clamp(_ p: CGPoint) -> CGPoint {
        let x = min(max(p.x, bounds.minX), bounds.maxX)
        let y = mode == .wander ? min(max(p.y, bounds.minY), bounds.maxY) : bounds.minY
        return CGPoint(x: x, y: y)
    }

    private func snapshot(moving: Bool) -> WalkSnapshot {
        WalkSnapshot(position: position, facing: facing, isMoving: moving)
    }

    private static func sanitize(_ r: CGRect) -> CGRect {
        CGRect(x: r.origin.x, y: r.origin.y, width: max(0, r.size.width), height: max(0, r.size.height))
    }
}
