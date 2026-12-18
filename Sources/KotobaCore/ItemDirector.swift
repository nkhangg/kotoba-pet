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

/// Sends cats to items: hungry cats to a bowl or feeder with food, now and then one to a water bowl or fountain, nappers to
/// a bed, now and then one into a box or after a ball. Several items of a kind may be out; one cat per
/// item until `release`. Pure: cats and items in, scripts out.
public final class ItemDirector {
    public struct Chances: Sendable {
        /// Per update (~2 Hz), per ball / box.
        public var ball: Double
        public var box: Double
        /// When a nap starts and a bed is free.
        public var bedFromNap: Double
        public var bedFromNapSluggish: Double
        /// Per update: a calm cat goes for a drink (needs a water bowl).
        public var drink: Double
        /// Per update, per cat tree: a calm, lively cat scratches it or climbs it.
        public var tree: Double
        /// Per update, per ball hanging from a cat tree: a calm, lively cat bats it.
        public var yarn: Double
        public init(ball: Double = 0.02, box: Double = 0.01, bedFromNap: Double = 0.6, bedFromNapSluggish: Double = 0.9,
                    drink: Double = 0.01, tree: Double = 0.008, yarn: Double = 0.015) {
            self.tree = tree; self.yarn = yarn
            self.ball = ball; self.box = box; self.bedFromNap = bedFromNap; self.bedFromNapSluggish = bedFromNapSluggish
            self.drink = drink
        }
    }

    public static let hungryBelow: Double = 50
    public static let eatSeconds: TimeInterval = 3
    /// `.kickBall`: stalk until 1.2 s, pounce until `kickAt`, kick, swipe until `kickSeconds`.
    public static let kickAt: TimeInterval = 2.0
    public static let kickSeconds: TimeInterval = 3.2
    /// `.batYarn`: one swipe takes `batSeconds` (the clip's length); the paw hits at `batHitAt` of it.
    public static let batSeconds: TimeInterval = 11.0 / 12
    public static let batHitAt = 0.55
    public static let yarnBats: ClosedRange<Int> = 4...8
    public static let boxSeconds: ClosedRange<TimeInterval> = 8...15
    /// A fresh nap counts for this long.
    static let napWindow: TimeInterval = 2

    public var chances = Chances()
    /// Which cat uses each item (by item id).
    public private(set) var users: [String: Int] = [:]
    /// Which item each scripted cat heads for (a second ball chaser too, though it doesn't use it).
    public private(set) var targets: [Int: String] = [:]

    private var rng: any RandomNumberGenerator
    private var napsSeen: [Int: Date] = [:]
    private var thrown: Set<String> = []

    public init(rng: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        self.rng = rng
    }

    /// The item the cat's script is about.
    public func target(of cat: Int) -> String? { targets[cat] }

    /// The cat's script ended or was cancelled: its item is free again.
    public func release(cat id: Int) {
        users = users.filter { $0.value != id }
        targets[id] = nil
    }

    /// The user threw this ball: the next update sends the nearest cats after it.
    public func ballThrown(_ id: String) { thrown.insert(id) }

