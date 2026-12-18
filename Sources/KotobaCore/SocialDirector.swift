import CoreGraphics
import Foundation

public enum Interaction: String, CaseIterable, Sendable {
    case greet, play, napTogether, swapWords, follow
}

/// What the social logic needs to know about one cat this tick (positions = walker origins).
public struct SocialPet: Sendable {
    public var id: Int
    public var position: CGPoint
    public var facing: Facing
    public var isMoving: Bool
    public var gait: Gait
    public var legTarget: CGPoint?
    public var legStartedAt: Date?
    /// Not hovered, pet idle, no script running.
    public var isFree: Bool
    public var activity: String?
    public var activityStartedAt: Date?
    public var activityEndsAt: Date?
    /// How long its current word has been shown; nil = no word.
    public var wordAge: TimeInterval?

    public init(id: Int, position: CGPoint, facing: Facing, isMoving: Bool, gait: Gait,
                legTarget: CGPoint?, legStartedAt: Date?, isFree: Bool, activity: String?,
                activityStartedAt: Date?, activityEndsAt: Date?, wordAge: TimeInterval?) {
        self.id = id; self.position = position; self.facing = facing; self.isMoving = isMoving
        self.gait = gait; self.legTarget = legTarget; self.legStartedAt = legStartedAt
        self.isFree = isFree; self.activity = activity; self.activityStartedAt = activityStartedAt
        self.activityEndsAt = activityEndsAt; self.wordAge = wordAge
    }
}

public enum ScriptStep: Equatable, Sendable {
    case face(Facing)
    case play(SpriteClip, TimeInterval)
    case goTo(CGPoint, Gait)
    case wait(TimeInterval)
    case swapWords(with: Int)
    /// Walk beside / onto an item; the spot is worked out when the step starts (the ball moves).
    case goToItem(ItemKind, Gait)
    /// Take a portion from the bowl and eat it (skipped when the bowl is empty).
    case eatFromBowl
    /// Stalk, pounce, then swipe the ball away (kicked at `ItemDirector.kickAt`).
    case kickBall
    case sitInBox(TimeInterval)
    /// Scratch the cat tree's post, standing up against it.
    case scratchPost(TimeInterval)
    /// Climb or jump between the cat tree's levels (`TreeRoutine`).
    case climb(TreeMove)
    /// Bat the ball hanging from the cat tree this many times (it may snap loose).
    case batYarn(Int)
    /// One pose of a rest on a bed (`BedRoutine`), or up on the cat tree.
    case onBed(BedStep)
    /// Run after the teaser's feather (it moves: the target is followed) until close enough.
    case chaseWand(Gait)
    /// Jump at the feather, then swipe (the catch is checked at `WandDirector.pounceAt`).
    case pounceWand
}

/// Steps one cat performs; `partner` is released too if the script is cancelled.
public struct Script: Equatable, Sendable {
    public let kind: Interaction?
    public let partner: Int?
    public let steps: [ScriptStep]
    public init(kind: Interaction?, partner: Int?, steps: [ScriptStep]) {
        self.kind = kind; self.partner = partner; self.steps = steps
    }
}

/// Decides when cats interact and what each does. Pure: positions in, scripts out.
public final class SocialDirector {
    public struct Chances: Sendable {
        public var swap, play, nap, follow: Double
        public init(swap: Double, play: Double, nap: Double, follow: Double) {
            self.swap = swap; self.play = play; self.nap = nap; self.follow = follow
        }
    }

    public static let greetDistance: CGFloat = 120
    public static let greetCooldown: TimeInterval = 60
    /// Standing cats closer than this spread out (any activity but a nap).
    public static let separation: CGFloat = 60
    public static let napSpacing: CGFloat = 70
    public static let followGap: CGFloat = 70
    public static let chaseGap: CGFloat = 60
    public static let minNapLeft: TimeInterval = 8

    public var enabled = Set(Interaction.allCases)
    public var chances = Chances(swap: 0.5, play: 0.35, nap: 0.4, follow: 0.2)

