import Foundation

/// A move between the cat tree's levels: climb the post up to the shelf, jump up to the perch on
/// top, jump back down to the floor.
public enum TreeMove: Equatable, Sendable {
    case upToShelf, upToTop, down

    public var seconds: TimeInterval {
        switch self {
        case .upToShelf: return 2.4
        case .upToTop: return 0.6
        case .down: return 0.7
        }
    }
}

/// A visit to the cat tree: scratch the post, or (now and then after a scratch) climb to the
/// shelf, jump onto the perch, sit up there looking around or nap, and jump back down.
/// Pure: randomness injected.
public enum TreeRoutine {
    public static let scratchSeconds: ClosedRange<TimeInterval> = 3...5
    public static let warmUpSeconds: ClosedRange<TimeInterval> = 1.5...2.5
    public static let shelfPause: TimeInterval = 0.6
    public static let lookSeconds: ClosedRange<TimeInterval> = 6...12
    public static let climbChance = 0.65
    public static let napChance = 0.4

    public static func plan(using rng: inout some RandomNumberGenerator) -> [ScriptStep] {
        var steps: [ScriptStep] = [.goToItem(.catTree, .walk)]
        guard Double.random(in: 0..<1, using: &rng) < climbChance else {
            return steps + [.scratchPost(.random(in: scratchSeconds, using: &rng))]
        }
        if Bool.random(using: &rng) { steps.append(.scratchPost(.random(in: warmUpSeconds, using: &rng))) }
        steps += [.climb(.upToShelf), .wait(shelfPause), .climb(.upToTop)]
        if Double.random(in: 0..<1, using: &rng) < napChance {
            steps += BedRoutine.plan(sluggish: false, using: &rng).map(ScriptStep.onBed)
        } else {
            steps.append(.play(SpriteAnimator.idle, .random(in: lookSeconds, using: &rng)))
        }
        steps.append(.climb(.down))
        return steps
    }
}
