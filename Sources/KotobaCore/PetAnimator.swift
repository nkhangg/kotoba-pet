import Foundation

/// Hop motion layered on top of the sprite animation. `t` = absolute time (seconds), `elapsed` = time since state began.
public enum PetAnimator {
    public static func hopOffset(for state: PetState, elapsed: TimeInterval, t: TimeInterval) -> Double {
        switch state {
        case .excited:
            return hop(elapsed, duration: 0.6, height: 8)
        case .happy:
            return elapsed < 1.2 ? hop(elapsed.truncatingRemainder(dividingBy: 0.6), duration: 0.6, height: 8) : 0
        case .poked:
            return hop(elapsed, duration: 0.4, height: 10)
        case .quizzing:
            // A hop every few seconds so a waiting question is noticed.
            return hop(elapsed.truncatingRemainder(dividingBy: 4), duration: 0.6, height: 8)
        case .celebrate:
            return hop(t.truncatingRemainder(dividingBy: 0.5), duration: 0.5, height: 6)
        default:
            return 0
        }
    }

    static func hop(_ elapsed: TimeInterval, duration: Double, height: Double) -> Double {
        guard elapsed >= 0, elapsed < duration else { return 0 }
        return -sin(.pi * elapsed / duration) * height
    }
}
