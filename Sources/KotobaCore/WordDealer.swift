import Foundation

public enum OrderMode: String, Codable, Sendable, CaseIterable {
    case random, sequential
}

/// Deals words to N slots (one per cat). One shared order (shuffle-bag or file order); a slot
/// never gets a word another slot holds. Each slot has its own history and countdown, staggered
/// so the cats change words one after another. Time is passed in, randomness is injected.
public final class WordDealer {
    /// Words must have been shown this long before two cats may swap them.
    public static let swapMinAge: TimeInterval = 10
    private static let historyLimit = 200

    public private(set) var set: VocabSet
    public private(set) var known: Set<String>
    public private(set) var order: OrderMode
    public private(set) var hideKnown: Bool
    public private(set) var interval: TimeInterval
    public private(set) var isPaused = false
    /// Chooses the next word before the shared order does (spaced review): given the indices that
    /// must not be dealt, returns a word index or nil to fall back to the order.
    public var preferred: ((Set<Int>) -> Int?)?

    private struct Slot {
        var index: Int?
        var history: [Int] = []
        var forward: [Int] = []
        var deadline: Date?
        var paused: TimeInterval?
        var assignedAt = Date.distantPast
    }

    private var slots: [Slot] = []
    private var rng: any RandomNumberGenerator
    private var queue: [Int] = []
    private var cursor = -1
    private var started = false

    public init(set: VocabSet, known: Set<String> = [], order: OrderMode = .random,
                hideKnown: Bool = true, interval: TimeInterval = 60, slotCount: Int = 1,
                startIndex: Int? = nil, rng: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        self.set = set
        self.known = known
        self.order = order
        self.hideKnown = hideKnown
        self.interval = interval
        self.rng = rng
        buildQueue(startingAt: startIndex)
        setSlotCount(slotCount, now: .distantPast)
    }

    // MARK: Slots

    public var slotCount: Int { slots.count }
    public func index(_ slot: Int) -> Int? { slots[slot].index }
    public func word(_ slot: Int) -> VocabWord? { slots[slot].index.map { self.set.words[$0] } }
    public func isKnown(_ slot: Int) -> Bool { word(slot).map { known.contains($0.id) } ?? false }
    public func wordAge(_ slot: Int, now: Date) -> TimeInterval { now.timeIntervalSince(slots[slot].assignedAt) }

    public var isAllKnown: Bool { !hasEligible }
    public var knownCount: Int { self.set.words.filter { known.contains($0.id) }.count }

    /// Adds slots (dealing them new words) or drops the last ones. At least one slot.
    public func setSlotCount(_ count: Int, now: Date) {
        let n = max(1, count)
        if slots.count > n { slots.removeLast(slots.count - n) }
        while slots.count < n {
            slots.append(Slot())
            let i = slots.count - 1
            assign(i, draw(excluding: held(except: i)), now: now)
        }
        if started { restagger(now: now) }
    }

    // MARK: Navigation

    public func next(slot i: Int, now: Date) {
        if let c = slots[i].index { pushHistory(i, c) }
        let others = held(except: i)
        if let f = slots[i].forward.popLast(), isEligible(f), !others.contains(f) {
            assign(i, f, now: now)
        } else {
            slots[i].forward.removeAll()
            assign(i, draw(excluding: others, avoid: slots[i].index), now: now)
        }
        resetDeadline(i, now: now)
    }

    public func prev(slot i: Int, now: Date) {
        let others = held(except: i)
        while let h = slots[i].history.popLast() {
            guard isEligible(h), !others.contains(h) else { continue }
            if let c = slots[i].index { slots[i].forward.append(c) }
            assign(i, h, now: now)
            break
        }
        resetDeadline(i, now: now)
    }

    /// Exchanges two slots' words if both have been shown for `swapMinAge`.
    @discardableResult
    public func swap(_ a: Int, _ b: Int, now: Date) -> Bool {
        guard a != b, slots.indices.contains(a), slots.indices.contains(b),
              let ia = slots[a].index, let ib = slots[b].index,
              wordAge(a, now: now) >= Self.swapMinAge, wordAge(b, now: now) >= Self.swapMinAge
        else { return false }
        assign(a, ib, now: now)
        assign(b, ia, now: now)
        resetDeadline(a, now: now)
        resetDeadline(b, now: now)
        return true
    }

    public func setOrder(_ value: OrderMode) {
        guard value != order else { return }
        order = value
        let keep = slots.first?.index
        buildQueue(startingAt: keep)
        if let k = keep { cursor = queue.firstIndex(of: k) ?? -1 }
        for i in slots.indices { slots[i].history.removeAll(); slots[i].forward.removeAll() }
    }

    /// New file contents: slots keep their word when it still exists; the others get new words.
    public func replaceSet(_ newSet: VocabSet, now: Date) {
        let ids = slots.map { s in s.index.map { self.set.words[$0].id } }
        set = newSet
        let kept = ids.map { id in id.flatMap { id in newSet.words.firstIndex { $0.id == id } } }
        buildQueue(startingAt: kept.first ?? nil)
        if let k = kept.first ?? nil, let pos = queue.firstIndex(of: k) { cursor = pos }
        for i in slots.indices {
            slots[i].history.removeAll()
            slots[i].forward.removeAll()
            slots[i].index = nil
        }
        for i in slots.indices {
            if let k = kept[i], isEligible(k), !held(except: i).contains(k) {
                slots[i].index = k
            } else {
                assign(i, draw(excluding: held(except: i)), now: now)
                resetDeadline(i, now: now)
            }
        }
    }

    // MARK: Known words

