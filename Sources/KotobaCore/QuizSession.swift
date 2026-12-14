import Foundation

public enum QuizPhase: Equatable, Sendable {
    case asking, correct, wrong(chosen: Int), timedOut
}

/// One running quiz: waits `timeout` seconds for an answer, then keeps the result on screen
/// for `resultHold` seconds.
public final class QuizSession {
    public static let resultHold: TimeInterval = 3

    public let quiz: Quiz
    public let startedAt: Date
    public let timeout: TimeInterval
    public private(set) var phase: QuizPhase = .asking
    public private(set) var resolvedAt: Date?

    public init(quiz: Quiz, now: Date, timeout: TimeInterval) {
        self.quiz = quiz
        startedAt = now
        self.timeout = timeout
    }

    public func remaining(now: Date) -> TimeInterval {
        guard phase == .asking else { return 0 }
        return max(0, timeout - now.timeIntervalSince(startedAt))
    }

    public func tick(now: Date) {
        guard phase == .asking, now.timeIntervalSince(startedAt) >= timeout else { return }
        phase = .timedOut
        resolvedAt = startedAt.addingTimeInterval(timeout)
    }

    /// The user's choice. Ignored (nil) once there is a result, the time is up or the index is invalid.
    @discardableResult
    public func answer(_ index: Int, now: Date) -> QuizPhase? {
        tick(now: now)
        guard phase == .asking, quiz.choices.indices.contains(index) else { return nil }
        phase = index == quiz.correctIndex ? .correct : .wrong(chosen: index)
        resolvedAt = now
        return phase
    }

    /// The result has been shown long enough.
    public func isFinished(now: Date) -> Bool {
        tick(now: now)
        guard let resolvedAt else { return false }
        return now.timeIntervalSince(resolvedAt) >= Self.resultHold
    }
}

/// At most one quiz in the whole flock.
public final class QuizDesk {
    public private(set) var slot: Int?
    public private(set) var session: QuizSession?

    public init() {}

    public func session(for slot: Int) -> QuizSession? { self.slot == slot ? session : nil }

    /// Starts a quiz about `word` on `slot` when none is running and `roll` (0..<1) is below `chance`.
    @discardableResult
    public func maybeStart(slot: Int, word: VocabWord, in set: VocabSet, chance: Double,
                           timeout: TimeInterval, now: Date, roll: Double = Double.random(in: 0..<1),
                           pick: (Int) -> Int = { Int.random(in: 0..<$0) }) -> Bool {
        guard session == nil, roll < chance,
              let quiz = QuizMaker.make(for: word, in: set, pick: pick) else { return false }
        self.slot = slot
        session = QuizSession(quiz: quiz, now: now, timeout: timeout)
        return true
    }

    /// Drops the running quiz; returns its slot.
    @discardableResult
    public func cancel() -> Int? {
        let ended = slot
        slot = nil
        session = nil
        return ended
    }

    /// Clears a quiz whose result has been shown long enough; returns its slot.
    public func finishIfDone(now: Date) -> Int? {
        guard let session, session.isFinished(now: now) else { return nil }
        return cancel()
    }
}
