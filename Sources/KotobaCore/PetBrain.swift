import Foundation

public enum PetState: Equatable, Sendable {
    case idle, excited, talking, happy, poked(String), sleepy, celebrate
}

/// Decides the pet's mood from app events. Time is passed in for testability.
public final class PetBrain {
    public static let sleepAfter: TimeInterval = 600
    public static let phrases = ["がんばって！", "すごい！", "もう一回？", "にゃ〜"]

    public private(set) var state: PetState = .idle
    public private(set) var stateSince: Date

    private var transient: (state: PetState, until: Date)?
    private var talking = false
    private var celebrating = false
    private var lastInteraction: Date
    private let pick: (Int) -> Int

    public init(now: Date, pick: @escaping (Int) -> Int = { Int.random(in: 0..<$0) }) {
        lastInteraction = now
        stateSince = now
        self.pick = pick
    }

    /// Auto or manual word change. Does not count as interaction (won't wake a sleeping pet).
    public func wordChanged(now: Date) {
        if !isSleeping(now) { transient = (.excited, now.addingTimeInterval(0.6)) }
        recompute(now)
    }

    public func speakingStarted(now: Date) { talking = true; recompute(now) }
    public func speakingEnded(now: Date) { talking = false; recompute(now) }

    public func markedKnown(now: Date) {
        lastInteraction = now
        transient = (.happy, now.addingTimeInterval(1.2))
        recompute(now)
    }

    public func poked(now: Date) {
        lastInteraction = now
        let phrase = Self.phrases[pick(Self.phrases.count)]
        transient = (.poked(phrase), now.addingTimeInterval(2))
        recompute(now)
    }

    public func userInteracted(now: Date) {
        lastInteraction = now
        recompute(now)
    }

    public func setCelebrating(_ on: Bool, now: Date) {
        celebrating = on
        recompute(now)
    }

    public func tick(now: Date) { recompute(now) }

    private func isSleeping(_ now: Date) -> Bool {
        now.timeIntervalSince(lastInteraction) >= Self.sleepAfter
    }

    private func recompute(_ now: Date) {
        if let t = transient, now >= t.until { transient = nil }
        let next: PetState
        if let t = transient, case .poked = t.state {
            next = t.state
        } else if celebrating {
            next = .celebrate
        } else if talking {
            next = .talking
        } else if let t = transient {
            next = t.state
        } else {
            next = isSleeping(now) ? .sleepy : .idle
        }
        if next != state {
            state = next
            stateSince = now
        }
    }
}
