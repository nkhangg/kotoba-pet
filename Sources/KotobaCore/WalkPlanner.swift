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
    /// Set on the tick the cat reaches a door (the controller then moves it to the next screen).
    public var exited: Exit? = nil
}

/// What draws the cat: the mouse cursor on its own screen, or the door toward the cursor's screen.
public enum Lure: Equatable, Sendable {
    /// Cursor in origin coordinates (where the cat's origin would be under the cursor).
    case point(CGPoint)
    case door(Exit)
}

/// A door on one side of the walk bounds (span along that side, in origin coordinates).
public struct Exit: Equatable, Sendable {
    public let edge: Edge
    public let span: ClosedRange<CGFloat>

    public init(edge: Edge, span: ClosedRange<CGFloat>) {
        self.edge = edge
        self.span = span
    }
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
    /// Sides that lead to another screen. Bottom-edge mode uses only left/right.
    public var exits: [Exit] = []
    /// Wander mode: chance that a new leg heads for a door.
    public var exitChance: Double = 0.25
    /// The current leg ends at this door.
    public private(set) var exiting: Exit?
    /// The cat stops this far from the cursor (closer, the hover card would pop open).
    public static let lureDistance: CGFloat = 100
    /// Where the mouse cursor is (latest position only); nil when it gives no direction.
    public var lure: (() -> Lure?)?
    /// Chance that a new leg heads for the lure.
    public var lureChance: Double = 0.5
    /// Multiplies walk and run speed (hungry cats are slower).
    public var speedFactor: CGFloat = 1

    public let mode: DisplayMode
    public private(set) var bounds: CGRect
    public private(set) var position: CGPoint = .zero
    public private(set) var facing: Facing = .right
    /// Gait of the current/last leg; some legs are run.
    public private(set) var gait: Gait = .walk
    public var currentSpeed: CGFloat { (gait == .run ? Self.runSpeed : Self.speed) * speedFactor }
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
                if let door = exiting {
                    exiting = nil
                    phase = .resting(until: now)
                    var snap = snapshot(moving: false)
                    snap.exited = door
                    return snap
                }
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
        exiting = nil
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
        exiting = nil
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
        exiting = nil
        let others = neighbours?() ?? []
        if let lure = lure?(), Double.random(in: 0..<1, using: &rng) < lureChance {
            switch lure {
            case .door(let door):
                if exits.contains(door), mode == .wander || door.edge == .left || door.edge == .right {
                    let target = mode == .wander ? doorPoint(door)
                        : CGPoint(x: door.edge == .right ? bounds.maxX : bounds.minX, y: bounds.minY)
                    exiting = door
                    return begin(to: target, now: now)
                }
            case .point(let cursor):
                switch lureTarget(cursor, avoiding: others) {
                case .go(let target): return begin(to: target, now: now)
                case .stay: return restAgain(now)
                case .none: break
                }
            }
        }
        let target: CGPoint
        switch mode {
        case .wander:
            if !exits.isEmpty, Double.random(in: 0..<1, using: &rng) < exitChance {
                let door = exits.randomElement(using: &rng)!
                target = doorPoint(door)
                exiting = door
            } else {
                guard let t = wanderTarget(avoiding: others) else { return restAgain(now) }
                target = t
            }
        case .bottomEdge, .corner:
            let length = CGFloat.random(in: Self.legLength, using: &rng)
            let direction: CGFloat = facing == .right ? 1 : -1
            if let (t, door) = edgeExit(direction, length) ?? edgeExit(-direction, length) {
                target = t
                exiting = door
            } else {
                guard let t = edgeTarget(direction, length, avoiding: others)
                        ?? edgeTarget(-direction, length, avoiding: others)
                else { return restAgain(now) }
                target = t
            }
        }
        begin(to: target, now: now)
    }

    private func begin(to target: CGPoint, now: Date) {
        if runChance > 0 {
            gait = Double.random(in: 0..<1, using: &rng) < runChance ? .run : .walk
        }
        if target.x > position.x { facing = .right } else if target.x < position.x { facing = .left }
        phase = .moving(target: target, lastTick: now)
    }

    private enum LureStep { case go(CGPoint), stay, none }

    /// A spot `lureDistance` short of the cursor, on the cat's side, clear of other cats.
    private func lureTarget(_ cursor: CGPoint, avoiding others: [CGPoint]) -> LureStep {
        if mode == .wander {
            let dx = position.x - cursor.x, dy = position.y - cursor.y
            let d = hypot(dx, dy)
            if d <= Self.lureDistance + Self.minLeg { return .stay }
            // Nearest point of the ring around the cursor, then the ring at other angles if taken.
            let base = atan2(dy, dx)
            for k in 0..<9 {
                let angle = base + CGFloat(k % 2 == 0 ? k / 2 : -(k + 1) / 2) * .pi / 6
                let p = clamp(CGPoint(x: cursor.x + cos(angle) * Self.lureDistance,
                                      y: cursor.y + sin(angle) * Self.lureDistance))
                if hypot(p.x - position.x, p.y - position.y) >= Self.minLeg, isFree(p, others) { return .go(p) }
            }
            return .none
        }
        let side: CGFloat = position.x <= cursor.x ? -1 : 1
        let x = cursor.x + side * Self.lureDistance
        if abs(x - position.x) < Self.minLeg { return .stay }
        let direction: CGFloat = x > position.x ? 1 : -1
        guard let p = edgeTarget(direction, abs(x - position.x), avoiding: others) else { return .stay }
        return .go(p)
    }

    /// A leg along the edge that runs past a side with a door ends at that side.
    private func edgeExit(_ direction: CGFloat, _ length: CGFloat) -> (CGPoint, Exit)? {
        let raw = position.x + direction * length
        let side: Edge? = raw > bounds.maxX ? .right : raw < bounds.minX ? .left : nil
        guard let side, let door = exits.first(where: { $0.edge == side }) else { return nil }
        return (CGPoint(x: side == .right ? bounds.maxX : bounds.minX, y: bounds.minY), door)
    }

    /// A random point on a door's side, within its span.
    private func doorPoint(_ door: Exit) -> CGPoint {
        func along(_ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
            let a = max(lo, door.span.lowerBound), b = min(hi, door.span.upperBound)
            return a < b ? CGFloat.random(in: a...b, using: &rng) : min(max(door.span.lowerBound, lo), hi)
        }
        switch door.edge {
        case .left: return CGPoint(x: bounds.minX, y: along(bounds.minY, bounds.maxY))
        case .right: return CGPoint(x: bounds.maxX, y: along(bounds.minY, bounds.maxY))
        case .bottom: return CGPoint(x: along(bounds.minX, bounds.maxX), y: bounds.minY)
        case .top: return CGPoint(x: along(bounds.minX, bounds.maxX), y: bounds.maxY)
        }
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
