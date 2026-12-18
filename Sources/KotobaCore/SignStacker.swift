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
        /// Never lifted and placed before the others (a quiz card: it must stay readable).
        public let pinned: Bool

        public init(id: Int, origin: CGPoint, width: CGFloat, signHeight: CGFloat, pinned: Bool = false) {
            self.id = id
            self.origin = origin
            self.width = width
            self.signHeight = signHeight
            self.pinned = pinned
        }
    }

    /// Lift (points above the cat's head) for every item; pinned signs first, then lower cats.
    /// A lift never takes cat + lift + sign past `maxHeight` (the walker view's height): when
    /// there is no room left the sign overlaps instead of being cut off.
    public static func lifts(_ items: [Item], catHeight: CGFloat, gap: CGFloat = 4,
                             maxHeight: CGFloat = .infinity) -> [Int: CGFloat] {
        let ordered = items.sorted {
            if $0.pinned != $1.pinned { return $0.pinned }
            return ($0.origin.y, $0.origin.x) < ($1.origin.y, $1.origin.x)
        }
        var placed: [CGRect] = []
        var result: [Int: CGFloat] = [:]
        for item in ordered {
            let base = item.origin.y + catHeight
            var rect = CGRect(x: item.origin.x, y: base, width: item.width, height: item.signHeight)
            // Each move only goes up, past a placed sign, so this ends.
            while !item.pinned, let hit = placed.first(where: { $0.intersects(rect) }) {
                rect.origin.y = hit.maxY + gap
            }
            let room = max(0, maxHeight - catHeight - item.signHeight)
            rect.origin.y = min(rect.origin.y, base + room)
            placed.append(rect)
            result[item.id] = rect.minY - base
        }
        return result
    }
}
