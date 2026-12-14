# Đố từ, cảm xúc và cho ăn — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Mèo thỉnh thoảng hỏi lại nghĩa tiếng Việt của từ vừa hiện; trả lời đúng rớt đồ ăn vào túi chung; bấm vào mèo để cho ăn; mỗi con có điểm no riêng ảnh hưởng hành vi.

**Architecture:** Luật chơi thuần Swift trong `KotobaCore` (có test): `FoodCatalog`, `CatNeeds`, `PetLifeStore`, `QuizMaker`, `QuizSession`/`QuizDesk`, thêm trạng thái vào `PetBrain`, trọng số theo mood trong `IdleDirector`, `speedFactor` trong `WalkPlanner`. `AppModel` nối chúng lại; UI SwiftUI (`QuizCardView`, `FeedMenuView`) nằm trong thẻ mở rộng khi hover (cửa sổ đi lại chỉ nhận chuột khi hover) và trong thẻ góc.

**Tech Stack:** Swift 6 toolchain (language mode 5), SwiftUI + AppKit, Swift Testing. macOS 14+.

Spec: `docs/superpowers/specs/2026-12-14-quiz-feeding-design.md`

## Global Constraints

- Chạy test: `scripts/test.sh` (KHÔNG chạy `swift test` trực tiếp — thiếu Testing.framework với Command Line Tools). Lọc test: `scripts/test.sh --filter <TênTest>`.
- Build kiểm tra target app: `swift build 2>&1 | tail -3` → phải có `Build complete!`.
- Thời gian luôn truyền vào (`now: Date`), random truyền vào (`pick: (Int) -> Int` hoặc `rng`) để test xác định được.
- Chuỗi hiển thị bằng tiếng Việt.
- Tỉ lệ hỏi mặc định **0.15**, thời gian chờ mặc định **30 s**, giữ kết quả **3 s**, mỗi lúc tối đa **1** câu hỏi trong cả đàn.
- Đồ ăn: `kibble` Hạt 🌰 weight 80 +15; `fish` Cá khô 🐟 weight 17 +30; `soup` Súp thưởng 🍲 weight 3 +60 (treat).
- No 0–100, bắt đầu 60, giảm 5/giờ, Vui ≥ 70, Đói < 30, coi là no khi ≥ 99.
- Điểm no lưu theo **skin id** (vd `orange`), không theo slot.
- File lưu: `pet-life.json` cạnh `progress.json` (Application Support/KotobaPet).
- Mỗi commit kết thúc bằng dòng `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Làm trên nhánh `feat/quiz-feeding`.

---

### Task 1: Đồ ăn — `Food` và `FoodCatalog`

**Files:**
- Create: `Sources/KotobaCore/Food.swift`
- Test: `Tests/KotobaCoreTests/FoodTests.swift`

**Interfaces:**
- Produces: `struct Food { id: String, name: String, emoji: String, weight: Int, fullness: Double, isTreat: Bool }` (Equatable, Hashable, Sendable, Identifiable); `enum FoodCatalog { static let all: [Food]; static var totalWeight: Int; static func food(id: String) -> Food?; static func roll(pick: (Int) -> Int = …) -> Food }`.

- [ ] **Step 1: Write the failing test**

`Tests/KotobaCoreTests/FoodTests.swift`:
```swift
import Testing
@testable import KotobaCore

@Test func catalogWeightsSumToHundred() {
    #expect(FoodCatalog.totalWeight == 100)
    #expect(FoodCatalog.all.map(\.id) == ["kibble", "fish", "soup"])
}

@Test func rollFollowsWeights() {
    #expect(FoodCatalog.roll(pick: { _ in 0 }).id == "kibble")
    #expect(FoodCatalog.roll(pick: { _ in 79 }).id == "kibble")
    #expect(FoodCatalog.roll(pick: { _ in 80 }).id == "fish")
    #expect(FoodCatalog.roll(pick: { _ in 96 }).id == "fish")
    #expect(FoodCatalog.roll(pick: { _ in 97 }).id == "soup")
    #expect(FoodCatalog.roll(pick: { _ in 99 }).id == "soup")
}

@Test func rollAsksForTotalWeight() {
    var asked = 0
    _ = FoodCatalog.roll(pick: { asked = $0; return 0 })
    #expect(asked == 100)
}

