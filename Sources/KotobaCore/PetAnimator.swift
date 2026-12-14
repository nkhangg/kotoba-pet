import Foundation

/// Pure animation math. `t` = absolute time (seconds), `elapsed` = time since state began.
public enum PetAnimator {
    public static let walkCycle: [PetFrame] = [.walk1, .walk2, .walk3, .walk4]

    public static func frame(for state: PetState, t: TimeInterval, isWalking: Bool = false) -> PetFrame {
        if isWalking && (state == .idle || state == .excited) {
            return walkCycle[Int(t * 8) % walkCycle.count]
        }
        switch state {
        case .idle:
            if t.truncatingRemainder(dividingBy: 4.0) < 0.15 { return .blink }
            if t.truncatingRemainder(dividingBy: 5.3) < 0.5 { return .tailFlick }
            return .idle
        case .excited, .happy, .poked:
            return .talk
        case .talking:
            return Int(t / 0.15) % 2 == 0 ? .talk : .idle
        case .sleepy:
            return .blink
        case .celebrate:
            return Int(t / 0.3) % 2 == 0 ? .talk : .tailFlick
        }
    }

    public static func hopOffset(for state: PetState, elapsed: TimeInterval, t: TimeInterval) -> Double {
        switch state {
        case .excited:
            return hop(elapsed, duration: 0.6, height: 8)
        case .happy:
            return elapsed < 1.2 ? hop(elapsed.truncatingRemainder(dividingBy: 0.6), duration: 0.6, height: 8) : 0
        case .poked:
            return hop(elapsed, duration: 0.4, height: 10)
        case .celebrate:
            return hop(t.truncatingRemainder(dividingBy: 0.5), duration: 0.5, height: 6)
        default:
            return 0
        }
    }

    public static func breathScale(for state: PetState, t: TimeInterval) -> Double {
        let period = state == .sleepy ? 5.0 : 3.0
        return 1 + 0.025 * sin(2 * .pi * t / period)
    }

    static func hop(_ elapsed: TimeInterval, duration: Double, height: Double) -> Double {
        guard elapsed >= 0, elapsed < duration else { return 0 }
        return -sin(.pi * elapsed / duration) * height
    }
}
