import CoreGraphics
import Foundation

public enum ItemKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case bowl, ball, bed, box

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .bowl: return "Bát ăn"
        case .ball: return "Cuộn len"
        case .bed: return "Nệm"
        case .box: return "Hộp"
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
/// (bottom-left, overlay coordinates). A bowl also holds food.
public struct Item: Codable, Equatable, Sendable {
    public static let bowlCapacity = 5

    public let kind: ItemKind
    public var screen: Int
    public var position: CGPoint
    public var bowl: BowlContents?

    public init(kind: ItemKind, screen: Int = 0, position: CGPoint) {
        self.kind = kind
        self.screen = screen
        self.position = position
    }

    public var portions: Int { bowl?.portions ?? 0 }

    /// One more portion; only of the food already in the bowl.
    @discardableResult
    public mutating func fill(_ food: Food) -> FillResult {
        guard kind == .bowl else { return .full }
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
        guard let current = bowl, current.portions > 0, let food = FoodCatalog.food(id: current.foodID) else { return nil }
        bowl = current.portions > 1 ? BowlContents(foodID: current.foodID, portions: current.portions - 1) : nil
        return food
    }
}
