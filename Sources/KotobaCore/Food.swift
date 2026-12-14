import Foundation

/// Something a cat can eat. Dropped by correct quiz answers, kept in the shared bag.
public struct Food: Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    /// Placeholder picture until real art arrives.
    public let emoji: String
    /// Relative drop chance.
    public let weight: Int
    /// Fullness points added when eaten.
    public let fullness: Double
    /// Special treat: the cat celebrates while eating it.
    public let isTreat: Bool
}

/// Every food and its drop chance. Add a food or change its picture here only.
public enum FoodCatalog {
    public static let all: [Food] = [
        Food(id: "kibble", name: "Hạt", emoji: "🌰", weight: 80, fullness: 15, isTreat: false),
        Food(id: "fish", name: "Cá khô", emoji: "🐟", weight: 17, fullness: 30, isTreat: false),
        Food(id: "soup", name: "Súp thưởng", emoji: "🍲", weight: 3, fullness: 60, isTreat: true),
    ]

    public static var totalWeight: Int { all.reduce(0) { $0 + $1.weight } }

    public static func food(id: String) -> Food? { all.first { $0.id == id } }

    /// A random drop. `pick(n)` returns a number in 0..<n.
    public static func roll(pick: (Int) -> Int = { Int.random(in: 0..<$0) }) -> Food {
        var r = pick(totalWeight)
        for food in all {
            if r < food.weight { return food }
            r -= food.weight
        }
        return all[0]
    }
}