    /// Toggles "known" for the slot's word and returns the new state. The word stays (so the
    /// ✓ can be undone) and is skipped later; when nothing eligible is left, all slots empty.
    @discardableResult
    public func toggleKnown(slot i: Int) -> Bool {
        guard let w = word(i) else { return false }
        if known.remove(w.id) == nil { known.insert(w.id) }
        if hideKnown && !hasEligible { for j in slots.indices { slots[j].index = nil } }
        return known.contains(w.id)
    }

    public func setHideKnown(_ value: Bool, now: Date = Date()) {
        hideKnown = value
        fillEmptySlots(now: now)
    }

    public func resetKnown(now: Date = Date()) {
        known.removeAll()
        fillEmptySlots(now: now)
    }

    // MARK: Countdown

    public func start(now: Date) {
        started = true
        isPaused = false
        for i in slots.indices where slots[i].index != nil { slots[i].assignedAt = now }
        restagger(now: now)
    }

    public func pause(now: Date) {
        guard !isPaused else { return }
        isPaused = true
        for i in slots.indices {
            slots[i].paused = max(0, (slots[i].deadline ?? now.addingTimeInterval(interval)).timeIntervalSince(now))
            slots[i].deadline = nil
        }
    }

    public func resume(now: Date) {
        guard isPaused else { return }
        isPaused = false
        for i in slots.indices {
            slots[i].deadline = now.addingTimeInterval(slots[i].paused ?? interval)
            slots[i].paused = nil
        }
    }

    public func remaining(slot i: Int, now: Date) -> TimeInterval {
        if let p = slots[i].paused { return p }
        guard let d = slots[i].deadline else { return interval }
        return max(0, d.timeIntervalSince(now))
    }

    /// Advances every slot whose countdown elapsed; returns those slots.
    public func tickSlots(now: Date) -> [Int] {
        var changed: [Int] = []
        for i in slots.indices {
            guard let d = slots[i].deadline, now >= d else { continue }
            next(slot: i, now: now)
            changed.append(i)
        }
        return changed
    }

    public func setInterval(_ value: TimeInterval, now: Date) {
        interval = value
        restagger(now: now)
    }

    // MARK: Private

    private func isEligible(_ i: Int) -> Bool { !hideKnown || !known.contains(self.set.words[i].id) }
    private var hasEligible: Bool { self.set.words.indices.contains(where: isEligible) }

    private func held(except slot: Int) -> Set<Int> {
        Set(slots.indices.filter { $0 != slot }.compactMap { slots[$0].index })
    }

    private func assign(_ slot: Int, _ index: Int?, now: Date) {
        slots[slot].index = index
        slots[slot].assignedAt = now
    }

    private func fillEmptySlots(now: Date) {
        for i in slots.indices where slots[i].index == nil {
            assign(i, draw(excluding: held(except: i)), now: now)
        }
    }

    /// Next word in the shared order that is eligible and not held by another slot.
    private func draw(excluding others: Set<Int>, avoid: Int? = nil) -> Int? {
        if let p = preferred?(others.union(avoid.map { [$0] } ?? [])),
           self.set.words.indices.contains(p), isEligible(p), !others.contains(p), p != avoid {
            return p
        }
        guard self.set.words.indices.contains(where: { isEligible($0) && !others.contains($0) }) else { return nil }
        repeat {
            cursor += 1
            if cursor >= queue.count {
                newCycle(avoid: avoid, others: others)
                cursor = 0
            }
        } while !isEligible(queue[cursor]) || others.contains(queue[cursor])
        return queue[cursor]
    }

    private func buildQueue(startingAt start: Int?) {
        let all = Array(self.set.words.indices)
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

    /// Random mode: reshuffle, making sure the first usable word is not the one just shown.
    private func newCycle(avoid: Int?, others: Set<Int>) {
        guard order == .random else { return }
        queue.shuffle(using: &rng)
        let usable = { (i: Int) in self.isEligible(i) && !others.contains(i) }
        guard let last = avoid,
              let first = queue.firstIndex(where: usable), queue[first] == last,
              let second = queue[(first + 1)...].firstIndex(where: usable) else { return }
        queue.swapAt(first, second)
    }

    private func pushHistory(_ slot: Int, _ index: Int) {
        slots[slot].history.append(index)
        if slots[slot].history.count > Self.historyLimit { slots[slot].history.removeFirst() }
    }

    private func resetDeadline(_ i: Int, now: Date) {
        if isPaused { slots[i].paused = interval } else { slots[i].deadline = now.addingTimeInterval(interval) }
    }

    /// Slot i changes after interval × (i+1)/N, so the cats take turns.
    private func restagger(now: Date) {
        let n = Double(slots.count)
        for i in slots.indices {
            let delay = interval * Double(i + 1) / n
            if isPaused { slots[i].paused = delay } else { slots[i].deadline = now.addingTimeInterval(delay) }
        }
    }
}

// MARK: - Slot 0 (corner mode, single-cat callers)

extension WordDealer {
    public var current: VocabWord? { word(0) }
    public var currentIndex: Int? { index(0) }
    public var currentIsKnown: Bool { isKnown(0) }
    public func next(now: Date) { next(slot: 0, now: now) }
    public func prev(now: Date) { prev(slot: 0, now: now) }
    @discardableResult public func toggleKnown() -> Bool { toggleKnown(slot: 0) }
    public func remaining(now: Date) -> TimeInterval { remaining(slot: 0, now: now) }
    /// True when slot 0's word changed (other slots advance too).
    public func tick(now: Date) -> Bool { tickSlots(now: now).contains(0) }
}
