import Foundation

public enum PetState: Equatable, Sendable {
    case idle, excited, talking, happy, poked(String), sleepy, celebrate
    /// Waiting for an answer to a quiz.
    case quizzing
    /// Eating food from the bag; `treat` for special food.
    case eating(treat: Bool)
    /// Already full: turns the food down.
    case refusing
    /// Being petted: flops down and rolls side to side.
    case loved
    /// Poked too often: hisses and swipes.
    case angry

    /// Direct reactions to the user: they win over everything else while they last.
    var isReaction: Bool {
        switch self {
        case .poked, .eating, .refusing, .loved, .angry: return true
        default: return false
        }
    }
}

/// Decides the pet's mood from app events. Time is passed in for testability.
public final class PetBrain {
    public static let sleepAfter: TimeInterval = 600
    public static let phrases = ["がんばって！", "すごい！", "もう一回？", "にゃ〜"]
    public static let eatSeconds: TimeInterval = 2
    public static let refuseSeconds: TimeInterval = 1.2
    /// How long a cat keeps rolling after the last stroke.
    public static let lovedSeconds: TimeInterval = 4
    /// This many pokes within `angerWindow` make the cat angry.
    public static let angerPokes = 4
    public static let angerWindow: TimeInterval = 4
    public static let angrySeconds: TimeInterval = 2.5
    /// After getting angry it stays cross this long: no petting, no food, a poke angers it again.
    public static let grumpySeconds: TimeInterval = 30

    public private(set) var state: PetState = .idle
    public private(set) var stateSince: Date

    private var transient: (state: PetState, until: Date)?
    private var talking = false
    private var celebrating = false
    private var quizzing = false
    private var resting = false
    private var lastInteraction: Date
    private var pokes: [Date] = []
    private var grumpyUntil = Date.distantPast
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

    /// Still cross after getting angry.
    public func isGrumpy(_ now: Date) -> Bool { now < grumpyUntil }

    /// A click on the cat. Returns true when this poke made it angry (too many in a row, or any
    /// while it is still cross).
    @discardableResult
    public func poked(now: Date) -> Bool {
        lastInteraction = now
        pokes = pokes.filter { now.timeIntervalSince($0) < Self.angerWindow } + [now]
        if isGrumpy(now) || pokes.count >= Self.angerPokes {
            pokes.removeAll()
            grumpyUntil = now.addingTimeInterval(Self.grumpySeconds)
            transient = (.angry, now.addingTimeInterval(Self.angrySeconds))
            recompute(now)
            return true
        }
        let phrase = Self.phrases[pick(Self.phrases.count)]
        transient = (.poked(phrase), now.addingTimeInterval(2))
        recompute(now)
        return false
    }

    /// A quiz is waiting on this cat. Starting one counts as interaction (wakes the cat).
    public func setQuizzing(_ on: Bool, now: Date) {
        quizzing = on
        if on { lastInteraction = now }
        recompute(now)
    }

    public func ate(treat: Bool, now: Date) {
        lastInteraction = now
        transient = (.eating(treat: treat), now.addingTimeInterval(Self.eatSeconds))
        recompute(now)
    }

    /// The mouse strokes the cat. Stroking again while it rolls keeps it rolling.
    /// Returns false when the cat is still cross and turns the petting down.
    @discardableResult
    public func stroked(now: Date) -> Bool {
        lastInteraction = now
        if isGrumpy(now) {
            if state != .refusing { refused(now: now) }
            return false
        }
        transient = (.loved, now.addingTimeInterval(Self.lovedSeconds))
        recompute(now)
        return true
    }

    public func refused(now: Date) {
        lastInteraction = now
        transient = (.refusing, now.addingTimeInterval(Self.refuseSeconds))
        recompute(now)
    }

    public func userInteracted(now: Date) {
        lastInteraction = now
        recompute(now)
    }

    /// The user put this cat to sleep (profile › Ngủ): it stays asleep, only reacting to the user.
    public func setResting(_ on: Bool, now: Date) {
        resting = on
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
        if let t = transient, t.state.isReaction {
            next = t.state
        } else if quizzing {
            next = .quizzing
        } else if resting {
            next = .sleepy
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
