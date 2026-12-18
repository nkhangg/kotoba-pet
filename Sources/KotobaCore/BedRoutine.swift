import Foundation

/// What a cat does on a bed, one pose at a time.
public enum BedPose: Equatable, Hashable, Sendable {
    case lieDown
    /// Awake, settling in: a loaf that blinks, or grooming lying down.
    case loaf, groom
    /// Asleep: on its side, curled in a ball, tucked up, stretched out.
    case sleep, curl, tuck, sprawl
    case yawn

    public static let settling: [BedPose] = [.loaf, .groom]
    public static let sleeping: [BedPose] = [.sleep, .curl, .tuck, .sprawl]
}

public struct BedStep: Equatable, Sendable {
    public let pose: BedPose
    public let seconds: TimeInterval
    public init(_ pose: BedPose, _ seconds: TimeInterval) { self.pose = pose; self.seconds = seconds }
}

/// A rest on a bed: lie down, settle (loaf / groom), sleep in one or two poses (it turns over),
/// then wake with a yawn. Pure: randomness injected.
public enum BedRoutine {
    public static let lieDownSeconds: TimeInterval = 1.5
    public static let settleSeconds: ClosedRange<TimeInterval> = 3...5
    public static let sleepSeconds: ClosedRange<TimeInterval> = 14...22
    public static let sluggishSleepSeconds: ClosedRange<TimeInterval> = 22...34
    public static let yawnSeconds: TimeInterval = 2

    public static func plan(sluggish: Bool, using rng: inout some RandomNumberGenerator) -> [BedStep] {
        var steps = [BedStep(.lieDown, lieDownSeconds)]
        let settle = BedPose.settling.shuffled(using: &rng).prefix(Bool.random(using: &rng) ? 2 : 1)
        steps += settle.map { BedStep($0, .random(in: settleSeconds, using: &rng)) }
        let total = TimeInterval.random(in: sluggish ? sluggishSleepSeconds : sleepSeconds, using: &rng)
        let poses = BedPose.sleeping.shuffled(using: &rng).prefix(Bool.random(using: &rng) ? 2 : 1)
        let first = poses.count == 2 ? total * .random(in: 0.4...0.6, using: &rng) : total
        steps.append(BedStep(poses[poses.startIndex], first))
        if poses.count == 2 { steps.append(BedStep(poses[poses.startIndex + 1], total - first)) }
        steps.append(BedStep(.yawn, yawnSeconds))
        return steps
    }
}