    private struct Pair: Hashable { let a, b: Int }
    private var rng: any RandomNumberGenerator
    private var lastGreet: [Pair: Date] = [:]
    private var napsSeen: [Int: Date] = [:]
    private var legsSeen: [Int: Date] = [:]

    public init(rng: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        self.rng = rng
    }

    public func update(cats: [SocialPet], mode: DisplayMode, bounds: CGRect, now: Date) -> [Int: Script] {
        var out: [Int: Script] = [:]
        var free = cats.filter(\.isFree)
        func take(_ id: Int) { free.removeAll { $0.id == id } }
        func clamp(_ p: CGPoint) -> CGPoint {
            CGPoint(x: min(max(p.x, bounds.minX), bounds.maxX),
                    y: mode == .wander ? min(max(p.y, bounds.minY), bounds.maxY) : bounds.minY)
        }
        let calm = { (c: SocialPet) in !c.isMoving && c.activity == nil }

        // Nap together: once per nap, a calm cat may lie down beside the napper.
        for napper in cats where napper.activity == "nap" {
            guard let start = napper.activityStartedAt, let end = napper.activityEndsAt,
                  napsSeen[napper.id] != start else { continue }
            napsSeen[napper.id] = start
            let left = end.timeIntervalSince(now)
            // Only a cat that arrives with at least `minNapLeft` of the nap to share; run if needed.
            func travel(_ c: SocialPet, _ speed: CGFloat) -> TimeInterval {
                TimeInterval(abs(c.position.x - napper.position.x) / speed)
            }
            guard enabled.contains(.napTogether), left >= Self.minNapLeft, roll(chances.nap),
                  let buddy = free.filter({ $0.id != napper.id && calm($0)
                                            && left - travel($0, WalkPlanner.runSpeed) >= Self.minNapLeft })
                      .min(by: { distance($0, napper, mode) < distance($1, napper, mode) })
            else { continue }
            let gait: Gait = left - travel(buddy, WalkPlanner.speed) >= Self.minNapLeft ? .walk : .run
            var side: CGFloat = buddy.position.x < napper.position.x ? -1 : 1
            var spot = clamp(CGPoint(x: napper.position.x + side * Self.napSpacing, y: napper.position.y))
            if abs(spot.x - napper.position.x) < Self.napSpacing / 2 {
                side = -side
                spot = clamp(CGPoint(x: napper.position.x + side * Self.napSpacing, y: napper.position.y))
            }
            let face: Facing = spot.x < napper.position.x ? .right : .left
            let speed = gait == .run ? WalkPlanner.runSpeed : WalkPlanner.speed
            let trip = TimeInterval(hypot(spot.x - buddy.position.x, spot.y - buddy.position.y) / speed)
            let nap = max(5, left - trip - 2)
            out[buddy.id] = Script(kind: .napTogether, partner: nil, steps: [
                .goTo(spot, gait), .face(face), .play(SpriteAnimator.lie(face), 2), .play(SpriteAnimator.sleep(face), nap),
            ])
            take(buddy.id)
        }

        // Follow: when a cat sets off, a calm cat may tag along behind it.
        for leader in cats where leader.isMoving {
            guard let started = leader.legStartedAt, let target = leader.legTarget,
                  legsSeen[leader.id] != started else { continue }
            legsSeen[leader.id] = started
            guard enabled.contains(.follow), roll(chances.follow),
                  let follower = free.first(where: { $0.id != leader.id && calm($0) }) else { continue }
            let dx = target.x - leader.position.x, dy = mode == .wander ? target.y - leader.position.y : 0
            let length = max(1, hypot(dx, dy))
            let spot = clamp(CGPoint(x: target.x - dx / length * Self.followGap,
                                     y: target.y - dy / length * Self.followGap))
            out[follower.id] = Script(kind: .follow, partner: nil, steps: [.wait(0.8), .goTo(spot, leader.gait)])
            take(follower.id)
        }

        // Greet (then maybe swap words and/or play).
        if enabled.contains(.greet) {
            for a in free.sorted(by: { $0.id < $1.id }) {
                guard free.contains(where: { $0.id == a.id }), a.activity == nil else { continue }
                guard let b = free.first(where: { other in
                    other.id != a.id && other.activity == nil
                        && distance(a, other, mode) < Self.greetDistance
                        && (lastGreet[pair(a.id, other.id)].map { now.timeIntervalSince($0) >= Self.greetCooldown } ?? true)
                }) else { continue }
                lastGreet[pair(a.id, b.id)] = now
                let fa: Facing = b.position.x >= a.position.x ? .right : .left
                let fb: Facing = fa == .right ? .left : .right
                // The pack's meow faces the viewer, so first sit sideways looking at each other.
                var stepsA: [ScriptStep] = [.face(fa), .play(SpriteAnimator.sitSide(fa), 1.5), .play(SpriteAnimator.meow, 1.2)]
                var stepsB: [ScriptStep] = [.face(fb), .play(SpriteAnimator.sitSide(fb), 1.5), .play(SpriteAnimator.meow, 1.2)]
                if enabled.contains(.swapWords), (a.wordAge ?? 0) >= 10, (b.wordAge ?? 0) >= 10, roll(chances.swap) {
                    stepsA.append(.swapWords(with: b.id))
                }
                if enabled.contains(.play), roll(chances.play) {
                    let dir: CGFloat = fa == .right ? 1 : -1      // b runs away from a
                    let run = CGFloat.random(in: 150...250, using: &rng)
                    var away = clamp(CGPoint(x: b.position.x + dir * run, y: b.position.y))
                    if abs(away.x - b.position.x) < 80 { away = clamp(CGPoint(x: b.position.x - dir * run, y: b.position.y)) }
                    let runDir: CGFloat = away.x >= b.position.x ? 1 : -1
                    let chase = clamp(CGPoint(x: away.x - runDir * Self.chaseGap, y: away.y))
                    let react = Bool.random(using: &rng) ? SpriteAnimator.hiss(fb) : SpriteAnimator.jump(fb)
                    let end: Facing = runDir > 0 ? .right : .left
                    stepsA += [.play(SpriteAnimator.swipe(fa), 1.2), .wait(1.2), .goTo(chase, .run), .play(SpriteAnimator.sitSide(end), 2)]
                    stepsB += [.wait(0.6), .play(react, 1.2), .goTo(away, .run), .play(SpriteAnimator.sitSide(end == .right ? .left : .right), 2)]
                }
                out[a.id] = Script(kind: .greet, partner: b.id, steps: stepsA)
                out[b.id] = Script(kind: .greet, partner: a.id, steps: stepsB)
                take(a.id)
                take(b.id)
            }
        }

        // Separation: standing cats on top of each other spread out, even mid-activity (that is
        // how they rest, so `calm` would almost never hold). Nappers stay: napping together is fine.
        let still = { (c: SocialPet) in !c.isMoving && c.activity != "nap" }
        for a in free.sorted(by: { $0.id < $1.id }) where !a.isMoving {
            guard let b = free.first(where: { $0.id != a.id && still($0) && distance(a, $0, mode) < Self.separation
                                              && (still(a) ? $0.id > a.id : true) })
            else { continue }
            let dir: CGFloat = b.position.x >= a.position.x ? 1 : -1
            let step = CGFloat.random(in: 80...150, using: &rng)
            var spot = clamp(CGPoint(x: b.position.x + dir * step, y: b.position.y))
            if abs(spot.x - b.position.x) < 40 { spot = clamp(CGPoint(x: b.position.x - dir * step, y: b.position.y)) }
            out[b.id] = Script(kind: nil, partner: nil, steps: [.goTo(spot, .walk)])
            take(b.id)
        }
        return out
    }

    private func pair(_ a: Int, _ b: Int) -> Pair { Pair(a: min(a, b), b: max(a, b)) }

    private func distance(_ a: SocialPet, _ b: SocialPet, _ mode: DisplayMode) -> CGFloat {
        mode == .wander ? hypot(a.position.x - b.position.x, a.position.y - b.position.y)
                        : abs(a.position.x - b.position.x)
    }

    private func roll(_ p: Double) -> Bool { p >= 1 || (p > 0 && Double.random(in: 0..<1, using: &rng) < p) }
}
