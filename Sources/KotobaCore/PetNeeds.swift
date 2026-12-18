import Foundation

/// How the cat behaves, from its happiness (Vui).
public enum Mood: String, Sendable {
    case happy, normal, sluggish
}

public enum FeedResult: Equatable, Sendable {
    case ate, full
}

/// Things that change a cat's happiness.
public enum HappinessEvent: Equatable, Sendable {
    case wrongAnswer, timedOut, ate(Food), drank, kickedBall, rested, petted, playedWand, climbed
    /// Poked over and over until it got angry.
    case annoyed

    public var amount: Double {
        switch self {
        case .wrongAnswer: return -10
        case .timedOut: return -5
        case .ate(let food): return food.isTreat ? 15 : 5
        case .drank: return 3
        case .kickedBall: return 8
        case .rested: return 5
        case .petted: return 2
        case .playedWand: return 5
        case .climbed: return 6
        case .annoyed: return -5
        }
    }
}

/// One cat's fullness (No) and happiness (Vui), stored with the moment they were measured.
/// Fullness drops 5 an hour; while it is below 30 happiness drops 4 an hour. Both also while
/// the app is closed, never below 0.
public struct PetNeeds: Codable, Equatable, Sendable {
    public static let maxFullness: Double = 100
    public static let startFullness: Double = 60
    public static let dropPerHour: Double = 5
    /// Fullness below this is hungry.
    public static let hungryBelow: Double = 30
    /// From here the cat counts as full and refuses food.
    public static let fullFrom: Double = 99
    public static let maxHappiness: Double = 100
    public static let happinessDropPerHungryHour: Double = 4
    /// Happiness thresholds for `Mood`.
    public static let happyFrom: Double = 70
    public static let sluggishBelow: Double = 30

    public private(set) var fullness: Double
    public private(set) var happiness: Double
    public private(set) var at: Date

    public init(fullness: Double = PetNeeds.startFullness, happiness: Double = PetNeeds.maxHappiness, at: Date) {
        self.fullness = min(Self.maxFullness, max(0, fullness))
        self.happiness = min(Self.maxHappiness, max(0, happiness))
        self.at = at
    }

    private enum CodingKeys: String, CodingKey { case fullness, happiness, at }

    /// Files written before happiness existed have none: those cats start happy.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fullness = try c.decode(Double.self, forKey: .fullness)
        happiness = try c.decodeIfPresent(Double.self, forKey: .happiness) ?? Self.maxHappiness
        at = try c.decode(Date.self, forKey: .at)
    }

    public func fullness(at now: Date) -> Double {
        let hours = max(0, now.timeIntervalSince(at)) / 3600
        return max(0, fullness - hours * Self.dropPerHour)
    }

    /// Hours since `at` spent below `hungryBelow` (fullness falls linearly, so this is exact).
    private func hungryHours(until now: Date) -> Double {
        let hours = max(0, now.timeIntervalSince(at)) / 3600
        let untilHungry = max(0, (fullness - Self.hungryBelow) / Self.dropPerHour)
        return max(0, hours - untilHungry)
    }

    public func happiness(at now: Date) -> Double {
        max(0, happiness - hungryHours(until: now) * Self.happinessDropPerHungryHour)
    }

    public func isHungry(at now: Date) -> Bool { fullness(at: now) < Self.hungryBelow }

    public func mood(at now: Date) -> Mood {
        let h = happiness(at: now)
        if h >= Self.happyFrom { return .happy }
        if h < Self.sluggishBelow { return .sluggish }
        return .normal
    }

    public mutating func feed(_ food: Food, now: Date) -> FeedResult {
        let current = fullness(at: now)
        guard current < Self.fullFrom else { return .full }
        settle(now)
        fullness = min(Self.maxFullness, current + food.fullness)
        return .ate
    }

    public mutating func apply(_ event: HappinessEvent, now: Date) {
        settle(now)
        happiness = min(Self.maxHappiness, max(0, happiness + event.amount))
    }

    /// Bakes the decay up to `now` into the stored values.
    private mutating func settle(_ now: Date) {
        let f = fullness(at: now), h = happiness(at: now)
        fullness = f
        happiness = h
        at = now
    }
}
