import CoreGraphics
import Foundation

/// Recognises petting: the mouse moving back and forth over a cat. Fed the mouse x (any
/// coordinates) at the hover poll rate while it is over the cat; `reset` when it leaves.
/// Two finished strokes plus a third under way, each at least `minStroke` long and close
/// together in time, count as petting; it keeps firing every two strokes while it goes on.
public struct StrokeDetector: Sendable {
    public static let minStroke: CGFloat = 12
    /// Strokes older than this are forgotten.
    public static let window: TimeInterval = 1.5
    /// A pause this long starts over (slow sweeps are not petting).
    public static let maxGap: TimeInterval = 0.5

    private var last: (x: CGFloat, at: Date)?
    private var direction: CGFloat = 0
    private var travelled: CGFloat = 0
    private var strokes: [Date] = []

    public init() {}

    public mutating func reset() {
        last = nil
        direction = 0
        travelled = 0
        strokes = []
    }

    /// True when this sample completes a petting gesture.
    public mutating func feed(x: CGFloat, now: Date) -> Bool {
        guard let prev = last else {
            last = (x, now)
            return false
        }
        if now.timeIntervalSince(prev.at) > Self.maxGap {
            reset()
            last = (x, now)
            return false
        }
        let dx = x - prev.x
        guard abs(dx) >= 0.5 else {
            last = (prev.x, now)
            return false
        }
        last = (x, now)
        let dir: CGFloat = dx > 0 ? 1 : -1
        if dir == direction {
            travelled += abs(dx)
        } else {
            if travelled >= Self.minStroke { strokes.append(now) }
            direction = dir
            travelled = abs(dx)
        }
        strokes.removeAll { now.timeIntervalSince($0) > Self.window }
        guard strokes.count >= 2, travelled >= Self.minStroke else { return false }
        strokes = []
        return true
    }
}
