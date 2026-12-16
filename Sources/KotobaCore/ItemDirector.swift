import CoreGraphics
import Foundation

/// What item logic needs to know about one cat this tick (position = walker origin).
public struct ItemPet: Sendable {
    public var id: Int
    public var screen: Int
    public var position: CGPoint
    /// Not hovered, pet idle, no quiz, no script running.
    public var isFree: Bool
    public var isMoving: Bool
    public var fullness: Double
    public var mood: Mood
    public var activity: String?
    public var activityStartedAt: Date?
    /// Dozing off for lack of attention (not put to sleep by the user): hunger wakes it for the bowl.
    public var isDozing: Bool

    public init(id: Int, screen: Int, position: CGPoint, isFree: Bool, isMoving: Bool, fullness: Double,
                mood: Mood, activity: String?, activityStartedAt: Date?, isDozing: Bool = false) {
        self.id = id; self.screen = screen; self.position = position; self.isFree = isFree; self.isDozing = isDozing
        self.isMoving = isMoving; self.fullness = fullness; self.mood = mood
        self.activity = activity; self.activityStartedAt = activityStartedAt
    }
}

/// Sends cats to items: hungry cats to the bowl, nappers to the bed, now and then one into the
/// box or after the ball. One cat per item until `release`. Pure: cats and items in, scripts out.
public final class ItemDirector {
    public struct Chances: Sendable {
        /// Per update (~2 Hz).
        public var ball: Double
        public var box: Double
        /// When a nap starts and the bed is free.
        public var bedFromNap: Double
        public var bedFromNapSluggish: Double
        public init(ball: Double = 0.02, box: Double = 0.01, bedFromNap: Double = 0.6, bedFromNapSluggish: Double = 0.9) {
            self.ball = ball; self.box = box; self.bedFromNap = bedFromNap; self.bedFromNapSluggish = bedFromNapSluggish
        }
    }

    public static let hungryBelow: Double = 50
    public static let eatSeconds: TimeInterval = 3
    /// `.kickBall`: stalk until 1.2 s, pounce until `kickAt`, kick, swipe until `kickSeconds`.
    public static let kickAt: TimeInterval = 2.0
    public static let kickSeconds: TimeInterval = 3.2
    public static let boxSeconds: ClosedRange<TimeInterval> = 8...15
    public static let bedSeconds: ClosedRange<TimeInterval> = 15...25
    /// A fresh nap counts for this long.
    static let napWindow: TimeInterval = 2

    public var chances = Chances()
    /// Which cat uses each item.
    public private(set) var users: [ItemKind: Int] = [:]

    private var rng: any RandomNumberGenerator
    private var napsSeen: [Int: Date] = [:]
    private var thrown = false

    public init(rng: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        self.rng = rng
    }

    /// The cat's script ended or was cancelled: its item is free again.
    public func release(cat id: Int) {
        users = users.filter { $0.value != id }
    }

    /// The user threw the ball: the next update sends the nearest cats after it.
    public func ballThrown() { thrown = true }

    public func update(cats: [ItemPet], items: [Item], ballRolling: Bool, now: Date) -> [Int: Script] {
        var out: [Int: Script] = [:]
        var free = cats.filter(\.isFree)
        func take(_ id: Int, _ kind: ItemKind, _ steps: [ScriptStep]) {
            out[id] = Script(kind: nil, partner: nil, steps: steps)
            users[kind] = id
            free.removeAll { $0.id == id }
        }
        func item(_ kind: ItemKind) -> Item? { items.first { $0.kind == kind } }
        func near(_ it: Item) -> [ItemPet] { free.filter { $0.screen == it.screen } }
        func distance(_ c: ItemPet, _ it: Item) -> CGFloat {
            hypot(c.position.x - it.position.x, c.position.y - it.position.y)
        }
        let calm = { (c: ItemPet) in !c.isMoving && c.activity == nil }

        // Bowl: the hungriest cat below 50, dozing ones included (hunger wakes them).
        if let bowl = item(.bowl), bowl.portions > 0, users[.bowl] == nil,
           let cat = cats.filter({ ($0.isFree || $0.isDozing) && $0.screen == bowl.screen && $0.fullness < Self.hungryBelow }).min(by: { $0.fullness < $1.fullness }) {
            take(cat.id, .bowl, [.goToItem(.bowl, .walk), .eatFromBowl])
        }

        // Thrown ball: the two nearest lively cats run after it; the nearest kicks it.
        if thrown {
            thrown = false
            if let ball = item(.ball) {
                let chasers = near(ball).filter { $0.mood != .sluggish }
                    .sorted { distance($0, ball) < distance($1, ball) }.prefix(2)
                for (i, cat) in chasers.enumerated() {
                    if i == 0, users[.ball] == nil {
                        take(cat.id, .ball, [.wait(1.2), .goToItem(.ball, .run), .kickBall])
                    } else {
                        out[cat.id] = Script(kind: nil, partner: nil, steps: [.wait(1.2), .goToItem(.ball, .run)])
                        free.removeAll { $0.id == cat.id }
                    }
                }
            }
        }

        // Ball: now and then a lively, calm cat plays with it (and maybe chases it once more).
        if let ball = item(.ball), !ballRolling, users[.ball] == nil, roll(chances.ball) {
            let players = near(ball).filter { calm($0) && $0.mood != .sluggish }
            let happy = players.filter { $0.mood == .happy }
            if let cat = (happy.isEmpty ? players : happy).randomElement(using: &rng) {
                var steps: [ScriptStep] = [.goToItem(.ball, .walk), .kickBall]
                if roll(0.5) { steps += [.wait(1.5), .goToItem(.ball, .run), .kickBall] }
                take(cat.id, .ball, steps)
            }
        }

        // Bed: a nap that just started moves onto the bed.
        for cat in free where cat.activity == "nap" {
            guard let start = cat.activityStartedAt, napsSeen[cat.id] != start,
                  now.timeIntervalSince(start) < Self.napWindow else { continue }
            napsSeen[cat.id] = start
            guard let bed = item(.bed), bed.screen == cat.screen, users[.bed] == nil,
                  roll(cat.mood == .sluggish ? chances.bedFromNapSluggish : chances.bedFromNap) else { continue }
            take(cat.id, .bed, [.goToItem(.bed, .walk),
                                .sleepOnBed(TimeInterval.random(in: Self.bedSeconds, using: &rng))])
        }

        // Box: now and then a calm cat sits in it.
        if let box = item(.box), users[.box] == nil, roll(chances.box),
           let cat = near(box).filter(calm).randomElement(using: &rng) {
            take(cat.id, .box, [.goToItem(.box, .walk),
                                .sitInBox(TimeInterval.random(in: Self.boxSeconds, using: &rng))])
        }
        return out
    }

    private func roll(_ p: Double) -> Bool { p >= 1 || (p > 0 && Double.random(in: 0..<1, using: &rng) < p) }
}
