import Foundation

public enum Mood: String, Sendable {
    case happy, normal, hungry
}

public enum FeedResult: Equatable, Sendable {
    case ate, full
}

/// One cat's fullness (0–100), stored with the moment it was measured. It drops 5 points an
/// hour, also while the app is closed, and never below 0.
public struct CatNeeds: Codable, Equatable, Sendable {
    public static let maxFullness: Double = 100
    public static let startFullness: Double = 60
    public static let dropPerHour: Double = 5
    public static let happyFrom: Double = 70
    public static let hungryBelow: Double = 30
    /// From here the cat counts as full and refuses food.
    public static let fullFrom: Double = 99

    public private(set) var fullness: Double
    public private(set) var at: Date

    public init(fullness: Double = CatNeeds.startFullness, at: Date) {
        self.fullness = min(Self.maxFullness, max(0, fullness))
        self.at = at
    }

    public func fullness(at now: Date) -> Double {
        let hours = max(0, now.timeIntervalSince(at)) / 3600
        return max(0, fullness - hours * Self.dropPerHour)
    }

    public func mood(at now: Date) -> Mood {
        let f = fullness(at: now)
        if f >= Self.happyFrom { return .happy }
        if f < Self.hungryBelow { return .hungry }
        return .normal
    }

    public mutating func feed(_ food: Food, now: Date) -> FeedResult {
        let current = fullness(at: now)
        guard current < Self.fullFrom else { return .full }
        fullness = min(Self.maxFullness, current + food.fullness)
        at = now
        return .ate
    }
}
