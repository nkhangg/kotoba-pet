import Foundation

/// One word's place in the spaced review: its box (1…5) and when it should come back.
public struct ReviewCard: Codable, Equatable, Sendable {
    public var box: Int
    public var due: Date
    public init(box: Int, due: Date) {
        self.box = box
        self.due = due
    }
}

/// Leitner boxes for one vocab set. A word met for the first time goes into box 1; a right answer
/// moves it up a box (it comes back later and later), a wrong one or a timeout sends it back to box 1.
/// Words that are due come first; only `newPerDay` new words a day. Time and calendar are passed in.
public struct ReviewBook: Codable, Equatable, Sendable {
    /// How long a word waits in box 1…5 before it is due again.
    public static let intervals: [TimeInterval] = [10 * 60, 60 * 60, 24 * 3600, 3 * 24 * 3600, 7 * 24 * 3600]
    public static let maxBox = 5
    /// A word answered wrong comes back this soon.
    public static let retryAfter: TimeInterval = 3 * 60
    /// A due word that was shown but not asked comes back after this long.
    public static let snooze: TimeInterval = 10 * 60
    /// Box from which a word counts as learnt (due after 3 days or more).
    public static let learntBox = 4

    public private(set) var cards: [String: ReviewCard] = [:]
    /// Start of the day `newCount` counts for.
    public private(set) var newDay: Date?
    public private(set) var newCount = 0

    public init() {}

    public func card(_ id: String) -> ReviewCard? { cards[id] }
    public func isDue(_ id: String, now: Date) -> Bool { cards[id].map { $0.due <= now } ?? false }

    /// New words still allowed today.
    public func newLeft(limit: Int, now: Date, calendar: Calendar = .current) -> Int {
        guard let day = newDay, calendar.isDate(day, inSameDayAs: now) else { return max(0, limit) }
        return max(0, limit - newCount)
    }

    /// The word went up on a sign. A new word enters box 1 (and counts for today) while today's
    /// `newLimit` isn't used up; past it the word is only an extra and isn't scheduled. A due one is
    /// pushed back by `snooze` so it doesn't come straight back if nobody asks about it.
    public mutating func shown(_ id: String, newLimit: Int = .max, now: Date, calendar: Calendar = .current) {
        if var card = cards[id] {
            if card.due <= now {
                card.due = now.addingTimeInterval(Self.snooze)
                cards[id] = card
            }
            return
        }
        guard newLeft(limit: newLimit, now: now, calendar: calendar) > 0 else { return }
        cards[id] = ReviewCard(box: 1, due: now.addingTimeInterval(Self.intervals[0]))
        let today = calendar.startOfDay(for: now)
        if newDay != today {
            newDay = today
            newCount = 0
        }
        newCount += 1
    }

    /// A quiz about the word was answered: right moves it up a box, wrong sends it back to box 1.
    public mutating func answered(_ id: String, correct: Bool, now: Date) {
        let box = cards[id]?.box ?? 0
        if correct {
            let next = min(box + 1, Self.maxBox)
            cards[id] = ReviewCard(box: next, due: now.addingTimeInterval(Self.intervals[next - 1]))
        } else {
            cards[id] = ReviewCard(box: 1, due: now.addingTimeInterval(Self.retryAfter))
        }
    }

    /// A quiz about the word timed out: nobody answered, which says nothing about whether it is
    /// remembered. The box stays; a due word comes back after `snooze`.
    public mutating func unanswered(_ id: String, now: Date) {
        guard var card = cards[id] else { return }
        card.due = max(card.due, now.addingTimeInterval(Self.snooze))
        cards[id] = card
    }

    /// Which word to show next among `candidates` (word ids): the one overdue longest, or nil when
    /// none is due (the dealer then takes any word, so the signs don't loop over the same few).
    public func pick(from candidates: [String], now: Date) -> String? {
        candidates.compactMap { id in cards[id].map { (id, $0.due) } }
            .filter { $0.1 <= now }
            .min { $0.1 < $1.1 }?.0
    }

    public struct Summary: Equatable, Sendable {
        public var new = 0, learning = 0, learnt = 0, due = 0
    }

    public func summary(of ids: [String], now: Date) -> Summary {
        var s = Summary()
        for id in ids {
            guard let card = cards[id] else { s.new += 1; continue }
            if card.box >= Self.learntBox { s.learnt += 1 } else { s.learning += 1 }
            if card.due <= now { s.due += 1 }
        }
        return s
    }
}