    public func update(cats: [ItemPet], items: [Item], rollingBalls: Set<String>, now: Date) -> [Int: Script] {
        var out: [Int: Script] = [:]
        var free = cats.filter(\.isFree)
        func take(_ cat: Int, _ item: Item, _ steps: [ScriptStep]) {
            out[cat] = Script(kind: nil, partner: nil, steps: steps)
            users[item.id] = cat
            targets[cat] = item.id
            free.removeAll { $0.id == cat }
        }
        func unused(_ kind: ItemKind) -> [Item] {
            items.filter { $0.kind == kind && users[$0.id] == nil && $0.hangsFrom == nil }
        }
        func distance(_ c: ItemPet, _ it: Item) -> CGFloat {
            hypot(c.position.x - it.position.x, c.position.y - it.position.y)
        }
        func nearest(_ list: [Item], to c: ItemPet) -> Item? {
            list.filter { $0.screen == c.screen }.min { distance(c, $0) < distance(c, $1) }
        }
        let calm = { (c: ItemPet) in !c.isMoving && c.activity == nil }

        // Bowls: hungriest cat first (below 50, dozing ones included: hunger wakes them), nearest bowl with food.
        let hungry = cats.filter { ($0.isFree || $0.isDozing) && $0.fullness < Self.hungryBelow }
            .sorted { $0.fullness < $1.fullness }
        let food = { items.filter { $0.kind.holdsFood && $0.hasFood && self.users[$0.id] == nil } }
        for cat in hungry {
            guard let bowl = nearest(food(), to: cat) else { continue }
            take(cat.id, bowl, [.goToItem(bowl.kind, .walk), .eatFromBowl])
        }

        // Water: now and then a calm cat goes for a drink at the nearest water bowl.
        if roll(chances.drink) {
            let water = items.filter { $0.hasWater && $0.portions > 0 && self.users[$0.id] == nil }
            let drinkers = free.filter { calm($0) && nearest(water, to: $0) != nil }
            if let cat = drinkers.randomElement(using: &rng), let bowl = nearest(water, to: cat) {
                take(cat.id, bowl, [.goToItem(bowl.kind, .walk), .eatFromBowl])
            }
        }

        // Thrown balls: the two nearest lively cats run after each; the nearest kicks it.
        let wasThrown = thrown
        thrown = []
        for ball in items where ball.kind == .ball && ball.hangsFrom == nil && wasThrown.contains(ball.id) {
            let chasers = free.filter { $0.screen == ball.screen && $0.mood != .sluggish }
                .sorted { distance($0, ball) < distance($1, ball) }.prefix(2)
            for (i, cat) in chasers.enumerated() {
                if i == 0, users[ball.id] == nil {
                    take(cat.id, ball, [.wait(1.2), .goToItem(.ball, .run), .kickBall])
                } else {
                    out[cat.id] = Script(kind: nil, partner: nil, steps: [.wait(1.2), .goToItem(.ball, .run)])
                    targets[cat.id] = ball.id
                    free.removeAll { $0.id == cat.id }
                }
            }
        }

        // Balls: now and then a lively, calm cat plays with one (and maybe chases it once more).
        for ball in unused(.ball) where !rollingBalls.contains(ball.id) && roll(chances.ball) {
            let players = free.filter { $0.screen == ball.screen && calm($0) && $0.mood != .sluggish }
            let happy = players.filter { $0.mood == .happy }
            if let cat = (happy.isEmpty ? players : happy).randomElement(using: &rng) {
                var steps: [ScriptStep] = [.goToItem(.ball, .walk), .kickBall]
                if roll(0.5) { steps += [.wait(1.5), .goToItem(.ball, .run), .kickBall] }
                take(cat.id, ball, steps)
            }
        }

        // Beds: a nap that just started moves onto the nearest free bed.
        for cat in free where cat.activity == "nap" {
            guard let start = cat.activityStartedAt, napsSeen[cat.id] != start,
                  now.timeIntervalSince(start) < Self.napWindow else { continue }
            napsSeen[cat.id] = start
            guard let bed = nearest(unused(.bed), to: cat),
                  roll(cat.mood == .sluggish ? chances.bedFromNapSluggish : chances.bedFromNap) else { continue }
            let rest = BedRoutine.plan(sluggish: cat.mood == .sluggish, using: &rng)
            take(cat.id, bed, [.goToItem(.bed, .walk)] + rest.map(ScriptStep.onBed))
        }

        // A ball hanging from a cat tree: now and then a calm, lively cat bats at it.
        for ball in items where ball.kind == .ball && users[ball.id] == nil && roll(chances.yarn) {
            guard let tree = ball.hangsFrom, items.contains(where: { $0.id == tree }), users[tree] == nil,
                  let cat = free.filter({ $0.screen == ball.screen && calm($0) && $0.mood != .sluggish })
                    .randomElement(using: &rng) else { continue }
            let bats = ScriptStep.batYarn(Int.random(in: Self.yarnBats, using: &rng))
            if ball.hangSpot.batFromShelf {
                // Up on the shelf, facing the ball on its left; back down after.
                take(cat.id, ball, [.goToItem(.catTree, .walk), .climb(.upToShelf), .face(.left), bats, .climb(.down)])
            } else {
                take(cat.id, ball, [.goToItem(.ball, .walk), bats])
            }
            users[tree] = cat.id
        }

        // Cat trees: now and then a calm cat that isn't sluggish scratches one or climbs it.
        for tree in unused(.catTree) where roll(chances.tree) {
            if let cat = free.filter({ $0.screen == tree.screen && calm($0) && $0.mood != .sluggish })
                .randomElement(using: &rng) {
                take(cat.id, tree, TreeRoutine.plan(using: &rng))
            }
        }

        // Boxes: now and then a calm cat sits in one.
        for box in unused(.box) where roll(chances.box) {
            if let cat = free.filter({ $0.screen == box.screen && calm($0) }).randomElement(using: &rng) {
                take(cat.id, box, [.goToItem(.box, .walk),
                                   .sitInBox(TimeInterval.random(in: Self.boxSeconds, using: &rng))])
            }
        }
        return out
    }

    private func roll(_ p: Double) -> Bool { p >= 1 || (p > 0 && Double.random(in: 0..<1, using: &rng) < p) }
}
