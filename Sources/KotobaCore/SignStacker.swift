import CoreGraphics

/// Signs of nearby cats stack upward instead of overlapping. A sign is lifted only when it
/// really overlaps an already placed sign (both axes): cats far apart vertically never push
/// each other's sign up.
public enum SignStacker {
    public struct Item: Sendable {
        public let id: Int
        /// The cat's origin (bottom-left), in overlay coordinates (y up).
        public let origin: CGPoint
        /// Width of the sign.
        public let width: CGFloat
        public let signHeight: CGFloat

        public init(id: Int, origin: CGPoint, width: CGFloat, signHeight: CGFloat) {
            self.id = id
            self.origin = origin
            self.width = width
            self.signHeight = signHeight
        }
    }

    /// Lift (points above the cat's head) for every item; lower cats are placed first.
    public static func lifts(_ items: [Item], catHeight: CGFloat, gap: CGFloat = 4) -> [Int: CGFloat] {
        let ordered = items.sorted { ($0.origin.y, $0.origin.x) < ($1.origin.y, $1.origin.x) }
        var placed: [CGRect] = []
        var result: [Int: CGFloat] = [:]
        for item in ordered {
            let base = item.origin.y + catHeight
            var rect = CGRect(x: item.origin.x, y: base, width: item.width, height: item.signHeight)
            // Each move only goes up, past a placed sign, so this ends.
            while let hit = placed.first(where: { $0.intersects(rect) }) {
                rect.origin.y = hit.maxY + gap
            }
            placed.append(rect)
            result[item.id] = rect.minY - base
        }
        return result
    }
}
