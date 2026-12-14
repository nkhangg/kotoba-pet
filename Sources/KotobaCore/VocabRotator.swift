import Foundation

public enum OrderMode: String, Codable, Sendable, CaseIterable {
    case random, sequential
}

/// Decides which word is shown. Pure logic: time is passed in, randomness is injected.
public final class VocabRotator {
    public private(set) var set: VocabSet
    public private(set) var known: Set<String>
    public private(set) var order: OrderMode
    public private(set) var hideKnown: Bool
    public private(set) var interval: TimeInterval
    /// Index into `set.words` (file order) of the shown word; nil when nothing is eligible.
    public private(set) var currentIndex: Int?

    private var rng: any RandomNumberGenerator
    private var queue: [Int] = []
    private var cursor = -1
    private var history: [Int] = []
    private var forward: [Int] = []
    private var deadline: Date?
    private var pausedRemaining: TimeInterval?
    private static let historyLimit = 200

    public init(set: VocabSet, known: Set<String> = [], order: OrderMode = .random,
                hideKnown: Bool = true, interval: TimeInterval = 60, startIndex: Int? = nil,
                rng: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        self.set = set
        self.known = known
        self.order = order
        self.hideKnown = hideKnown
        self.interval = interval
        self.rng = rng
        buildQueue(startingAt: startIndex)
        advance()
    }

    public var current: VocabWord? { currentIndex.map { self.set.words[$0] } }
    public var isAllKnown: Bool { currentIndex == nil }
    public var currentIsKnown: Bool { current.map { known.contains($0.id) } ?? false }
    public var knownCount: Int { self.set.words.filter { known.contains($0.id) }.count }

    // MARK: Navigation

    public func next(now: Date) {
        if let c = currentIndex { pushHistory(c) }
        if let f = forward.popLast(), isEligible(f) {
            currentIndex = f
        } else {
            forward.removeAll()
            advance()
        }
        resetDeadline(now: now)
    }

    public func prev(now: Date) {
        while let h = history.popLast() {
            guard isEligible(h) else { continue }
            if let c = currentIndex { forward.append(c) }
            currentIndex = h
            break
        }
        resetDeadline(now: now)
    }

    public func setOrder(_ value: OrderMode) {
        guard value != order else { return }
        order = value
        let keep = currentIndex
        buildQueue(startingAt: keep)
        if let k = keep { cursor = queue.firstIndex(of: k) ?? -1 }
        history.removeAll()
        forward.removeAll()
    }

    public func replaceSet(_ newSet: VocabSet, now: Date) {
        let keepID = current?.id
        set = newSet
        history.removeAll()
        forward.removeAll()
        let keepIndex = keepID.flatMap { id in newSet.words.firstIndex { $0.id == id } }
        buildQueue(startingAt: keepIndex)
        if let k = keepIndex, isEligible(k), let pos = queue.firstIndex(of: k) {
            cursor = pos
            currentIndex = k
        } else {
            currentIndex = nil
            advance()
            resetDeadline(now: now)
        }
    }

    // MARK: Known words

    /// Toggles "known" for the current word and returns the new state.
    /// Does not move to another word, unless it was the last eligible one (→ all known).
    @discardableResult
    public func toggleKnown() -> Bool {
        guard let w = current else { return false }
        if known.remove(w.id) == nil { known.insert(w.id) }
        if hideKnown && !hasEligible { currentIndex = nil }
        return known.contains(w.id)
    }

    public func setHideKnown(_ value: Bool) {
        hideKnown = value
        if currentIndex == nil { advance() }
    }

    public func resetKnown() {
        known.removeAll()
        if currentIndex == nil { advance() }
    }

    // MARK: Countdown

    public var isPaused: Bool { pausedRemaining != nil }

    public func start(now: Date) {
        pausedRemaining = nil
        deadline = now.addingTimeInterval(interval)
    }

    public func pause(now: Date) {
        guard !isPaused else { return }
        pausedRemaining = max(0, (deadline ?? now.addingTimeInterval(interval)).timeIntervalSince(now))
        deadline = nil
    }

    public func resume(now: Date) {
        guard let r = pausedRemaining else { return }
        pausedRemaining = nil
        deadline = now.addingTimeInterval(r)
    }

    public func remaining(now: Date) -> TimeInterval {
        if let r = pausedRemaining { return r }
        guard let d = deadline else { return interval }
        return max(0, d.timeIntervalSince(now))
    }

    /// Advances when the countdown has elapsed. Returns true if the word changed.
    public func tick(now: Date) -> Bool {
        guard let d = deadline, now >= d else { return false }
        next(now: now)
        return true
    }

    public func setInterval(_ value: TimeInterval, now: Date) {
        interval = value
        resetDeadline(now: now)
    }

    // MARK: Private

    private func isEligible(_ i: Int) -> Bool {
        !hideKnown || !known.contains(set.words[i].id)
    }

    private var hasEligible: Bool { self.set.words.indices.contains(where: isEligible) }

    private func advance() {
        guard hasEligible else { currentIndex = nil; return }
        repeat {
            cursor += 1
            if cursor >= queue.count {
                newCycle()
                cursor = 0
            }
        } while !isEligible(queue[cursor])
        currentIndex = queue[cursor]
    }

    private func buildQueue(startingAt start: Int?) {
        let all = Array(set.words.indices)
        switch order {
        case .sequential:
            queue = all
            let s = start.map { min(max($0, 0), max(all.count - 1, 0)) } ?? 0
            cursor = s - 1
        case .random:
            queue = all.shuffled(using: &rng)
            if let s = start, let p = queue.firstIndex(of: s) { queue.swapAt(0, p) }
            cursor = -1
        }
    }

    /// Random mode: reshuffle, making sure the first eligible word is not the one just shown.
    private func newCycle() {
        guard order == .random else { return }
        queue.shuffle(using: &rng)
        guard let last = currentIndex,
              let first = queue.firstIndex(where: isEligible), queue[first] == last,
              let second = queue[(first + 1)...].firstIndex(where: isEligible) else { return }
        queue.swapAt(first, second)
    }

    private func pushHistory(_ i: Int) {
        history.append(i)
        if history.count > Self.historyLimit { history.removeFirst() }
    }

    private func resetDeadline(now: Date) {
        if isPaused { pausedRemaining = interval } else { deadline = now.addingTimeInterval(interval) }
    }
}
