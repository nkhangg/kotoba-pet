import CoreGraphics
import Foundation

public enum ItemKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case bowl, ball, bed, box, feeder, fountain, catTree

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .bowl: return "Bát ăn"
        case .ball: return "Cuộn len"
        case .bed: return "Nệm"
        case .box: return "Hộp"
        case .feeder: return "Máy cho ăn"
        case .fountain: return "Tháp nước"
        case .catTree: return "Trụ cào"
        }
    }

    /// Cats eat from it (bowl, feeder); it also talks in a bubble.
    public var holdsFood: Bool { self == .bowl || self == .feeder }
    /// Talks in a bubble (bowls, feeder, fountain).
    public var talks: Bool { holdsFood || self == .fountain }
}

/// Where on the cat tree a ball hangs: under the shelf, or under the perch on either side of the
/// post. The one on the left hangs above the shelf: cats bat it from up there.
public enum HangSpot: String, Codable, CaseIterable, Sendable {
    case underShelf, perchRight, perchLeft

    public var batFromShelf: Bool { self == .perchLeft }

    public var name: String {
        switch self {
        case .underShelf: return "dưới tầng giữa"
        case .perchRight: return "trên, bên phải"
        case .perchLeft: return "trên, bên trái"
        }
    }
}

public struct BowlContents: Codable, Equatable, Sendable {
    public var foodID: String
    public var portions: Int
}

public enum FillResult: Equatable, Sendable {
    case filled, full, otherFood
}

/// A placed item: which screen (index into the flock's screens, 0 = home), and its origin
/// (bottom-left, overlay coordinates). A bowl also holds food or water. Several of a kind may be out.
public struct Item: Codable, Equatable, Sendable, Identifiable {
    public static let bowlCapacity = 5
    /// At most this many of one kind on screen.
    public static let maxPerKind = 10

    public let id: String
    public let kind: ItemKind
    public var screen: Int
    public var position: CGPoint
    public var bowl: BowlContents?
    /// Feeder: the food it refills itself with from the bag (nil: switched off).
    public var feederFood: String?
    /// Ball: the cat tree it hangs from (nil: loose on the floor).
    public var hangsFrom: String?
    /// Ball: which hook on the tree it hangs from.
    public var hangSpot: HangSpot = .underShelf
    /// Ball: bats taken while hanging; past `tugsBeforeLoose` each one may snap the string.
    public var tugs = 0

    public static let tugsBeforeLoose = 8
    public static let snapChance = 0.15

    public init(kind: ItemKind, screen: Int = 0, position: CGPoint, id: String = UUID().uuidString) {
        self.id = id
        self.kind = kind
        self.screen = screen
        self.position = position
    }

    private enum CodingKeys: String, CodingKey { case id, kind, screen, position, bowl, feederFood, hangsFrom, hangSpot, tugs }

    /// Files from before several items of a kind have no ids.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        kind = try c.decode(ItemKind.self, forKey: .kind)
        screen = try c.decode(Int.self, forKey: .screen)
        position = try c.decode(CGPoint.self, forKey: .position)
        bowl = try c.decodeIfPresent(BowlContents.self, forKey: .bowl)
        feederFood = try c.decodeIfPresent(String.self, forKey: .feederFood)
        hangsFrom = try c.decodeIfPresent(String.self, forKey: .hangsFrom)
        tugs = try c.decodeIfPresent(Int.self, forKey: .tugs) ?? 0
        hangSpot = (try? c.decodeIfPresent(HangSpot.self, forKey: .hangSpot)) ?? .underShelf
    }

    /// Feeder: how many portions of its food it takes from the bag now: to the brim once it is
    /// empty, none while it still has some (or no food is chosen).
    public var feederWants: Int {
        guard kind == .feeder, feederFood != nil, portions == 0 else { return 0 }
        return Self.bowlCapacity
    }

    /// A cat bats the hanging ball (`roll` in 0..<1). Returns true when the string snaps: the
    /// ball is loose again.
    public mutating func tug(roll: Double) -> Bool {
        guard hangsFrom != nil else { return false }
        tugs += 1
        guard tugs >= Self.tugsBeforeLoose, roll < Self.snapChance else { return false }
        hangsFrom = nil
        tugs = 0
        return true
    }

    /// A fountain is always full.
    public var portions: Int { kind == .fountain ? Self.bowlCapacity : bowl?.portions ?? 0 }
    /// A bowl with water in it, or a fountain.
    public var hasWater: Bool { kind == .fountain || bowl?.foodID == FoodCatalog.water.id }
    /// A bowl with something to eat in it.
    public var hasFood: Bool { portions > 0 && !hasWater }

    /// One more portion, only of the food already in the bowl. Water fills the bowl to the brim.
    @discardableResult
    public mutating func fill(_ food: Food) -> FillResult {
        guard kind.holdsFood else { return .full }
        if food.isDrink {
            if let current = bowl, current.foodID != food.id { return .otherFood }
            guard portions < Self.bowlCapacity else { return .full }
            bowl = BowlContents(foodID: food.id, portions: Self.bowlCapacity)
            return .filled
        }
        guard let current = bowl else {
            bowl = BowlContents(foodID: food.id, portions: 1)
            return .filled
        }
        guard current.foodID == food.id else { return .otherFood }
        guard current.portions < Self.bowlCapacity else { return .full }
        bowl?.portions += 1
        return .filled
    }

    /// Takes one portion out; the bowl is empty (nil) after the last.
    public mutating func takePortion() -> Food? {
        if kind == .fountain { return FoodCatalog.water }      // never runs dry
        guard let current = bowl, current.portions > 0, let food = FoodCatalog.food(id: current.foodID) else { return nil }
        bowl = current.portions > 1 ? BowlContents(foodID: current.foodID, portions: current.portions - 1) : nil
        return food
    }
}
