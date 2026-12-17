import Foundation

/// What a bowl or feeder says in its bubble. Pure: events in, a line out.
public enum ItemChatter {
    public enum Event: Equatable, Sendable {
        /// The user filled it (or chose the feeder's food): `portions` of `food` now.
        case filled(food: String, portions: Int)
        /// The feeder took `portions` from the bag by itself.
        case refilled(food: String, portions: Int, bagLeft: Int)
        /// A cat ate (or drank); `left` portions remain.
        case eaten(left: Int, water: Bool)
        /// Nothing left in it.
        case empty(water: Bool)
        /// The feeder wanted to refill but the bag has none of its food.
        case bagEmpty(food: String)
        /// The feeder has no food chosen.
        case feederOff
        /// The fountain was put out.
        case fountainPlaced
        /// A cat drank from the fountain.
        case fountainDrunk
    }

    /// Seconds between reminders from an empty bowl or feeder.
    public static let remindEvery: TimeInterval = 180
    /// How long a bubble stays.
    public static let bubbleSeconds: TimeInterval = 4

    public static func line(_ event: Event, pick: (Int) -> Int = { Int.random(in: 0..<$0) }) -> String {
        let lines: [String]
        switch event {
        case .filled(let food, let n):
            lines = ["Đầy \(n) phần \(food.lowercased())!", "Có \(food.lowercased()) rồi nè~"]
        case .refilled(let food, let n, let left):
            lines = ["Tự đổ thêm \(n) phần \(food.lowercased())~ (túi còn \(left))"]
        case .eaten(let left, let water):
            lines = left > 0 ? ["Còn \(left) phần\(water ? " nước" : "")"] : []
        case .empty(let water):
            lines = water ? ["Hết nước rồi!", "Khô queo…"] : ["Trống trơn rồi~", "Hết sạch!", "Đổ đồ ăn đi~"]
        case .bagEmpty(let food):
            lines = ["Túi hết \(food.lowercased()) rồi!", "Không còn \(food.lowercased()) để đổ…"]
        case .fountainPlaced:
            lines = ["Róc rách~ nước sạch đây!", "Nước mát luôn đầy nè~"]
        case .fountainDrunk:
            lines = ["Mát lạnh chưa~", "Uống nhiều nước nha!", "Róc rách~"]
        case .feederOff:
            lines = ["Chọn món cho tui đi~", "Bấm vào tui để chọn món nè"]
        }
        guard !lines.isEmpty else { return "" }
        return lines[pick(lines.count)]
    }
}
