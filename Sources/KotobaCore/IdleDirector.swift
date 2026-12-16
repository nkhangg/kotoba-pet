import Foundation

/// Something the cat does while resting: a few clips played back to back.
public struct PetActivity: Sendable {
    public struct Step: Sendable {
        public let clip: SpriteClip
        public let seconds: TimeInterval
    }
    public let name: String
    public let weight: Int
    public let steps: [Step]
    public var length: TimeInterval { steps.reduce(0) { $0 + $1.seconds } }

    init(_ name: String, weight: Int, _ steps: [(SpriteClip, TimeInterval)]) {
        self.name = name
        self.weight = weight
        self.steps = steps.map { Step(clip: $0.0, seconds: $0.1) }
    }
}

/// Picks random idle activities while the cat rests, so it is not just sitting there.
/// While an activity plays, `holdsWalk` asks the walker to wait for it to finish.
public final class IdleDirector {
    /// Sit for a moment after stopping before doing anything.
    public static let firstDelay: ClosedRange<TimeInterval> = 1...3
    /// Gap between activities while the rest goes on.
    public static let gap: ClosedRange<TimeInterval> = 3...7
    public static let napLength: ClosedRange<TimeInterval> = 15...25
    public static var maxActivityLength: TimeInterval { 2 + napLength.upperBound }

    private var rng: any RandomNumberGenerator
    private var current: (activity: PetActivity, start: Date)?
    private var nextAt: Date?
    private var lastName: String?
    /// Happy cats play more; hungry cats lie down and nap, and never jump around.
    public var mood: Mood = .normal

    public init(rng: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        self.rng = rng
    }

    public var holdsWalk: Bool { current != nil }
    public var currentName: String? { current?.activity.name }
    public var currentStart: Date? { current?.start }
    public var currentEnd: Date? { current.map { $0.start.addingTimeInterval($0.activity.length) } }

    /// The clip to show now, or nil for the default sit (or while moving).
    public func update(now: Date, resting: Bool, facing: Facing) -> SpriteClip? {
        guard resting else {
            current = nil
            nextAt = nil
            return nil
        }
        if let (activity, start) = current {
            var t = now.timeIntervalSince(start)
            for step in activity.steps {
                if t < step.seconds { return step.clip }
                t -= step.seconds
            }
            current = nil
            nextAt = now.addingTimeInterval(TimeInterval.random(in: Self.gap, using: &rng))
            return nil
        }
        guard let next = nextAt else {
            nextAt = now.addingTimeInterval(TimeInterval.random(in: Self.firstDelay, using: &rng))
            return nil
        }
        guard now >= next else { return nil }
        let activity = pick(facing: facing)
        current = (activity, now)
        lastName = activity.name
        return activity.steps.first?.clip
    }

    private func pick(facing: Facing) -> PetActivity {
        let options = Self.catalog(facing: facing, napSeconds: TimeInterval.random(in: Self.napLength, using: &rng),
                                   sleepVariant: Int.random(in: 0..<5, using: &rng))
            .filter { $0.name != lastName }
        let weights = options.map { Self.weight(of: $0, mood: mood) }
        var roll = Int.random(in: 0..<max(1, weights.reduce(0, +)), using: &rng)
        for (option, weight) in zip(options, weights) {
            if roll < weight { return option }
            roll -= weight
        }
        return options[0]
    }

    public static func weight(of activity: PetActivity, mood: Mood) -> Int {
        switch mood {
        case .normal:
            return activity.weight
        case .happy:
            return ["jump", "hindLegs", "meow", "swipe"].contains(activity.name) ? activity.weight * 3 : activity.weight
        case .sluggish:
            if ["nap", "lie"].contains(activity.name) { return activity.weight * 3 }
            return ["jump", "hindLegs", "swipe"].contains(activity.name) ? 0 : activity.weight
        }
    }

    /// All activities. Rows are from the sprite pack; sideways ones face the last walk direction.
    public static func catalog(facing: Facing, napSeconds: TimeInterval = 20, sleepVariant: Int = 0) -> [PetActivity] {
        let left = facing == .left
        func side(_ l: Int, _ r: Int) -> Int { left ? l : r }
        let lie = SpriteAnimator.lie(facing)
        let sleepRows = [(44, 45), (48, 49), (50, 51), (52, 53), (54, 55)]
        let (sl, sr) = sleepRows[max(0, min(sleepVariant, sleepRows.count - 1))]
        let sleep = SpriteClip(row: side(sl, sr), frames: 2, fps: 1)
        return [
            PetActivity("lick", weight: 4, [(SpriteAnimator.lickPaw, 3)]),
            PetActivity("scratch", weight: 3, [(SpriteClip(row: 17, frames: 8, fps: 10), 2.4)]),
            PetActivity("yawn", weight: 3, [(SpriteClip(row: 43, frames: 7, fps: 7, loops: false), 1.6)]),
            PetActivity("meow", weight: 3, [(SpriteClip(row: 14, frames: 3, fps: 5), 1.8)]),
            PetActivity("swipe", weight: 3, [(SpriteAnimator.swipe(facing), 1.2)]),
            PetActivity("stand", weight: 2, [(SpriteClip(row: side(25, 26), frames: 5, fps: 6), 3)]),
            PetActivity("eat", weight: 2, [(SpriteClip(row: side(58, 59), frames: 10, fps: 8), 3.75)]),
            PetActivity("lie", weight: 3, [(lie, 5), (SpriteClip(row: 13, frames: 8, fps: 8), 2), (lie, 4)]),
            PetActivity("nap", weight: 2, [(lie, 2), (sleep, napSeconds)]),
            PetActivity("hiss", weight: 1, [(SpriteAnimator.hiss(facing), 1.5)]),
            PetActivity("jump", weight: 2, [(SpriteAnimator.jump(facing), 0.8)]),
            PetActivity("hindLegs", weight: 1, [(SpriteAnimator.hindLegs, 2)]),
            PetActivity("lookBack", weight: 2, [(SpriteClip(row: 20, frames: 5, fps: 6), 3)]),
            PetActivity("sitSide", weight: 3, [(SpriteAnimator.sitSide(facing), 4)]),
        ]
    }
}