@Test func lookUpFoodById() {
    #expect(FoodCatalog.food(id: "fish")?.fullness == 30)
    #expect(FoodCatalog.food(id: "soup")?.isTreat == true)
    #expect(FoodCatalog.food(id: "nope") == nil)
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `scripts/test.sh --filter FoodTests`
Expected: compile error `cannot find 'FoodCatalog' in scope`.

- [ ] **Step 3: Write minimal implementation**

`Sources/KotobaCore/Food.swift`:
```swift
import Foundation

/// Something a cat can eat. Dropped by correct quiz answers, kept in the shared bag.
public struct Food: Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    /// Placeholder picture until real art arrives.
    public let emoji: String
    /// Relative drop chance.
    public let weight: Int
    /// Fullness points added when eaten.
    public let fullness: Double
    /// Special treat: the cat celebrates while eating it.
    public let isTreat: Bool
}

/// Every food and its drop chance. Add a food or change its picture here only.
public enum FoodCatalog {
    public static let all: [Food] = [
        Food(id: "kibble", name: "Hạt", emoji: "🌰", weight: 80, fullness: 15, isTreat: false),
        Food(id: "fish", name: "Cá khô", emoji: "🐟", weight: 17, fullness: 30, isTreat: false),
        Food(id: "soup", name: "Súp thưởng", emoji: "🍲", weight: 3, fullness: 60, isTreat: true),
    ]

    public static var totalWeight: Int { all.reduce(0) { $0 + $1.weight } }

    public static func food(id: String) -> Food? { all.first { $0.id == id } }

    /// A random drop. `pick(n)` returns a number in 0..<n.
    public static func roll(pick: (Int) -> Int = { Int.random(in: 0..<$0) }) -> Food {
        var r = pick(totalWeight)
        for food in all {
            if r < food.weight { return food }
            r -= food.weight
        }
        return all[0]
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `scripts/test.sh --filter FoodTests`
Expected: 4 tests passed.

- [ ] **Step 5: Commit**

```bash
git add Sources/KotobaCore/Food.swift Tests/KotobaCoreTests/FoodTests.swift
git commit -m "feat: food catalog with drop chances

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 2: Điểm no và cảm xúc — `CatNeeds`

**Files:**
- Create: `Sources/KotobaCore/CatNeeds.swift`
- Test: `Tests/KotobaCoreTests/CatNeedsTests.swift`

**Interfaces:**
- Consumes: `Food` (Task 1).
- Produces: `enum Mood: String { happy, normal, hungry }`; `enum FeedResult { ate, full }`; `struct CatNeeds: Codable, Equatable { static let maxFullness = 100.0, startFullness = 60.0, dropPerHour = 5.0, happyFrom = 70.0, hungryBelow = 30.0, fullFrom = 99.0; init(fullness: Double = startFullness, at: Date); func fullness(at: Date) -> Double; func mood(at: Date) -> Mood; mutating func feed(_ food: Food, now: Date) -> FeedResult }`.

- [ ] **Step 1: Write the failing test**

`Tests/KotobaCoreTests/CatNeedsTests.swift`:
```swift
import Foundation
import Testing
@testable import KotobaCore

private let t0 = Date(timeIntervalSince1970: 1_000_000)
private func h(_ hours: Double) -> Date { t0.addingTimeInterval(hours * 3600) }
private let kibble = FoodCatalog.food(id: "kibble")!
private let soup = FoodCatalog.food(id: "soup")!

@Test func newCatStartsAtSixty() {
    #expect(CatNeeds(at: t0).fullness(at: t0) == 60)
}

@Test func dropsFivePerHourAndStopsAtZero() {
    let n = CatNeeds(fullness: 60, at: t0)
    #expect(n.fullness(at: h(2)) == 50)
    #expect(n.fullness(at: h(100)) == 0)
    #expect(n.fullness(at: h(-1)) == 60) // clock went backwards: no change
}

@Test func moodThresholds() {
    #expect(CatNeeds(fullness: 70, at: t0).mood(at: t0) == .happy)
    #expect(CatNeeds(fullness: 69, at: t0).mood(at: t0) == .normal)
    #expect(CatNeeds(fullness: 30, at: t0).mood(at: t0) == .normal)
    #expect(CatNeeds(fullness: 29, at: t0).mood(at: t0) == .hungry)
}

@Test func feedingAddsFromCurrentValueAndClamps() {
    var n = CatNeeds(fullness: 50, at: t0)
    #expect(n.feed(kibble, now: h(2)) == .ate) // 40 + 15
    #expect(n.fullness(at: h(2)) == 55)
    #expect(n.feed(soup, now: h(2)) == .ate)
    #expect(n.fullness(at: h(2)) == 100)
}

@Test func fullCatRefusesAndNothingChanges() {
    var n = CatNeeds(fullness: 99.5, at: t0)
    #expect(n.feed(kibble, now: t0) == .full)
    #expect(n.fullness(at: t0) == 99.5)
}

@Test func initClampsToRange() {
    #expect(CatNeeds(fullness: 150, at: t0).fullness == 100)
    #expect(CatNeeds(fullness: -5, at: t0).fullness == 0)
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `scripts/test.sh --filter CatNeedsTests`
Expected: compile error `cannot find 'CatNeeds' in scope`.

- [ ] **Step 3: Write minimal implementation**

`Sources/KotobaCore/CatNeeds.swift`:
```swift
import Foundation

public enum Mood: String, Sendable {
    case happy, normal, hungry
}

public enum FeedResult: Equatable, Sendable {
    case ate, full
}

/// One cat's fullness (0–100), stored with the moment it was measured. It drops 5 points an
/// hour, also while the app is closed, and never below 0.
public struct CatNeeds: Codable, Equatable, Sendable {
    public static let maxFullness: Double = 100
    public static let startFullness: Double = 60
    public static let dropPerHour: Double = 5
    public static let happyFrom: Double = 70
    public static let hungryBelow: Double = 30
    /// From here the cat counts as full and refuses food.
    public static let fullFrom: Double = 99

    public private(set) var fullness: Double
    public private(set) var at: Date

    public init(fullness: Double = CatNeeds.startFullness, at: Date) {
        self.fullness = min(Self.maxFullness, max(0, fullness))
        self.at = at
    }

    public func fullness(at now: Date) -> Double {
        let hours = max(0, now.timeIntervalSince(at)) / 3600
        return max(0, fullness - hours * Self.dropPerHour)
    }

    public func mood(at now: Date) -> Mood {
        let f = fullness(at: now)
        if f >= Self.happyFrom { return .happy }
        if f < Self.hungryBelow { return .hungry }
        return .normal
    }

    public mutating func feed(_ food: Food, now: Date) -> FeedResult {
        let current = fullness(at: now)
        guard current < Self.fullFrom else { return .full }
        fullness = min(Self.maxFullness, current + food.fullness)
        at = now
        return .ate
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `scripts/test.sh --filter CatNeedsTests`
Expected: 6 tests passed.

- [ ] **Step 5: Commit**

```bash
git add Sources/KotobaCore/CatNeeds.swift Tests/KotobaCoreTests/CatNeedsTests.swift
git commit -m "feat: cat fullness and mood

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 3: Lưu túi đồ và điểm no — `PetLifeStore`

**Files:**
- Create: `Sources/KotobaCore/PetLifeStore.swift`
- Test: `Tests/KotobaCoreTests/PetLifeStoreTests.swift`

**Interfaces:**
- Consumes: `Food` (Task 1), `CatNeeds` (Task 2).
- Produces: `struct PetLifeData: Codable { inventory: [String: Int]; cats: [String: CatNeeds] }`; `final class PetLifeStore { init(fileURL: URL, now: Date = Date()); var data: PetLifeData { get }; func count(_ foodID: String) -> Int; func add(_ food: Food); @discardableResult func take(_ food: Food) -> Bool; func needs(for catID: String, now: Date) -> CatNeeds; func setNeeds(_ needs: CatNeeds, for catID: String) }`.

- [ ] **Step 1: Write the failing test**

`Tests/KotobaCoreTests/PetLifeStoreTests.swift`:
```swift
import Foundation
import Testing
@testable import KotobaCore

private let t0 = Date(timeIntervalSince1970: 1_000_000)
private let kibble = FoodCatalog.food(id: "kibble")!
private let fish = FoodCatalog.food(id: "fish")!

@Test func freshLifeStoreIsEmpty() {
    let s = PetLifeStore(fileURL: makeTempDir().appendingPathComponent("sub/pet-life.json"))
    #expect(s.count("kibble") == 0)
    #expect(s.data.cats.isEmpty)
}

@Test func addAndTakeRoundTripThroughDisk() {
    let url = makeTempDir().appendingPathComponent("sub/pet-life.json")
    let a = PetLifeStore(fileURL: url)
    a.add(kibble)
    a.add(kibble)
    a.add(fish)
    #expect(a.take(kibble))
    let b = PetLifeStore(fileURL: url)
    #expect(b.count("kibble") == 1)
    #expect(b.count("fish") == 1)
}

@Test func takeFromEmptyBagFails() {
    let s = PetLifeStore(fileURL: makeTempDir().appendingPathComponent("pet-life.json"))
    #expect(!s.take(fish))
    #expect(s.count("fish") == 0)
}

@Test func unknownCatStartsAtSixtyAndIsRemembered() {
    let url = makeTempDir().appendingPathComponent("pet-life.json")
    let a = PetLifeStore(fileURL: url)
    #expect(a.needs(for: "orange", now: t0) == CatNeeds(fullness: 60, at: t0))
    // Asked later: the stored value has been decaying since t0.
    let later = t0.addingTimeInterval(3600)
    #expect(PetLifeStore(fileURL: url).needs(for: "orange", now: later).fullness(at: later) == 55)
}

@Test func setNeedsPersists() {
    let url = makeTempDir().appendingPathComponent("pet-life.json")
    PetLifeStore(fileURL: url).setNeeds(CatNeeds(fullness: 90, at: t0), for: "white")
    #expect(PetLifeStore(fileURL: url).needs(for: "white", now: t0).fullness(at: t0) == 90)
}

@Test func corruptLifeFileIsBackedUp() throws {
    let dir = makeTempDir()
    let url = dir.appendingPathComponent("pet-life.json")
    try "garbage".write(to: url, atomically: true, encoding: .utf8)
    let s = PetLifeStore(fileURL: url, now: Date(timeIntervalSince1970: 1234))
    #expect(s.count("kibble") == 0)
    #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("pet-life.corrupt-1234.json").path))
    #expect(!FileManager.default.fileExists(atPath: url.path))
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `scripts/test.sh --filter PetLifeStoreTests`
Expected: compile error `cannot find 'PetLifeStore' in scope`.

- [ ] **Step 3: Write minimal implementation**

`Sources/KotobaCore/PetLifeStore.swift`:
```swift
import Foundation

public struct PetLifeData: Codable, Equatable, Sendable {
    /// Food id → how many are in the shared bag.
    public var inventory: [String: Int]
    /// Skin id → that cat's fullness.
    public var cats: [String: CatNeeds]

    public init(inventory: [String: Int] = [:], cats: [String: CatNeeds] = [:]) {
        self.inventory = inventory
        self.cats = cats
    }
}

/// The shared food bag and every cat's fullness, persisted as JSON. Every mutation saves immediately.
public final class PetLifeStore {
    public let fileURL: URL
    public private(set) var data: PetLifeData

    public init(fileURL: URL, now: Date = Date()) {
        self.fileURL = fileURL
        guard let raw = try? Data(contentsOf: fileURL) else {
            data = PetLifeData()
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode(PetLifeData.self, from: raw) {
            data = decoded
        } else {
            let backup = fileURL.deletingLastPathComponent()
                .appendingPathComponent("pet-life.corrupt-\(Int(now.timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            data = PetLifeData()
        }
    }

    public func count(_ foodID: String) -> Int { data.inventory[foodID] ?? 0 }

    public func add(_ food: Food) {
        data.inventory[food.id, default: 0] += 1
        persist()
    }

    /// Removes one from the bag; false when there is none.
    @discardableResult
    public func take(_ food: Food) -> Bool {
        guard count(food.id) > 0 else { return false }
        data.inventory[food.id] = count(food.id) - 1
        persist()
        return true
    }

    /// A cat seen for the first time starts at the default fullness, stored from now on.
    public func needs(for catID: String, now: Date) -> CatNeeds {
        if let needs = data.cats[catID] { return needs }
        let fresh = CatNeeds(at: now)
        data.cats[catID] = fresh
        persist()
        return fresh
    }

    public func setNeeds(_ needs: CatNeeds, for catID: String) {
        data.cats[catID] = needs
        persist()
    }

    public func save() throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(data).write(to: fileURL, options: .atomic)
    }

    private func persist() { try? save() }
}
```

Note: ISO-8601 drops sub-second precision. Test times are whole seconds, so round trips are exact.

- [ ] **Step 4: Run test to verify it passes**

Run: `scripts/test.sh --filter PetLifeStoreTests`
Expected: 6 tests passed.

- [ ] **Step 5: Commit**

```bash
git add Sources/KotobaCore/PetLifeStore.swift Tests/KotobaCoreTests/PetLifeStoreTests.swift
git commit -m "feat: persist the food bag and each cat's fullness

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 4: Tạo câu hỏi — `Quiz` và `QuizMaker`

**Files:**
- Create: `Sources/KotobaCore/Quiz.swift`
- Test: `Tests/KotobaCoreTests/QuizMakerTests.swift`

**Interfaces:**
- Consumes: `VocabWord`, `VocabSet` (có sẵn).
- Produces: `struct Quiz: Equatable { word: VocabWord; choices: [String]; correctIndex: Int; var answer: String }`; `enum QuizMaker { static let choiceCount = 4; static func make(for: VocabWord, in: VocabSet, pick: (Int) -> Int = …) -> Quiz? }`.

- [ ] **Step 1: Write the failing test**

`Tests/KotobaCoreTests/QuizMakerTests.swift`:
```swift
import Foundation
import Testing
@testable import KotobaCore

private func set(_ meanings: [String]) -> VocabSet {
    VocabSet(fileName: "q.json", name: "Q",
             words: meanings.enumerated().map { VocabWord(word: "w\($0.offset)", meaning: $0.element) })
}

@Test func deterministicPickBuildsExpectedChoices() {
    let s = makeSet(6) // meanings m0…m5
    let quiz = try! #require(QuizMaker.make(for: s.words[2], in: s, pick: { _ in 0 }))
    #expect(quiz.choices == ["m2", "m0", "m1", "m3"])
    #expect(quiz.correctIndex == 0)
    #expect(quiz.answer == "m2")
    #expect(quiz.word == s.words[2])
}

@Test func alwaysFourDistinctChoicesWithTheAnswerOnce() {
    let s = makeSet(12)
    for seed in 1...50 {
        var rng = SeededRNG(seed: UInt64(seed))
        let word = s.words[seed % 12]
        let quiz = try! #require(QuizMaker.make(for: word, in: s, pick: { Int.random(in: 0..<$0, using: &rng) }))
        #expect(quiz.choices.count == 4)
        #expect(Set(quiz.choices).count == 4)
        #expect(quiz.choices.filter { $0 == word.meaning }.count == 1)
        #expect(quiz.choices[quiz.correctIndex] == word.meaning)
    }
}

@Test func tooFewDifferentMeaningsGivesNoQuiz() {
    let s = set(["a", "a", "b", "c"])
    #expect(QuizMaker.make(for: s.words[0], in: s) == nil)
}

@Test func meaningsAreComparedTrimmed() {
    let s = set(["a", " a ", "b", "c", "d"])
    let quiz = try! #require(QuizMaker.make(for: s.words[0], in: s, pick: { _ in 0 }))
    #expect(quiz.choices == ["a", "b", "c", "d"])
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `scripts/test.sh --filter QuizMakerTests`
Expected: compile error `cannot find 'QuizMaker' in scope`.

- [ ] **Step 3: Write minimal implementation**

`Sources/KotobaCore/Quiz.swift`:
```swift
import Foundation

/// A word and four Vietnamese meanings to choose from.
public struct Quiz: Equatable, Sendable {
    public let word: VocabWord
    public let choices: [String]
    public let correctIndex: Int
    public var answer: String { choices[correctIndex] }
}

public enum QuizMaker {
    public static let choiceCount = 4

    /// Wrong choices are other meanings from the same set, never equal to the answer (compared
    /// trimmed). Nil when the set has fewer than four different meanings.
    /// `pick(n)` returns a number in 0..<n.
    public static func make(for word: VocabWord, in set: VocabSet,
                            pick: (Int) -> Int = { Int.random(in: 0..<$0) }) -> Quiz? {
        let correct = word.meaning.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !correct.isEmpty else { return nil }
        var seen: Set<String> = [correct]
        var pool: [String] = []
        for other in set.words {
            let meaning = other.meaning.trimmingCharacters(in: .whitespacesAndNewlines)
            if !meaning.isEmpty, seen.insert(meaning).inserted { pool.append(meaning) }
        }
        guard pool.count >= choiceCount - 1 else { return nil }
        var choices: [String] = []
        for _ in 0..<(choiceCount - 1) { choices.append(pool.remove(at: pick(pool.count))) }
        let correctIndex = pick(choiceCount)
        choices.insert(correct, at: correctIndex)
        return Quiz(word: word, choices: choices, correctIndex: correctIndex)
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `scripts/test.sh --filter QuizMakerTests`
Expected: 4 tests passed.

- [ ] **Step 5: Commit**

```bash
git add Sources/KotobaCore/Quiz.swift Tests/KotobaCoreTests/QuizMakerTests.swift
git commit -m "feat: build four-choice quizzes from a vocab set

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 5: Một câu hỏi đang chạy — `QuizSession` và `QuizDesk`

**Files:**
- Create: `Sources/KotobaCore/QuizSession.swift`
- Test: `Tests/KotobaCoreTests/QuizSessionTests.swift`

**Interfaces:**
- Consumes: `Quiz`, `QuizMaker` (Task 4).
- Produces:
  - `enum QuizPhase: Equatable { asking, correct, wrong(chosen: Int), timedOut }`
  - `final class QuizSession { static let resultHold: TimeInterval = 3; let quiz: Quiz; let startedAt: Date; let timeout: TimeInterval; var phase: QuizPhase { get }; var resolvedAt: Date? { get }; init(quiz:now:timeout:); func remaining(now:) -> TimeInterval; func tick(now:); @discardableResult func answer(_ index: Int, now: Date) -> QuizPhase?; func isFinished(now:) -> Bool }`
  - `final class QuizDesk { var slot: Int? { get }; var session: QuizSession? { get }; init(); func session(for slot: Int) -> QuizSession?; @discardableResult func maybeStart(slot:word:in:chance:timeout:now:roll:pick:) -> Bool; @discardableResult func cancel() -> Int?; func finishIfDone(now:) -> Int? }`

- [ ] **Step 1: Write the failing test**

`Tests/KotobaCoreTests/QuizSessionTests.swift`:
```swift
import Foundation
import Testing
@testable import KotobaCore

private let q0 = Date(timeIntervalSince1970: 7_000_000)
private func at(_ s: Double) -> Date { q0.addingTimeInterval(s) }
private let quizSet = makeSet(6)
private func session() -> QuizSession {
    // pick 0 → correct answer at index 0
    QuizSession(quiz: QuizMaker.make(for: quizSet.words[2], in: quizSet, pick: { _ in 0 })!, now: q0, timeout: 30)
}

@Test func correctAnswerLocksTheResult() {
    let s = session()
    #expect(s.answer(0, now: at(5)) == .correct)
    #expect(s.phase == .correct)
    #expect(s.resolvedAt == at(5))
    #expect(s.answer(1, now: at(6)) == nil)
    #expect(s.phase == .correct)
}

@Test func wrongAnswerRemembersTheChoice() {
    let s = session()
    #expect(s.answer(2, now: at(1)) == .wrong(chosen: 2))
}

@Test func outOfRangeChoiceIsIgnored() {
    let s = session()
    #expect(s.answer(7, now: at(1)) == nil)
    #expect(s.phase == .asking)
}

@Test func timesOutAfterTheTimeout() {
    let s = session()
    #expect(s.remaining(now: at(10)) == 20)
    s.tick(now: at(29.9))
    #expect(s.phase == .asking)
    s.tick(now: at(30))
    #expect(s.phase == .timedOut)
    #expect(s.resolvedAt == at(30))
    #expect(s.remaining(now: at(31)) == 0)
    #expect(s.answer(0, now: at(31)) == nil)
}

@Test func lateAnswerCountsAsTimeout() {
    let s = session()
    #expect(s.answer(0, now: at(45)) == nil)
    #expect(s.phase == .timedOut)
}

@Test func finishedThreeSecondsAfterTheResult() {
    let s = session()
    s.answer(0, now: at(5))
    #expect(!s.isFinished(now: at(7.9)))
    #expect(s.isFinished(now: at(8)))
    let t = session()
    #expect(!t.isFinished(now: at(32)))
    #expect(t.isFinished(now: at(33)))
}

@Test func deskStartsOnlyWhenTheRollHits() {
    let desk = QuizDesk()
    #expect(!desk.maybeStart(slot: 0, word: quizSet.words[0], in: quizSet, chance: 0.15, timeout: 30,
                             now: q0, roll: 0.15))
    #expect(desk.slot == nil)
    #expect(desk.maybeStart(slot: 0, word: quizSet.words[0], in: quizSet, chance: 0.15, timeout: 30,
                            now: q0, roll: 0.149))
    #expect(desk.slot == 0)
    #expect(desk.session(for: 0) != nil)
    #expect(desk.session(for: 1) == nil)
}

@Test func deskNeverRunsTwoQuizzes() {
    let desk = QuizDesk()
    #expect(desk.maybeStart(slot: 0, word: quizSet.words[0], in: quizSet, chance: 1, timeout: 30, now: q0, roll: 0))
    #expect(!desk.maybeStart(slot: 1, word: quizSet.words[1], in: quizSet, chance: 1, timeout: 30, now: q0, roll: 0))
    #expect(desk.slot == 0)
}

@Test func deskFinishesThenAllowsTheNextQuiz() {
    let desk = QuizDesk()
    desk.maybeStart(slot: 2, word: quizSet.words[0], in: quizSet, chance: 1, timeout: 30, now: q0, roll: 0)
    #expect(desk.finishIfDone(now: at(32)) == nil)
    #expect(desk.finishIfDone(now: at(33)) == 2)
    #expect(desk.slot == nil)
    #expect(desk.maybeStart(slot: 1, word: quizSet.words[1], in: quizSet, chance: 1, timeout: 30, now: at(34), roll: 0))
}

@Test func deskCancelReturnsTheSlot() {
    let desk = QuizDesk()
    #expect(desk.cancel() == nil)
    desk.maybeStart(slot: 3, word: quizSet.words[0], in: quizSet, chance: 1, timeout: 30, now: q0, roll: 0)
    #expect(desk.cancel() == 3)
    #expect(desk.session == nil)
}

@Test func deskSkipsSetsTooSmallToQuiz() {
    let desk = QuizDesk()
    let small = makeSet(3)
    #expect(!desk.maybeStart(slot: 0, word: small.words[0], in: small, chance: 1, timeout: 30, now: q0, roll: 0))
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `scripts/test.sh --filter QuizSessionTests`
Expected: compile error `cannot find 'QuizSession' in scope`.

- [ ] **Step 3: Write minimal implementation**

`Sources/KotobaCore/QuizSession.swift`:
```swift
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
```

- [ ] **Step 4: Run test to verify it passes**

Run: `scripts/test.sh --filter QuizSessionTests`
Expected: 11 tests passed.

- [ ] **Step 5: Commit**

```bash
git add Sources/KotobaCore/QuizSession.swift Tests/KotobaCoreTests/QuizSessionTests.swift
git commit -m "feat: quiz session with timeout and a one-quiz-at-a-time desk

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 6: Trạng thái mèo mới — hỏi, ăn, từ chối

**Files:**
- Modify: `Sources/KotobaCore/PetBrain.swift`
- Modify: `Sources/KotobaCore/CatAnimator.swift` (`clip(for:motion:facing:activity:)`, thêm `eat(_:)`, `refuse`)
- Modify: `Sources/KotobaPet/Walker/FlockController.swift` (`petHolds`)
- Modify: `Sources/KotobaPet/UI/PetView.swift` (particles + `hungry`)
- Test: `Tests/KotobaCoreTests/PetBrainTests.swift`, `Tests/KotobaCoreTests/CatAnimatorTests.swift`

**Interfaces:**
- Produces: `PetState` gains `.quizzing`, `.eating(treat: Bool)`, `.refusing`. `PetBrain`: `static let eatSeconds: TimeInterval = 2`, `static let refuseSeconds: TimeInterval = 1.2`, `func setQuizzing(_ on: Bool, now: Date)`, `func ate(treat: Bool, now: Date)`, `func refused(now: Date)`. `CatAnimator.eat(_ f: Facing) -> CatClip`, `CatAnimator.refuse: CatClip`. `PetView` gains `var hungry = false`.
- Priority after this task: poked / eating / refusing → quizzing → celebrate → talking → other transient (excited, happy) → sleepy / idle.

- [ ] **Step 1: Write the failing tests**

Append to `Tests/KotobaCoreTests/PetBrainTests.swift`:
```swift
@Test func quizzingHoldsUntilTurnedOff() {
    let b = PetBrain(now: base)
    b.setQuizzing(true, now: at(1))
    #expect(b.state == .quizzing)
    b.wordChanged(now: at(2))
    #expect(b.state == .quizzing)
    b.tick(now: at(700)) // never falls asleep mid-quiz
    #expect(b.state == .quizzing)
    b.setQuizzing(false, now: at(701))
    #expect(b.state == .sleepy)
}

@Test func quizzingBeatsCelebrate() {
    let b = PetBrain(now: base)
    b.setCelebrating(true, now: at(1))
    b.setQuizzing(true, now: at(2))
    #expect(b.state == .quizzing)
}

@Test func eatingLastsTwoSecondsAndWakes() {
    let b = PetBrain(now: base)
    b.tick(now: at(700))
    #expect(b.state == .sleepy)
    b.ate(treat: true, now: at(701))
    #expect(b.state == .eating(treat: true))
    b.tick(now: at(703.1))
    #expect(b.state == .idle)
}

@Test func refusingIsShort() {
    let b = PetBrain(now: base)
    b.setQuizzing(true, now: at(1))
    b.refused(now: at(2))
    #expect(b.state == .refusing)
    b.tick(now: at(3.3))
    #expect(b.state == .quizzing)
}
```

Append to `Tests/KotobaCoreTests/CatAnimatorTests.swift`:
```swift
@Test func newStatesPickSheetRows() {
    func row(_ s: PetState, _ f: Facing = .right) -> Int {
        CatAnimator.clip(for: s, motion: nil, facing: f, activity: nil).row
    }
    #expect(row(.quizzing) == 19)
    #expect(row(.eating(treat: false), .left) == 58)
    #expect(row(.eating(treat: true), .right) == 59)
    #expect(row(.refusing) == 20)
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `scripts/test.sh --filter "PetBrainTests|CatAnimatorTests"`
Expected: compile error `type 'PetState' has no member 'quizzing'`.

- [ ] **Step 3: Implement in `PetBrain.swift`**

Replace the enum and add members:
```swift
public enum PetState: Equatable, Sendable {
    case idle, excited, talking, happy, poked(String), sleepy, celebrate
    /// Waiting for an answer to a quiz.
    case quizzing
    /// Eating food from the bag; `treat` for special food.
    case eating(treat: Bool)
    /// Already full: turns the food down.
    case refusing

    /// Direct reactions to the user: they win over everything else while they last.
    var isReaction: Bool {
        switch self {
        case .poked, .eating, .refusing: return true
        default: return false
        }
    }
}
```

Inside `PetBrain`, add next to the other statics and stored properties:
```swift
    public static let eatSeconds: TimeInterval = 2
    public static let refuseSeconds: TimeInterval = 1.2
```
```swift
    private var quizzing = false
```

Add methods after `poked(now:)`:
```swift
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

    public func refused(now: Date) {
        lastInteraction = now
        transient = (.refusing, now.addingTimeInterval(Self.refuseSeconds))
        recompute(now)
    }
```

Replace `recompute`:
```swift
    private func recompute(_ now: Date) {
        if let t = transient, now >= t.until { transient = nil }
        let next: PetState
        if let t = transient, t.state.isReaction {
            next = t.state
        } else if quizzing {
            next = .quizzing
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
```

Note `quizzingHoldsUntilTurnedOff`: while quizzing, `isSleeping` is never consulted; after turning it off at 701 s the last interaction was at 1 s, so the cat is sleepy — expected.

- [ ] **Step 4: Implement in `CatAnimator.swift`**

Add next to the other side-facing helpers:
```swift
    public static func eat(_ f: Facing) -> CatClip { CatClip(row: f == .left ? 58 : 59, frames: 10, fps: 8) }
    /// Looks away: "no thanks".
    public static let refuse = CatClip(row: 20, frames: 5, fps: 8)
```
Add cases to the `switch state` in `clip(for:motion:facing:activity:)`:
```swift
        case .quizzing: return idle
        case .eating: return eat(facing)
        case .refusing: return refuse
```

- [ ] **Step 5: Keep the app target compiling**

`Sources/KotobaPet/Walker/FlockController.swift` — replace `petHolds`:
```swift
    private static func petHolds(_ state: PetState) -> Bool {
        switch state {
        case .sleepy, .celebrate, .talking, .happy, .poked, .quizzing, .eating, .refusing: return true
        case .idle, .excited: return false
        }
    }
```

`Sources/KotobaPet/UI/PetView.swift`:
- Add `var hungry = false` to `PetView` after `var activity: CatClip?`.
- In `updateNSView`, pass it: `view.update(state: state, since: since, skin: skin, motion: motion, facing: facing, activity: activity, hungry: hungry)`.
- In `PetLayerView` add `private var hungry = false`; change `update(...)` signature to add `hungry: Bool` as the last parameter and set `self.hungry = hungry` first thing in its body.
- Replace the `switch state` in `renderParticles`:
```swift
        switch state {
        case .talking: specs = [("♪", 0, 1.0, 22)]
        case .happy: specs = [("✨", 0, 1.2, -20), ("❤️", 0.5, 1.2, 22)]
        case .sleepy: specs = [("z", 0, 2.0, 20), ("Z", 1.0, 2.0, 26)]
        case .celebrate: specs = [("🎉", 0, 1.5, 24)]
        case .eating(let treat): specs = treat ? [("❤️", 0, 1.0, -20), ("✨", 0.5, 1.0, 22)] : [("😋", 0, 1.0, 22)]
        case .refusing: specs = [("💢", 0, 1.2, 22)]
        default: specs = hungry ? [("🍚", 0, 3.0, 24)] : []
        }
```

- [ ] **Step 6: Run tests and build**

Run: `scripts/test.sh 2>&1 | tail -3` → all tests pass (109 + Tasks 1–5 + 5 new).
Run: `swift build 2>&1 | tail -3` → `Build complete!`.

- [ ] **Step 7: Commit**

```bash
git add Sources/KotobaCore/PetBrain.swift Sources/KotobaCore/CatAnimator.swift \
  Sources/KotobaPet/Walker/FlockController.swift Sources/KotobaPet/UI/PetView.swift \
  Tests/KotobaCoreTests/PetBrainTests.swift Tests/KotobaCoreTests/CatAnimatorTests.swift
git commit -m "feat: quizzing, eating and refusing pet states

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 7: Cảm xúc đổi hành vi — trọng số hoạt động và tốc độ đi

**Files:**
- Modify: `Sources/KotobaCore/IdleDirector.swift`
- Modify: `Sources/KotobaCore/WalkPlanner.swift`
- Test: `Tests/KotobaCoreTests/IdleDirectorTests.swift`, `Tests/KotobaCoreTests/WalkPlannerTests.swift`

**Interfaces:**
- Consumes: `Mood` (Task 2).
- Produces: `IdleDirector.mood: Mood` (var, default `.normal`); `static func weight(of: CatActivity, mood: Mood) -> Int`. `WalkPlanner.speedFactor: CGFloat` (var, default 1) — `currentSpeed` is multiplied by it.

- [ ] **Step 1: Write the failing tests**

Append to `Tests/KotobaCoreTests/IdleDirectorTests.swift`:
```swift
@Test func moodChangesActivityWeights() {
    let all = IdleDirector.catalog(facing: .right)
    func w(_ name: String, _ mood: Mood) -> Int {
        IdleDirector.weight(of: all.first { $0.name == name }!, mood: mood)
    }
    #expect(w("jump", .normal) == 2)
    #expect(w("jump", .happy) == 6)
    #expect(w("jump", .hungry) == 0)
    #expect(w("nap", .hungry) == 6)
    #expect(w("lie", .hungry) == 9)
    #expect(w("lick", .happy) == 4)
    #expect(w("lick", .hungry) == 4)
}

@Test func hungryCatNapsMoreAndNeverJumps() {
    let d = IdleDirector(rng: SeededRNG(seed: 9))
    d.mood = .hungry
    var names: [String] = []
    var t = 0.0
    while t < 3600 {
        _ = d.update(now: at(t), resting: true, facing: .right)
        if let n = d.currentName, names.last != n { names.append(n) }
        t += 0.25
    }
    #expect(!names.contains("jump"))
    #expect(!names.contains("hindLegs"))
    #expect(names.filter { $0 == "nap" || $0 == "lie" }.count * 4 >= names.count) // ≥ 25 %
}
```

Append to `Tests/KotobaCoreTests/WalkPlannerTests.swift`:
```swift
@Test func speedFactorSlowsTheWalk() {
    let p = planner()
    p.speedFactor = 0.5
    #expect(p.tick(now: w0).isMoving)
    let s = p.tick(now: at(1))
    #expect(abs(abs(s.position.x - 5000) - 20) < 0.001)
    #expect(p.currentSpeed == 20)
}
```

- [ ] **Step 2: Run tests to verify they fail**

Run: `scripts/test.sh --filter "IdleDirectorTests|WalkPlannerTests"`
Expected: compile errors `value of type 'IdleDirector' has no member 'mood'`, `… 'speedFactor'`.

- [ ] **Step 3: Implement in `IdleDirector.swift`**

Add to `IdleDirector` (after `lastName`):
```swift
    /// Happy cats play more; hungry cats lie down and nap, and never jump around.
    public var mood: Mood = .normal
```
Add a static:
```swift
    public static func weight(of activity: CatActivity, mood: Mood) -> Int {
        switch mood {
        case .normal:
            return activity.weight
        case .happy:
            return ["jump", "hindLegs", "meow", "swipe"].contains(activity.name) ? activity.weight * 3 : activity.weight
        case .hungry:
            if ["nap", "lie"].contains(activity.name) { return activity.weight * 3 }
            return ["jump", "hindLegs", "swipe"].contains(activity.name) ? 0 : activity.weight
        }
    }
```
Replace the body of `pick(facing:)` after `options` is built:
```swift
        let weights = options.map { Self.weight(of: $0, mood: mood) }
        var roll = Int.random(in: 0..<max(1, weights.reduce(0, +)), using: &rng)
        for (option, weight) in zip(options, weights) {
            if roll < weight { return option }
            roll -= weight
        }
        return options[0]
```

- [ ] **Step 4: Implement in `WalkPlanner.swift`**

Add after `public var lureChance: Double = 0.5`:
```swift
    /// Multiplies walk and run speed (hungry cats are slower).
    public var speedFactor: CGFloat = 1
```
Replace `currentSpeed`:
```swift
    public var currentSpeed: CGFloat { (gait == .run ? Self.runSpeed : Self.speed) * speedFactor }
```

- [ ] **Step 5: Run tests**

Run: `scripts/test.sh 2>&1 | tail -3` → all pass.

- [ ] **Step 6: Commit**

```bash
git add Sources/KotobaCore/IdleDirector.swift Sources/KotobaCore/WalkPlanner.swift \
  Tests/KotobaCoreTests/IdleDirectorTests.swift Tests/KotobaCoreTests/WalkPlannerTests.swift
git commit -m "feat: mood shapes idle activities and walking speed

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 8: Nối vào app — `AppModel`, `AppSettings`, `CatSlotModel`

**Files:**
- Modify: `Sources/KotobaPet/AppSettings.swift`
- Modify: `Sources/KotobaPet/CatSlotModel.swift`
- Modify: `Sources/KotobaPet/AppModel.swift`
- Modify: `Sources/KotobaPet/AppDelegate.swift:17-20`

**Interfaces:**
- Consumes: everything from Tasks 1–7.
- Produces (used by Tasks 9–10):
  - `AppModel`: observed `quizEnabled: Bool`, `quizChance: Double`, `quizTimeout: TimeInterval`, `inventory: [String: Int]`, `feedingSlot: Int?`; methods `answerQuiz(_ slot: Int, choice: Int)`, `feed(_ slot: Int, foodID: String)`, `closeFeedMenu()`, `bagCount(_ foodID: String) -> Int`, `setQuizEnabled(_:)`, `setQuizChance(_:)`, `setQuizTimeout(_:)`; `init(folderURL:progressURL:lifeURL:)`; `pokePet` now also toggles the feed menu.
  - `CatSlotModel`: `quiz: Quiz?`, `quizPhase: QuizPhase?`, `quizRemaining: Int`, `quizReward: Food?`, `mood: Mood`, `fullness: Int`.

App target has no unit tests; verify with `swift build` and the whole test suite.

- [ ] **Step 1: Settings**

Append inside `AppSettings` (before `backgroundOpacity`):
```swift
    /// Cats sometimes ask about the word that just left their sign.
    var quizEnabled: Bool {
        get { defaults.object(forKey: "quizEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "quizEnabled") }
    }

    /// Chance per word change that the cat asks instead. Default 15 %.
    var quizChance: Double {
        get { defaults.object(forKey: "quizChance") as? Double ?? 0.15 }
        set { defaults.set(newValue, forKey: "quizChance") }
    }

    /// Seconds the cat waits for an answer. Default 30.
    var quizTimeout: TimeInterval {
        get { let v = defaults.double(forKey: "quizTimeout"); return v > 0 ? v : 30 }
        set { defaults.set(newValue, forKey: "quizTimeout") }
    }
```

- [ ] **Step 2: `CatSlotModel`**

Add properties after `wordChangeID`:
```swift
    /// The running quiz on this cat, if any, with its phase, seconds left and the dropped food.
    private(set) var quiz: Quiz?
    private(set) var quizPhase: QuizPhase?
    private(set) var quizRemaining = 0
    private(set) var quizReward: Food?
    private(set) var mood: Mood = .normal
    /// 0–100, rounded.
    private(set) var fullness = Int(CatNeeds.startFullness)
```
Add methods after `apply(...)`:
```swift
    func applyQuiz(_ quiz: Quiz?, phase: QuizPhase?, remaining: Int, reward: Food?) {
        set(\.quiz, quiz)
        set(\.quizPhase, phase)
        set(\.quizRemaining, remaining)
        set(\.quizReward, reward)
    }

    func applyNeeds(mood: Mood, fullness: Int) {
        set(\.mood, mood)
        set(\.fullness, fullness)
    }
```

- [ ] **Step 3: `AppModel` — state and init**

Add observed properties after `selectedFileName`:
```swift
    private(set) var quizEnabled: Bool
    private(set) var quizChance: Double
    private(set) var quizTimeout: TimeInterval
    /// Shared food bag: food id → count.
    private(set) var inventory: [String: Int] = [:]
    /// The cat whose feed menu is open (inside its expanded card / the corner card).
    private(set) var feedingSlot: Int?
```
Add plumbing after `private let progress: ProgressStore`:
```swift
    @ObservationIgnored private let life: PetLifeStore
    @ObservationIgnored private let quizDesk = QuizDesk()
    /// Food dropped by the current quiz (shown on its card until it ends).
    @ObservationIgnored private var quizReward: Food?
```
Change the init signature to `init(folderURL: URL, progressURL: URL, lifeURL: URL)`; after `self.progress = …` add `self.life = PetLifeStore(fileURL: lifeURL)`; after `autoSpeak = settings.autoSpeak` add:
```swift
        quizEnabled = settings.quizEnabled
        quizChance = settings.quizChance
        quizTimeout = settings.quizTimeout
```
and as the last line of `init`:
```swift
        inventory = life.data.inventory
```

`AppDelegate.swift` — replace `model = AppModel(folderURL: folder, progressURL: progressURL)` with:
```swift
        let lifeURL = progressURL.deletingLastPathComponent().appendingPathComponent("pet-life.json")
        model = AppModel(folderURL: folder, progressURL: progressURL, lifeURL: lifeURL)
```

- [ ] **Step 4: `AppModel` — quiz flow**

Replace `tick()`:
```swift
    private func tick() {
        let now = Date()
        if let d = dealer {
            let before = (0..<d.slotCount).map { d.word($0) }
            for slot in d.tickSlots(now: now) {
                if slot < before.count, let old = before[slot], startQuiz(slot, about: old, now: now) { continue }
                wordDidChange(slot, now: now)
            }
        }
        tickQuiz(now: now)
        brains.forEach { $0.tick(now: now) }
        refresh()
    }
```
Add in `// MARK: Private`:
```swift
    /// Sometimes the word that just left the cat's sign comes back as a question. The new word
    /// waits in the dealer and shows once the quiz ends.
    private func startQuiz(_ slot: Int, about word: VocabWord, now: Date) -> Bool {
        guard quizEnabled, let d = dealer, brains.indices.contains(slot), brains[slot].state == .idle,
              quizDesk.maybeStart(slot: slot, word: word, in: d.set, chance: quizChance,
                                  timeout: quizTimeout, now: now)
        else { return false }
        quizReward = nil
        if feedingSlot == slot { feedingSlot = nil }
        brains[slot].setQuizzing(true, now: now)
        cats[slot].wordChanged()
        return true
    }

    private func tickQuiz(now: Date) {
        guard let slot = quizDesk.slot, let session = quizDesk.session else { return }
        session.tick(now: now)
        if session.phase != .asking { brain(slot)?.setQuizzing(false, now: now) }
        if quizDesk.finishIfDone(now: now) != nil {
            quizReward = nil
            wordDidChange(slot, now: now)
        }
    }

    /// Set, cats, visibility or the feature changed under a running quiz: drop it, no reward.
    private func cancelQuiz(now: Date) {
        guard let slot = quizDesk.cancel() else { return }
        quizReward = nil
        brain(slot)?.setQuizzing(false, now: now)
        if cats.indices.contains(slot) { cats[slot].wordChanged() }
    }
```
In `wordDidChange`, change the auto-speak condition so a quizzing cat stays quiet:
```swift
        if settings.autoSpeak, quizDesk.slot != slot, let word = dealer?.word(slot) {
```
Add `cancelQuiz(now: now)` as the first line of `activate(_:now:)`; as the line after `let now = Date()` in `setCats(_:)`; and in `setPanelVisible(_:)` after `let now = Date()`: `if !visible { cancelQuiz(now: now) }`.

Add in `// MARK: User actions (per cat)`:
```swift
    func answerQuiz(_ slot: Int, choice: Int) {
        guard let session = quizDesk.session(for: slot) else { return }
        let now = Date()
        userInteracted()
        guard let phase = session.answer(choice, now: now) else { return }
        brain(slot)?.setQuizzing(false, now: now)
        if phase == .correct {
            let food = FoodCatalog.roll()
            life.add(food)
            inventory = life.data.inventory
            quizReward = food
            brain(slot)?.markedKnown(now: now) // happy hop
        }
        refresh()
    }
```

- [ ] **Step 5: `AppModel` — feeding**

Replace `pokePet`:
```swift
    /// Click on a cat: it reacts, and its feed menu opens (or closes). Not while it asks.
    func pokePet(_ slot: Int) {
        brain(slot)?.poked(now: Date())
        feedingSlot = feedingSlot == slot || quizDesk.slot == slot ? nil : slot
        refresh()
    }

    func closeFeedMenu() {
        if feedingSlot != nil { feedingSlot = nil }
    }

    func bagCount(_ foodID: String) -> Int { inventory[foodID] ?? 0 }

    func feed(_ slot: Int, foodID: String) {
        guard cats.indices.contains(slot), let food = FoodCatalog.food(id: foodID), life.count(food.id) > 0
        else { return }
        let now = Date()
        let catID = cats[slot].skin.id
        var needs = life.needs(for: catID, now: now)
        switch needs.feed(food, now: now) {
        case .ate:
            life.take(food)
            life.setNeeds(needs, for: catID)
            inventory = life.data.inventory
            brain(slot)?.ate(treat: food.isTreat, now: now)
        case .full:
            brain(slot)?.refused(now: now)
        }
        feedingSlot = nil
        refresh()
    }
```

- [ ] **Step 6: `AppModel` — settings setters**

Add in `// MARK: Settings`:
```swift
    func setQuizEnabled(_ on: Bool) {
        settings.quizEnabled = on
        quizEnabled = on
        if !on { cancelQuiz(now: Date()); refresh() }
    }

    func setQuizChance(_ value: Double) {
        settings.quizChance = value
        quizChance = value
    }

    func setQuizTimeout(_ value: TimeInterval) {
        settings.quizTimeout = value
        quizTimeout = value
    }
```

- [ ] **Step 7: `AppModel.refresh()` — publish quiz and needs**

Inside the `for cat in cats` loop of `refresh()`, before `cat.apply(...)`:
```swift
            let needs = life.needs(for: cat.skin.id, now: now)
            let mood = needs.mood(at: now)
            cat.applyNeeds(mood: mood, fullness: Int(needs.fullness(at: now).rounded()))
            directors[i].mood = mood
            let session = quizDesk.session(for: i)
            cat.applyQuiz(session?.quiz, phase: session?.phase,
                          remaining: Int((session?.remaining(now: now) ?? 0).rounded(.up)),
                          reward: session == nil ? nil : quizReward)
```

- [ ] **Step 8: Build and test**

Run: `swift build 2>&1 | tail -3` → `Build complete!`
Run: `scripts/test.sh 2>&1 | tail -1` → all tests pass.

- [ ] **Step 9: Commit**

```bash
git add Sources/KotobaPet/AppSettings.swift Sources/KotobaPet/CatSlotModel.swift \
  Sources/KotobaPet/AppModel.swift Sources/KotobaPet/AppDelegate.swift
git commit -m "feat: wire quizzes, food bag and fullness into the app model

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 9: Giao diện — thẻ câu hỏi, ô cho ăn, đàn mèo

**Files:**
- Create: `Sources/KotobaPet/UI/QuizCardView.swift`
- Create: `Sources/KotobaPet/UI/FeedMenuView.swift`
- Modify: `Sources/KotobaPet/UI/WalkerView.swift`
- Modify: `Sources/KotobaPet/UI/ContentView.swift`
- Modify: `Sources/KotobaPet/Walker/FlockController.swift`

**Interfaces:**
- Consumes: `AppModel` / `CatSlotModel` members from Task 8; `PetView.hungry` from Task 6; `WalkPlanner.speedFactor` from Task 7.
- Produces: `QuizCardView(cat:interactive:onAnswer:)`, `FeedMenuView(model:cat:)`.

- [ ] **Step 1: `QuizCardView`**

`Sources/KotobaPet/UI/QuizCardView.swift`:
```swift
import SwiftUI
import KotobaCore

/// The question on a cat's sign: the word, four meanings, a countdown, then the result.
struct QuizCardView: View {
    let cat: CatSlotModel
    /// Buttons only where the window takes clicks (expanded card, corner panel).
    let interactive: Bool
    let onAnswer: (Int) -> Void

    var body: some View {
        if let quiz = cat.quiz {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(quiz.word.word).font(.system(size: 22, weight: .bold)).lineLimit(2)
                    Spacer(minLength: 6)
                    Text(status).font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                }
                if let reading = quiz.word.reading, reading != quiz.word.word {
                    Text(reading).font(.system(size: 11)).foregroundStyle(.white.opacity(0.85))
                }
                ForEach(Array(quiz.choices.enumerated()), id: \.offset) { i, choice in
                    row(i, choice, quiz: quiz)
                }
                if let reward = cat.quizReward {
                    Text("Đúng rồi! +1 \(reward.emoji) \(reward.name)")
                        .font(.system(size: 12, weight: .semibold))
                } else if cat.quizPhase == .timedOut {
                    Text("Hết giờ~").font(.system(size: 12, weight: .semibold))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var status: String {
        switch cat.quizPhase {
        case .asking?: return "⏱\(cat.quizRemaining)"
        case .correct?: return "✅"
        case .wrong?: return "❌"
        case .timedOut?: return "⌛"
        case nil: return ""
        }
    }

    @ViewBuilder
    private func row(_ i: Int, _ text: String, quiz: Quiz) -> some View {
        let label = Text("\(i + 1). \(text)")
            .font(.system(size: 12, weight: .medium))
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(fill(i, quiz: quiz)))
            .contentShape(Rectangle())
        if interactive && cat.quizPhase == .asking {
            Button { onAnswer(i) } label: { label }.buttonStyle(.plain)
        } else {
            label
        }
    }

    private func fill(_ i: Int, quiz: Quiz) -> Color {
        switch cat.quizPhase {
        case .asking?, nil:
            return .white.opacity(0.14)
        case .correct?, .timedOut?:
            return i == quiz.correctIndex ? .green.opacity(0.6) : .white.opacity(0.06)
        case .wrong(let chosen)?:
            if i == quiz.correctIndex { return .green.opacity(0.6) }
            return i == chosen ? .red.opacity(0.6) : .white.opacity(0.06)
        }
    }
}
```

- [ ] **Step 2: `FeedMenuView`**

`Sources/KotobaPet/UI/FeedMenuView.swift`:
```swift
import SwiftUI
import KotobaCore

/// Opens when the cat is clicked: the shared bag, one button per food the bag has.
struct FeedMenuView: View {
    let model: AppModel
    let cat: CatSlotModel

    var body: some View {
        let foods = FoodCatalog.all.filter { model.bagCount($0.id) > 0 }
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Cho ăn").font(.system(size: 14, weight: .semibold))
                Spacer(minLength: 6)
                Text("\(moodIcon) No \(cat.fullness)/100")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.85))
            }
            if foods.isEmpty {
                Text("Trả lời đúng để kiếm đồ ăn").font(.system(size: 12)).foregroundStyle(.white.opacity(0.85))
            } else {
                HStack(spacing: 8) {
                    ForEach(foods) { food in
                        Button { model.feed(cat.slot, foodID: food.id) } label: {
                            VStack(spacing: 1) {
                                Text(food.emoji).font(.system(size: 22))
                                Text("\(food.name) ×\(model.bagCount(food.id))").font(.system(size: 10))
                            }
                            .padding(4)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                        .help("+\(Int(food.fullness)) no")
                    }
                }
            }
        }
    }

    private var moodIcon: String {
        switch cat.mood {
        case .happy: return "😺"
        case .normal: return "🐱"
        case .hungry: return "😿"
        }
    }
}
```

- [ ] **Step 3: `WalkerView`**

In `body`, replace the branch chain at the top of the `VStack`:
```swift
            if walker.isExpanded {
                expandedCard.padding(.bottom, 4)
            } else if cat.quiz != nil {
                quizSign
                    .transition(.opacity)
                    .padding(.bottom, walker.signLift)
            } else if !signTitle.isEmpty {
```
(the `sign` branch that follows stays unchanged). Add `hungry: cat.mood == .hungry` as the last argument of the `PetView(...)` call.

Add after `sign`:
```swift
    /// Read-only question on the sign; hovering the cat opens the card with buttons.
    private var quizSign: some View {
        QuizCardView(cat: cat, interactive: false) { _ in }
            .frame(width: Self.maxSignWidth, alignment: .leading)
            .foregroundStyle(.white)
            .modifier(LegibleText())
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(max(model.backgroundOpacity, 0.45))))
    }
```
In `expandedCard`, replace the `HStack { Spacer…; ControlBar… }` and the `Group { … }` with:
```swift
            if cat.quiz == nil {
                HStack {
                    Spacer(minLength: 0)
                    ControlBar(model: model, cat: cat)
                }
            }
            Group {
                if cat.quiz != nil {
                    QuizCardView(cat: cat, interactive: true) { model.answerQuiz(cat.slot, choice: $0) }
                } else if model.feedingSlot == cat.slot {
                    FeedMenuView(model: model, cat: cat)
                } else if let word = cat.word, !model.isAllKnown {
                    VocabCardView(word: word, showKnownBadge: cat.isKnown)
                } else {
                    Text(signTitle).font(.system(size: 15, weight: .semibold))
                }
            }
```

- [ ] **Step 4: `ContentView` (corner mode)**

Add `hungry: cat.mood == .hungry` as the last argument of the `PetView(...)` call.
In `card`, replace the `Group { … }` content with:
```swift
            if cat.quiz != nil {
                QuizCardView(cat: cat, interactive: true) { model.answerQuiz(cat.slot, choice: $0) }
            } else if model.feedingSlot == cat.slot {
                FeedMenuView(model: model, cat: cat)
            } else if !model.hasSets {
                Text("Chưa có từ nào~\nThả file JSON vào thư mục nhé!")
                    .font(.system(size: 14))
                    .onTapGesture { model.openFolder() }
            } else if model.isAllKnown {
                Text("Hết từ rồi! Chọn bộ khác nhé")
                    .font(.system(size: 15, weight: .semibold))
            } else if let word = cat.word {
                VocabCardView(word: word, showKnownBadge: cat.isKnown)
                    .id(cat.wordChangeID)
                    .transition(.opacity)
            }
```
Change the hover overlay condition from `if hovering {` to `if hovering && cat.quiz == nil {`.
In the `HoverReader` closure add after `if inside { model.userInteracted() }`:
```swift
            if !inside { model.closeFeedMenu() }
```

- [ ] **Step 5: `FlockController`**

Replace the `lureChance` constant:
```swift
    /// Share of legs that head for the cursor when "Quấn chủ" is on: happy cats stick closer.
    private static func lureChance(for mood: Mood) -> Double {
        switch mood {
        case .happy: return 0.7
        case .normal: return 0.5
        case .hungry: return 0.3
        }
    }
    /// Hungry cats walk slower.
    private static let hungrySpeed: CGFloat = 0.6
```
In `setFollowCursor(_:)` replace the loop body with:
```swift
        for a in actors { a.planner.lureChance = on ? Self.lureChance(for: model.cats[a.slot].mood) : 0 }
```
In `makePlanner(for:start:now:)` replace the last line with:
```swift
        p.lureChance = followCursor ? Self.lureChance(for: model.cats[a.slot].mood) : 0
```
In `step(_:now:)`, right after `let cat = model.cats[a.slot]`:
```swift
        if cat.quiz != nil, a.script != nil { cancelScript(a) } // a quiz stops any interaction
        a.planner.speedFactor = cat.mood == .hungry ? Self.hungrySpeed : 1
        a.planner.lureChance = followCursor ? Self.lureChance(for: cat.mood) : 0
```
Note: `let scripted = a.script != nil` is computed before this point from the old script; move the three lines above `let scriptHolds = runScript(a, now: now)` and declare `let cat = model.cats[a.slot]` there instead (delete the later duplicate `let cat` line).

In `runSocial(now:)`, extend `free`:
```swift
                let free = !a.state.isExpanded && !hidden && a.script == nil && cat.petState == .idle
                    && cat.quiz == nil && a.crossing == nil && a.planner.exiting == nil
```
In `updateHover(now:)`, inside `if let old = expandedSlot { … }` add:
```swift
            if model.feedingSlot == old { model.closeFeedMenu() }
```

- [ ] **Step 6: Build and test**

Run: `swift build 2>&1 | tail -3` → `Build complete!`
Run: `scripts/test.sh 2>&1 | tail -1` → all pass.

- [ ] **Step 7: Commit**

```bash
git add Sources/KotobaPet/UI/QuizCardView.swift Sources/KotobaPet/UI/FeedMenuView.swift \
  Sources/KotobaPet/UI/WalkerView.swift Sources/KotobaPet/UI/ContentView.swift \
  Sources/KotobaPet/Walker/FlockController.swift
git commit -m "feat: quiz card, feed menu and mood-driven walking

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 10: Cài đặt — mục "Đố từ"

**Files:**
- Modify: `Sources/KotobaPet/Settings/SettingsView.swift`

**Interfaces:**
- Consumes: `AppModel.quizEnabled/quizChance/quizTimeout`, setters, `bagCount` (Task 8); `FoodCatalog.all` (Task 1).

- [ ] **Step 1: Add the section**

In `enum Section` add the case (order matters for the sidebar):
```swift
        case cats = "Mèo", display = "Hiển thị", vocab = "Từ vựng", quiz = "Đố từ", system = "Hệ thống"
```
In `icon` add `case .quiz: "questionmark.bubble"`. In the detail `switch` add `case .quiz: QuizPane(model: model)`.

Add the pane after `VocabPane`:
```swift
private struct QuizPane: View {
    let model: AppModel

    private static let chances: [(Double, String)] = [
        (0.05, "5%"), (0.15, "15%"), (0.3, "30%"), (0.5, "50%"), (1, "Luôn hỏi"),
    ]
    private static let timeouts: [(TimeInterval, String)] = [
        (15, "15 giây"), (30, "30 giây"), (60, "1 phút"), (120, "2 phút"),
    ]

    var body: some View {
        Text("Thỉnh thoảng một con mèo hỏi lại nghĩa của từ vừa hiện. Trả lời đúng thì rớt đồ ăn vào túi; "
             + "bấm vào mèo để cho nó ăn.")
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        Toggle("Mèo đố từ", isOn: Binding(get: { model.quizEnabled }, set: { model.setQuizEnabled($0) }))
        Picker("Tỉ lệ hỏi mỗi lần đổi từ", selection: Binding(get: { model.quizChance },
                                                             set: { model.setQuizChance($0) })) {
            ForEach(Self.chances, id: \.0) { Text($0.1).tag($0.0) }
        }
        .frame(maxWidth: 360)
        .disabled(!model.quizEnabled)
        Picker("Thời gian chờ trả lời", selection: Binding(get: { model.quizTimeout },
                                                          set: { model.setQuizTimeout($0) })) {
            ForEach(Self.timeouts, id: \.0) { Text($0.1).tag($0.0) }
        }
        .frame(maxWidth: 360)
        .disabled(!model.quizEnabled)
        GroupBox {
            HStack(spacing: 16) {
                ForEach(FoodCatalog.all) { food in
                    Text("\(food.emoji) \(food.name) ×\(model.bagCount(food.id))").monospacedDigit()
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text("Túi đồ ăn").font(.headline)
        }
    }
}
```

- [ ] **Step 2: Build**

Run: `swift build 2>&1 | tail -3` → `Build complete!`

- [ ] **Step 3: Commit**

```bash
git add Sources/KotobaPet/Settings/SettingsView.swift
git commit -m "feat: quiz settings pane with the food bag

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```

---

### Task 11: Build app, kiểm tra bằng tay, README

**Files:**
- Modify: `README.md` (thêm mục ngắn "Đố từ & cho ăn")

- [ ] **Step 1: Full test run**

Run: `scripts/test.sh 2>&1 | tail -1` → `Test run with N tests … passed` (N = 109 + new).

- [ ] **Step 2: Build and relaunch the app**

```bash
pkill -x KotobaPet || true
scripts/build-app.sh && open build/KotobaPet.app
```

- [ ] **Step 3: Manual checks** (đặt tạm Cài đặt › Đố từ › "Luôn hỏi", Từ vựng › đổi từ sau "30 giây")
  - Chế độ đi khắp màn hình: sau khi đổi từ, một con ngồi yên, bảng hiện câu hỏi + 4 đáp án + ⏱. Các con khác vẫn đổi từ bình thường, không có con thứ hai hỏi.
  - Hover vào con đang hỏi → thẻ mở rộng có 4 nút; bấm đúng → ô xanh, "Đúng rồi! +1 …", mèo vui; sau ~3 s hiện từ mới và đi tiếp.
  - Bấm sai → ô đỏ + ô xanh. Để yên 30 s → "Hết giờ~", ô đúng tô xanh.
  - Bấm vào một con (hover rồi click) → ô Cho ăn với số lượng; bấm món → mèo ăn ~2 s, túi giảm. Bấm lại khi no → mèo quay đi 💢, túi không giảm. Rời chuột → ô đóng.
  - Chế độ góc: câu hỏi và cho ăn hoạt động trong thẻ.
  - Mở `~/Library/Application Support/KotobaPet/pet-life.json` → có `inventory` và `cats` theo skin id.
  - Sửa tay `fullness` của một con thành 10 → mở lại app → con đó có 🍚, đi chậm, ngủ nhiều.
  - Đặt lại tỉ lệ 15% và khoảng đổi từ như cũ.

- [ ] **Step 4: README**

Thêm vào `README.md` sau mục "Nạp từ vựng":
```markdown
## Đố từ & cho ăn

Thỉnh thoảng (mặc định 15% mỗi lần đổi từ) một con mèo hỏi lại nghĩa của từ vừa hiện. Rê chuột vào mèo để chọn đáp án trong 30 giây. Trả lời đúng thì rớt đồ ăn (🌰 Hạt, 🐟 Cá khô, hiếm có 🍲 Súp thưởng) vào túi chung. Bấm vào mèo để cho ăn. Mỗi con có điểm no riêng, giảm dần theo thời gian: no thì vui và nghịch hơn, đói thì nằm nhiều và đi chậm. Chỉnh trong 🐾 › Cài đặt… › Đố từ. Dữ liệu lưu ở `~/Library/Application Support/KotobaPet/pet-life.json`.
```

- [ ] **Step 5: Commit**

```bash
git add README.md
git commit -m "docs: quiz and feeding in the README

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
```
