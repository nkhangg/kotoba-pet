import CoreGraphics
import Foundation

/// The cat teaser the user holds: where its feather hangs (overlay coordinates of `screen`)
/// and when the mouse last moved it.
public struct Wand: Sendable {
    public var screen: Int
    public var point: CGPoint
    public var movedAt: Date
    /// Bottom-edge mode: cats only move along the bottom.
    public var horizontalOnly: Bool

    public init(screen: Int, point: CGPoint, movedAt: Date, horizontalOnly: Bool) {
        self.screen = screen; self.point = point; self.movedAt = movedAt; self.horizontalOnly = horizontalOnly
    }
}

/// Sends lively cats after the feather while the user waves it: at most two at a time, the
/// nearest first; each rests a moment after a go. `ItemPet.position` is the cat's centre (feet).
public final class WandDirector {
    /// How far away a cat notices the feather.
    public static let radius: CGFloat = 600
    public static let maxChasers = 2
    /// A wand not moved for this long is boring.
    public static let stillAfter: TimeInterval = 3
    public static let restAfterPlay: TimeInterval = 3
    /// Close enough to pounce.
    public static let reach: CGFloat = 60
    /// Along the bottom: the feather must hang lower than this to be jumped at.
    public static let jumpHeight: CGFloat = 130
    /// `.pounceWand`: jump until `pounceAt`, check the catch, swipe until `pounceSeconds`.
    public static let pounceAt: TimeInterval = 0.5
    public static let pounceSeconds: TimeInterval = 1.8
    /// `.chaseWand` gives up after this.
    public static let chaseSeconds: TimeInterval = 6

    /// Chance per update that a normal (not happy) cat joins in; happy cats always do.
    public var normalChance: Double = 0.4
    public private(set) var chasers: Set<Int> = []

    private var restUntil: [Int: Date] = [:]
    private var rng: any RandomNumberGenerator

    public init(rng: any RandomNumberGenerator = SystemRandomNumberGenerator()) { self.rng = rng }

    public static func canReach(from feet: CGPoint, feather: CGPoint, horizontalOnly: Bool) -> Bool {
        if horizontalOnly { return abs(feather.x - feet.x) <= reach && feather.y - feet.y <= jumpHeight }
        return hypot(feather.x - feet.x, feather.y - (feet.y + 30)) <= reach
    }

    /// The cat's chase ended (caught, missed or cancelled).
    public func release(cat id: Int, now: Date) {
        if chasers.remove(id) != nil { restUntil[id] = now.addingTimeInterval(Self.restAfterPlay) }
    }

    public func update(cats: [ItemPet], wand: Wand?, now: Date) -> [Int: Script] {
        guard let wand, now.timeIntervalSince(wand.movedAt) <= Self.stillAfter else { return [:] }
        func distance(_ c: ItemPet) -> CGFloat {
            wand.horizontalOnly ? abs(c.position.x - wand.point.x)
                                : hypot(c.position.x - wand.point.x, c.position.y - wand.point.y)
        }
        let candidates = cats.filter { c in
            c.isFree && c.screen == wand.screen && c.mood != .sluggish && !chasers.contains(c.id)
                && distance(c) <= Self.radius && (restUntil[c.id].map { now >= $0 } ?? true)
        }.sorted { distance($0) < distance($1) }
        var out: [Int: Script] = [:]
        for c in candidates where chasers.count < Self.maxChasers {
            guard c.mood == .happy || roll(normalChance) else { continue }
            chasers.insert(c.id)
            out[c.id] = Script(kind: nil, partner: nil, steps: [.chaseWand(.run), .pounceWand])
        }
        return out
    }

    private func roll(_ p: Double) -> Bool { p >= 1 || (p > 0 && Double.random(in: 0..<1, using: &rng) < p) }
}
