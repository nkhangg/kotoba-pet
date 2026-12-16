# Vật phẩm và thanh Vui — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Thanh Vui riêng từng con quyết định cách mèo cư xử; bốn vật phẩm (bát, bóng, nệm, hộp) mà chủ đặt ra màn hình và mèo tự tới dùng.

**Architecture:** Luật thuần trong `KotobaCore` (có test): `PetNeeds` thêm Vui, `Item`/bát, `BallPhysics`, `ItemDirector` (giống `SocialDirector`, ra `Script`), `ScriptStep` thêm bước vật phẩm. App: `ItemController` (file mới) quản lý view vật phẩm trên overlay của `FlockController`; `FlockController` chạy director và các bước mới; `AppModel` giữ danh sách vật phẩm, cộng/trừ Vui.

**Tech Stack:** Swift 6 toolchain (language mode 5), SwiftUI + AppKit + Core Animation, Swift Testing, Python/PIL cho hình pixel.

Spec: `docs/superpowers/specs/2026-12-15-items-happiness-design.md`

## Global Constraints

- Test: `scripts/test.sh` (lọc: `scripts/test.sh --filter <Tên>`); build app target: `swift build 2>&1 | grep -E "error|Build complete"`.
- Shell là zsh: script nhiều dòng có vòng lặp chạy bằng `bash <<'EOF' … EOF`.
- Tên hằng toàn cục trong test phải `private` và không trùng (đã có `t0` không-private trong `WordDealerTests`).
- Thời gian và random luôn truyền vào được (test xác định).
- Vui: mặc định 100; sai −10; hết giờ −5; ăn +5 (súp +15); đập bóng +8; xong nệm/hộp +5; vuốt ve +2 (≤ 1 lần/phút/con); đói (No < 30) −4/giờ. Ngưỡng: ≥ 70 `happy`, < 30 `sluggish`, còn lại `normal`.
- Bát: tối đa 5 phần, một loại; mèo No < 50 lại ăn, đói nhất trước; ăn 3 s.
- Mỗi vật phẩm mỗi lúc một con. Chỉ mèo cùng màn hình. Chỉ chế độ đi lại.
- Hình pixel hiển thị 1.5 pt / pixel, viền `#120E14`.
- Commit kết thúc bằng `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`; nhánh `feat/items`.

---

### Task 1: Thanh Vui trong `PetNeeds`; `Mood` theo Vui

**Files:**
- Modify: `Sources/KotobaCore/PetNeeds.swift`
- Modify: `Sources/KotobaCore/IdleDirector.swift` (`.hungry` → `.sluggish`)
- Modify: `Sources/KotobaPet/Walker/FlockController.swift` (`.hungry` → `.sluggish`)
- Modify: `Sources/KotobaPet/UI/FeedMenuView.swift`, `Sources/KotobaPet/UI/WalkerView.swift`, `Sources/KotobaPet/UI/ContentView.swift`
- Modify: `Sources/KotobaPet/PetSlotModel.swift`, `Sources/KotobaPet/AppModel.swift` (`refresh`)
- Modify: `scripts/make-pixel-icons.py` (`mood-hungry` → `mood-sluggish`), regenerate icons
- Test: `Tests/KotobaCoreTests/PetNeedsTests.swift`, `Tests/KotobaCoreTests/IdleDirectorTests.swift`

**Interfaces:**
- Produces: `enum Mood { happy, normal, sluggish }`; `enum HappinessEvent { wrongAnswer, timedOut, ate(Food), kickedBall, rested, petted; var amount: Double }`; `PetNeeds.happiness` (stored), `init(fullness:happiness:at:)`, `func happiness(at:) -> Double`, `func isHungry(at:) -> Bool`, `mutating func apply(_ event: HappinessEvent, now:)`; statics `maxHappiness = 100`, `happinessDropPerHungryHour = 4`, `sluggishBelow = 30` (`happyFrom = 70` now refers to Vui). `PetSlotModel.happiness: Int`, `PetSlotModel.isHungry: Bool`, `applyNeeds(mood:fullness:happiness:hungry:)`.

- [ ] **Step 1: Rewrite the tests**

Replace `moodThresholds` in `PetNeedsTests.swift` and append:
```swift
@Test func moodFollowsHappiness() {
    #expect(PetNeeds(fullness: 10, happiness: 70, at: n0).mood(at: n0) == .happy)
    #expect(PetNeeds(fullness: 90, happiness: 69, at: n0).mood(at: n0) == .normal)
    #expect(PetNeeds(fullness: 90, happiness: 30, at: n0).mood(at: n0) == .normal)
    #expect(PetNeeds(fullness: 90, happiness: 29, at: n0).mood(at: n0) == .sluggish)
}

@Test func happinessStartsFull() {
    #expect(PetNeeds(at: n0).happiness(at: n0) == 100)
}

@Test func happinessDropsOnlyWhileHungry() {
    // Fullness 40 → hungry (below 30) after 2 h; 5 h later that is 3 hungry hours = −12.
    let n = PetNeeds(fullness: 40, happiness: 80, at: n0)
    #expect(n.happiness(at: h(2)) == 80)
    #expect(n.happiness(at: h(5)) == 68)
    #expect(!n.isHungry(at: h(1)))
    #expect(n.isHungry(at: h(2.5)))
}

@Test func eventsChangeHappinessAndClamp() {
    var n = PetNeeds(fullness: 60, happiness: 95, at: n0)
    n.apply(.kickedBall, now: n0)
    #expect(n.happiness(at: n0) == 100)
    n.apply(.wrongAnswer, now: n0)
    n.apply(.timedOut, now: n0)
    #expect(n.happiness(at: n0) == 85)
    n.apply(.ate(soup), now: n0)
    #expect(n.happiness(at: n0) == 100)
    var low = PetNeeds(fullness: 60, happiness: 3, at: n0)
    low.apply(.wrongAnswer, now: n0)
    #expect(low.happiness(at: n0) == 0)
}

@Test func eventKeepsFullnessDecay() {
    var n = PetNeeds(fullness: 60, happiness: 50, at: n0)
    n.apply(.petted, now: h(2))
    #expect(n.fullness(at: h(2)) == 50)
    #expect(n.happiness(at: h(2)) == 52)
}

@Test func oldFileWithoutHappinessDecodesFull() throws {
    let json = #"{"fullness": 40, "at": "2026-12-14T08:00:00Z"}"#
    let d = JSONDecoder()
    d.dateDecodingStrategy = .iso8601
    let n = try d.decode(PetNeeds.self, from: Data(json.utf8))
    #expect(n.happiness == 100)
    #expect(n.fullness == 40)
}
```
In `IdleDirectorTests.swift` replace every `.hungry` with `.sluggish` and rename `hungryCatNapsMoreAndNeverJumps` → `sluggishCatNapsMoreAndNeverJumps`.

- [ ] **Step 2: Run — expect compile errors** (`scripts/test.sh 2>&1 | grep -m3 error:` → `has no member 'sluggish'`).

- [ ] **Step 3: Implement `PetNeeds.swift`** (whole file):
```swift
import Foundation

/// How the cat behaves, from its happiness (Vui).
public enum Mood: String, Sendable {
    case happy, normal, sluggish
}

public enum FeedResult: Equatable, Sendable {
    case ate, full
}

/// Things that change a cat's happiness.
public enum HappinessEvent: Equatable, Sendable {
    case wrongAnswer, timedOut, ate(Food), kickedBall, rested, petted

    public var amount: Double {
        switch self {
        case .wrongAnswer: return -10
        case .timedOut: return -5
        case .ate(let food): return food.isTreat ? 15 : 5
        case .kickedBall: return 8
        case .rested: return 5
        case .petted: return 2
        }
    }
}

/// One cat's fullness (No) and happiness (Vui), stored with the moment they were measured.
/// Fullness drops 5 an hour; while it is below 30 happiness drops 4 an hour. Both also while
/// the app is closed, never below 0.
public struct PetNeeds: Codable, Equatable, Sendable {
    public static let maxFullness: Double = 100
    public static let startFullness: Double = 60
    public static let dropPerHour: Double = 5
    /// Fullness below this is hungry.
    public static let hungryBelow: Double = 30
    /// From here the cat counts as full and refuses food.
    public static let fullFrom: Double = 99
    public static let maxHappiness: Double = 100
    public static let happinessDropPerHungryHour: Double = 4
    /// Happiness thresholds for `Mood`.
    public static let happyFrom: Double = 70
    public static let sluggishBelow: Double = 30

    public private(set) var fullness: Double
    public private(set) var happiness: Double
    public private(set) var at: Date

    public init(fullness: Double = PetNeeds.startFullness, happiness: Double = PetNeeds.maxHappiness, at: Date) {
        self.fullness = min(Self.maxFullness, max(0, fullness))
        self.happiness = min(Self.maxHappiness, max(0, happiness))
        self.at = at
    }

    private enum CodingKeys: String, CodingKey { case fullness, happiness, at }

    /// Files written before happiness existed have none: those cats start happy.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        fullness = try c.decode(Double.self, forKey: .fullness)
        happiness = try c.decodeIfPresent(Double.self, forKey: .happiness) ?? Self.maxHappiness
        at = try c.decode(Date.self, forKey: .at)
    }

    public func fullness(at now: Date) -> Double {
        let hours = max(0, now.timeIntervalSince(at)) / 3600
        return max(0, fullness - hours * Self.dropPerHour)
    }

    /// Hours since `at` spent below `hungryBelow` (fullness falls linearly, so this is exact).
    private func hungryHours(until now: Date) -> Double {
        let hours = max(0, now.timeIntervalSince(at)) / 3600
        let untilHungry = max(0, (fullness - Self.hungryBelow) / Self.dropPerHour)
        return max(0, hours - untilHungry)
    }

    public func happiness(at now: Date) -> Double {
        max(0, happiness - hungryHours(until: now) * Self.happinessDropPerHungryHour)
    }

    public func isHungry(at now: Date) -> Bool { fullness(at: now) < Self.hungryBelow }

    public func mood(at now: Date) -> Mood {
        let h = happiness(at: now)
        if h >= Self.happyFrom { return .happy }
        if h < Self.sluggishBelow { return .sluggish }
        return .normal
    }

    public mutating func feed(_ food: Food, now: Date) -> FeedResult {
        let current = fullness(at: now)
        guard current < Self.fullFrom else { return .full }
        settle(now)
        fullness = min(Self.maxFullness, current + food.fullness)
        return .ate
    }

    public mutating func apply(_ event: HappinessEvent, now: Date) {
        settle(now)
        happiness = min(Self.maxHappiness, max(0, happiness + event.amount))
    }

    /// Bakes the decay up to `now` into the stored values.
    private mutating func settle(_ now: Date) {
        let f = fullness(at: now), h = happiness(at: now)
        fullness = f
        happiness = h
        at = now
    }
}
```
Note: `PetNeedsTests` already has `private let soup`.

- [ ] **Step 4: `IdleDirector.swift`** — in `weight(of:mood:)` rename `case .hungry:` → `case .sluggish:`; doc comment "hungry cats" → "sluggish cats".

- [ ] **Step 5: App call sites**
  - `FlockController.swift`: `case .hungry: return 0.3` → `case .sluggish: return 0.3`; rename `hungrySpeed` → `sluggishSpeed` (doc: "Sluggish cats walk slower.") and `cat.mood == .hungry ? Self.hungrySpeed` → `cat.mood == .sluggish ? Self.sluggishSpeed`.
  - `PetSlotModel.swift`: add `private(set) var happiness = 100` and `private(set) var isHungry = false`; change `applyNeeds` to:
```swift
    func applyNeeds(mood: Mood, fullness: Int, happiness: Int, hungry: Bool) {
        set(\.mood, mood)
        set(\.fullness, fullness)
        set(\.happiness, happiness)
        set(\.isHungry, hungry)
    }
```
  - `AppModel.refresh()`: replace the `applyNeeds` line with
```swift
            cat.applyNeeds(mood: mood, fullness: Int(needs.fullness(at: now).rounded()),
                           happiness: Int(needs.happiness(at: now).rounded()), hungry: needs.isHungry(at: now))
```
  - `WalkerView.swift`, `ContentView.swift`: `hungry: cat.mood == .hungry` → `hungry: cat.isHungry`.
  - `FeedMenuView.swift`: `case .hungry: return "😿"` → `case .sluggish: return "😿"`; replace `Text("No \(cat.fullness)/100")` with `Text("No \(cat.fullness) · Vui \(cat.happiness)")`.
  - `scripts/make-pixel-icons.py`: rename `def mood_hungry` → `def mood_sluggish` and its dict entry to `"mood-sluggish": mood_sluggish`; then `rm Resources/Icons/icon-mood-hungry.png && python3 scripts/make-pixel-icons.py`.

- [ ] **Step 6: Test + build** — `scripts/test.sh 2>&1 | grep -E "✘|Test run with"` all pass; `swift build` complete.

- [ ] **Step 7: Commit** — `git add -A Sources Tests scripts Resources/Icons && git commit -m "feat: happiness (Vui) per cat; mood follows happiness"` (+ Co-Authored-By).

---

### Task 2: Sự kiện làm thay đổi Vui trong `AppModel`

**Files:** Modify `Sources/KotobaPet/AppModel.swift`

**Interfaces:**
- Consumes: `HappinessEvent`, `PetNeeds.apply` (Task 1).
- Produces: `func cheer(_ slot: Int, _ event: HappinessEvent)` (internal; Task 9 uses it). `static let pettingCooldown: TimeInterval = 60`.

- [ ] **Step 1: Add state** (plumbing section):
```swift
    @ObservationIgnored private var lastPetted: [Int: Date] = [:]
    /// The running quiz already cost the cat its −5 for timing out.
    @ObservationIgnored private var quizTimeoutCounted = false
    static let pettingCooldown: TimeInterval = 60
```
- [ ] **Step 2: Add `cheer`** (user actions section):
```swift
    /// Changes a cat's happiness (Vui) and saves it.
    func cheer(_ slot: Int, _ event: HappinessEvent) {
        guard cats.indices.contains(slot) else { return }
        let now = Date()
        let id = cats[slot].skin.id
        var needs = life.needs(for: id, now: now)
        needs.apply(event, now: now)
        life.setNeeds(needs, for: id)
        refresh()
    }
```
- [ ] **Step 3: Hook the events**
  - `pokePet`: after `brain(slot)?.poked(now: Date())` add
```swift
        let now = Date()
        if lastPetted[slot].map({ now.timeIntervalSince($0) >= Self.pettingCooldown }) ?? true {
            lastPetted[slot] = now
            cheer(slot, .petted)
        }
```
  - `feed`: in `case .ate:` add `needs.apply(.ate(food), now: now)` before `life.setNeeds(needs, for: catID)`.
  - `answerQuiz`: after the `if phase == .correct { … }` block add `if case .wrong = phase { cheer(slot, .wrongAnswer) }`.
  - `startQuiz`: after `quizReward = nil` add `quizTimeoutCounted = false`.
  - `tickQuiz`: after `session.tick(now: now)` add
```swift
        if session.phase == .timedOut, !quizTimeoutCounted {
            quizTimeoutCounted = true
            cheer(slot, .timedOut)
        }
```
- [ ] **Step 4: Build + test**, then **commit** `feat: quiz answers, food and petting change happiness`.

---

### Task 3: Vật phẩm và bát — `Item`, lưu trong `pet-life.json`

**Files:**
- Create: `Sources/KotobaCore/Item.swift`
- Modify: `Sources/KotobaCore/PetLifeStore.swift`
- Test: `Tests/KotobaCoreTests/ItemTests.swift`

**Interfaces:**
- Consumes: `Food`, `FoodCatalog` (exist).
- Produces: `enum ItemKind: String, Codable, CaseIterable, Identifiable { bowl, ball, bed, box; var name: String; var id: String }`; `struct BowlContents: Codable, Equatable { foodID: String; portions: Int }`; `enum FillResult { filled, full, otherFood }`; `struct Item: Codable, Equatable { static let bowlCapacity = 5; let kind; var screen: Int; var position: CGPoint; var bowl: BowlContents?; init(kind:screen:position:); var portions: Int; mutating func fill(_ food: Food) -> FillResult; mutating func takePortion() -> Food? }`; `PetLifeData.items: [Item]`; `PetLifeStore.items: [Item]`, `setItems(_:)`.

- [ ] **Step 1: Failing tests** — `Tests/KotobaCoreTests/ItemTests.swift`:
```swift
import CoreGraphics
import Foundation
import Testing
@testable import KotobaCore

private let kibble = FoodCatalog.food(id: "kibble")!
private let fish = FoodCatalog.food(id: "fish")!

@Test func bowlFillsUpToFivePortionsOfOneFood() {
    var bowl = Item(kind: .bowl, position: .zero)
    for _ in 0..<5 { #expect(bowl.fill(kibble) == .filled) }
    #expect(bowl.portions == 5)
    #expect(bowl.fill(kibble) == .full)
}

@Test func bowlRefusesAnotherFoodUntilEmpty() {
    var bowl = Item(kind: .bowl, position: .zero)
    bowl.fill(kibble)
    #expect(bowl.fill(fish) == .otherFood)
    #expect(bowl.takePortion() == kibble)
    #expect(bowl.bowl == nil)
    #expect(bowl.takePortion() == nil)
    #expect(bowl.fill(fish) == .filled)
}

@Test func onlyBowlsTakeFood() {
    var ball = Item(kind: .ball, position: .zero)
    #expect(ball.fill(kibble) == .full)
    #expect(ball.portions == 0)
}

@Test func itemsRoundTripThroughTheStore() {
    let url = makeTempDir().appendingPathComponent("pet-life.json")
    var bowl = Item(kind: .bowl, screen: 1, position: CGPoint(x: 120, y: 0))
    bowl.fill(fish)
    PetLifeStore(fileURL: url).setItems([bowl, Item(kind: .ball, position: CGPoint(x: 5, y: 6))])
    let items = PetLifeStore(fileURL: url).items
    #expect(items.count == 2)
    #expect(items[0] == bowl)
    #expect(items[1].position == CGPoint(x: 5, y: 6))
}

@Test func oldLifeFileWithoutItemsStillLoads() throws {
    let dir = makeTempDir()
    let url = dir.appendingPathComponent("pet-life.json")
    try #"{"inventory": {"kibble": 3}, "cats": {}}"#.write(to: url, atomically: true, encoding: .utf8)
    let s = PetLifeStore(fileURL: url)
    #expect(s.count("kibble") == 3)
    #expect(s.items.isEmpty)
}
```
- [ ] **Step 2: Run — compile error** `cannot find 'Item'`.
- [ ] **Step 3: `Sources/KotobaCore/Item.swift`:**
```swift
import CoreGraphics
import Foundation

public enum ItemKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case bowl, ball, bed, box

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .bowl: return "Bát ăn"
        case .ball: return "Cuộn len"
        case .bed: return "Nệm"
        case .box: return "Hộp"
        }
    }
}

public struct BowlContents: Codable, Equatable, Sendable {
    public var foodID: String
    public var portions: Int
}

public enum FillResult: Equatable, Sendable {
    case filled, full, otherFood
}

/// A placed item: which screen (index into the flock's screens, 0 = home), and its origin
/// (bottom-left, overlay coordinates). A bowl also holds food.
public struct Item: Codable, Equatable, Sendable {
    public static let bowlCapacity = 5

    public let kind: ItemKind
    public var screen: Int
    public var position: CGPoint
    public var bowl: BowlContents?

    public init(kind: ItemKind, screen: Int = 0, position: CGPoint) {
        self.kind = kind
        self.screen = screen
        self.position = position
    }

    public var portions: Int { bowl?.portions ?? 0 }

    /// One more portion; only of the food already in the bowl.
    @discardableResult
    public mutating func fill(_ food: Food) -> FillResult {
        guard kind == .bowl else { return .full }
        guard let current = bowl else {
            bowl = BowlContents(foodID: food.id, portions: 1)
            return .filled
        }
        guard current.foodID == food.id else { return .otherFood }
        guard current.portions < Self.bowlCapacity else { return .full }
        bowl?.portions += 1
        return .filled
    }

    /// Takes one portion out; the bowl is empty (nil) after the last.
    public mutating func takePortion() -> Food? {
        guard let current = bowl, current.portions > 0, let food = FoodCatalog.food(id: current.foodID) else { return nil }
        bowl = current.portions > 1 ? BowlContents(foodID: current.foodID, portions: current.portions - 1) : nil
        return food
    }
}
```
- [ ] **Step 4: `PetLifeStore.swift`** — `PetLifeData`: add `public var items: [Item]`, init param `items: [Item] = []`, and
```swift
    private enum CodingKeys: String, CodingKey { case inventory, cats, items }

    /// Older files have no `items`.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        inventory = try c.decodeIfPresent([String: Int].self, forKey: .inventory) ?? [:]
        cats = try c.decodeIfPresent([String: PetNeeds].self, forKey: .cats) ?? [:]
        items = try c.decodeIfPresent([Item].self, forKey: .items) ?? []
    }
```
`PetLifeStore`: add
```swift
    public var items: [Item] { data.items }

    public func setItems(_ items: [Item]) {
        data.items = items
        persist()
    }
```
- [ ] **Step 5: Tests pass; commit** `feat: placed items and the food bowl, saved with the pets`.

---

### Task 4: Bóng lăn — `BallPhysics`

**Files:** Create `Sources/KotobaCore/BallPhysics.swift`; Test `Tests/KotobaCoreTests/BallPhysicsTests.swift`

**Interfaces:** Produces `struct BallPhysics { static let deceleration: CGFloat = 220, stopSpeed: CGFloat = 10, bounce: CGFloat = 0.6; var position: CGPoint; var velocity: CGVector { get }; var isRolling: Bool; var speed: CGFloat; init(position:); mutating func kick(direction: CGVector, speed: CGFloat); mutating func step(dt: TimeInterval, bounds: CGRect, horizontalOnly: Bool) }`.

- [ ] **Step 1: Tests:**
```swift
import CoreGraphics
import Testing
@testable import KotobaCore

private let field = CGRect(x: 0, y: 0, width: 1000, height: 600)

private func roll(_ b: inout BallPhysics, seconds: Double, horizontalOnly: Bool = false) {
    for _ in 0..<Int(seconds * 60) { b.step(dt: 1.0 / 60, bounds: field, horizontalOnly: horizontalOnly) }
}

@Test func kickedBallSlowsDownAndStops() {
    var b = BallPhysics(position: CGPoint(x: 100, y: 100))
    b.kick(direction: CGVector(dx: 1, dy: 0), speed: 220)
    #expect(b.isRolling)
    roll(&b, seconds: 2)
    #expect(!b.isRolling)
    // v² / 2a = 110 pt, minus the last few points cut by the stop speed.
    #expect(b.position.x > 190 && b.position.x <= 211)
}

@Test func bouncesOffTheEdge() {
    var b = BallPhysics(position: CGPoint(x: 990, y: 100))
    b.kick(direction: CGVector(dx: 1, dy: 0), speed: 300)
    b.step(dt: 0.1, bounds: field, horizontalOnly: false)
    #expect(b.position.x == 1000)
    #expect(b.velocity.dx < 0)
}

@Test func bottomEdgeBallStaysOnTheFloor() {
    var b = BallPhysics(position: CGPoint(x: 500, y: 40))
    b.kick(direction: CGVector(dx: 1, dy: 1), speed: 300)
    roll(&b, seconds: 2, horizontalOnly: true)
    #expect(b.position.y == 0)
}

@Test func alwaysInsideTheField() {
    var b = BallPhysics(position: CGPoint(x: 10, y: 10))
    b.kick(direction: CGVector(dx: -1, dy: -3), speed: 900)
    for _ in 0..<300 {
        b.step(dt: 1.0 / 60, bounds: field, horizontalOnly: false)
        #expect(field.contains(b.position) || b.position.x == field.maxX || b.position.y == field.maxY)
    }
}

@Test func zeroKickDoesNothing() {
    var b = BallPhysics(position: .zero)
    b.kick(direction: .zero, speed: 300)
    #expect(!b.isRolling)
}
```
- [ ] **Step 2: Fails to compile.**
- [ ] **Step 3: Implement:**
```swift
import CoreGraphics
import Foundation

/// The yarn ball: rolls after a kick, slows down at a constant rate, bounces off the edges of
/// its area (origins, overlay coordinates) and stops when slow.
public struct BallPhysics: Equatable, Sendable {
    public static let deceleration: CGFloat = 220
    public static let stopSpeed: CGFloat = 10
    public static let bounce: CGFloat = 0.6

    public var position: CGPoint
    public private(set) var velocity = CGVector.zero

    public init(position: CGPoint) { self.position = position }

    public var speed: CGFloat { hypot(velocity.dx, velocity.dy) }
    public var isRolling: Bool { velocity != .zero }

    public mutating func kick(direction: CGVector, speed: CGFloat) {
        let length = hypot(direction.dx, direction.dy)
        guard length > 0, speed > 0 else { return }
        velocity = CGVector(dx: direction.dx / length * speed, dy: direction.dy / length * speed)
    }

    public mutating func step(dt: TimeInterval, bounds: CGRect, horizontalOnly: Bool) {
        if horizontalOnly {
            velocity.dy = 0
            position.y = bounds.minY
        }
        guard isRolling, dt > 0 else { return }
        let t = CGFloat(dt)
        position.x += velocity.dx * t
        position.y += velocity.dy * t
        if position.x < bounds.minX { position.x = bounds.minX; velocity.dx = abs(velocity.dx) * Self.bounce }
        if position.x > bounds.maxX { position.x = bounds.maxX; velocity.dx = -abs(velocity.dx) * Self.bounce }
        if position.y < bounds.minY { position.y = bounds.minY; velocity.dy = abs(velocity.dy) * Self.bounce }
        if position.y > bounds.maxY { position.y = bounds.maxY; velocity.dy = -abs(velocity.dy) * Self.bounce }
        let s = speed
        let slower = s - Self.deceleration * t
        if slower < Self.stopSpeed {
            velocity = .zero
        } else {
            velocity = CGVector(dx: velocity.dx * slower / s, dy: velocity.dy * slower / s)
        }
    }
}
```
- [ ] **Step 4: Tests pass; commit** `feat: rolling ball physics`.

---

### Task 5: Mèo tìm tới vật phẩm — `ItemDirector` và các bước kịch bản mới

**Files:**
- Create: `Sources/KotobaCore/ItemDirector.swift`
- Modify: `Sources/KotobaCore/SocialDirector.swift` (`ScriptStep`)
- Modify: `Sources/KotobaCore/SpriteAnimator.swift` (`stalk(_:)`)
- Modify: `Sources/KotobaPet/Walker/FlockController.swift` (temporary no-op cases so it compiles)
- Test: `Tests/KotobaCoreTests/ItemDirectorTests.swift`

**Interfaces:**
- Consumes: `Item`, `ItemKind` (Task 3), `Mood` (Task 1), `Script`.
- Produces:
  - `ScriptStep` new cases: `.goToItem(ItemKind, Gait)`, `.eatFromBowl`, `.kickBall`, `.sitInBox(TimeInterval)`, `.sleepOnBed(TimeInterval)`.
  - `SpriteAnimator.stalk(_ f: Facing) -> SpriteClip` (crouched walk rows 34/35, played in place).
  - `struct ItemPet { id, screen, position, isFree, isMoving, fullness: Double, mood: Mood, activity: String?, activityStartedAt: Date? }` with memberwise public init.
  - `final class ItemDirector { struct Chances { var ball = 0.02, box = 0.01, bedFromNap = 0.6, bedFromNapSluggish = 0.9 }; var chances; static let hungryBelow = 50.0, eatSeconds = 3.0, kickSeconds = 3.2, kickAt = 2.0; static let boxSeconds = 8.0...15.0, bedSeconds = 15.0...25.0; var users: [ItemKind: Int] { get }; init(rng:); func release(cat:); func ballThrown(); func update(cats:items:ballRolling:now:) -> [Int: Script] }`.

- [ ] **Step 1: Check the stalk rows** — open the sprite contact sheet: `python3 - <<'EOF'` crop rows 34 and 35 of `Resources/Pets/cat-orange.png` (`im.crop((0,34*64,704,36*64)).resize((2816,512), Image.NEAREST).save('/private/tmp/…/stalk.png')`) and view it. Note which row faces left. Use it in Step 4 (`stalk(.left)` = that row).

- [ ] **Step 2: Failing tests** — `Tests/KotobaCoreTests/ItemDirectorTests.swift`:
```swift
import CoreGraphics
import Foundation
import Testing
@testable import KotobaCore

private let i0 = Date(timeIntervalSince1970: 9_000_000)

private func pet(_ id: Int, x: CGFloat, fullness: Double = 80, mood: Mood = .normal, screen: Int = 0,
                 free: Bool = true, activity: String? = nil, startedAt: Date? = nil) -> ItemPet {
    ItemPet(id: id, screen: screen, position: CGPoint(x: x, y: 0), isFree: free, isMoving: false,
            fullness: fullness, mood: mood, activity: activity, activityStartedAt: startedAt)
}

private func fullBowl(screen: Int = 0) -> Item {
    var b = Item(kind: .bowl, screen: screen, position: CGPoint(x: 500, y: 0))
    b.fill(FoodCatalog.food(id: "kibble")!)
    return b
}

private func quiet() -> ItemDirector {
    let d = ItemDirector(rng: SeededRNG(seed: 1))
    d.chances = .init(ball: 0, box: 0, bedFromNap: 0, bedFromNapSluggish: 0)
    return d
}

@Test func hungriestCatGoesToTheBowl() {
    let d = quiet()
    let out = d.update(cats: [pet(0, x: 0, fullness: 40), pet(1, x: 900, fullness: 20), pet(2, x: 450, fullness: 80)],
                       items: [fullBowl()], ballRolling: false, now: i0)
    #expect(out.keys.sorted() == [1])
    #expect(out[1]?.steps == [.goToItem(.bowl, .walk), .eatFromBowl])
    #expect(d.users[.bowl] == 1)
}

@Test func emptyBowlDrawsNoOne() {
    let d = quiet()
    let out = d.update(cats: [pet(0, x: 0, fullness: 10)], items: [Item(kind: .bowl, position: .zero)],
                       ballRolling: false, now: i0)
    #expect(out.isEmpty)
}

@Test func oneCatPerItemUntilReleased() {
    let d = quiet()
    _ = d.update(cats: [pet(0, x: 0, fullness: 10)], items: [fullBowl()], ballRolling: false, now: i0)
    let second = d.update(cats: [pet(1, x: 0, fullness: 10)], items: [fullBowl()], ballRolling: false, now: i0)
    #expect(second.isEmpty)
    d.release(cat: 0)
    let third = d.update(cats: [pet(1, x: 0, fullness: 10)], items: [fullBowl()], ballRolling: false, now: i0)
    #expect(third[1] != nil)
}

@Test func catsOnAnotherScreenOrBusyAreIgnored() {
    let d = quiet()
    let out = d.update(cats: [pet(0, x: 0, fullness: 10, screen: 1), pet(1, x: 0, fullness: 10, free: false)],
                       items: [fullBowl(screen: 0)], ballRolling: false, now: i0)
    #expect(out.isEmpty)
}

@Test func sluggishCatsNeverPlayBall() {
    let d = quiet()
    d.chances.ball = 1
    let ball = Item(kind: .ball, position: CGPoint(x: 300, y: 0))
    #expect(d.update(cats: [pet(0, x: 0, mood: .sluggish)], items: [ball], ballRolling: false, now: i0).isEmpty)
    let out = d.update(cats: [pet(1, x: 0, mood: .happy)], items: [ball], ballRolling: false, now: i0)
    #expect(out[1]?.steps.first == .goToItem(.ball, .walk))
    #expect(out[1]?.steps.contains(.kickBall) == true)
}

@Test func noBallPlayWhileItRolls() {
    let d = quiet()
    d.chances.ball = 1
    let ball = Item(kind: .ball, position: CGPoint(x: 300, y: 0))
    #expect(d.update(cats: [pet(0, x: 0)], items: [ball], ballRolling: true, now: i0).isEmpty)
}

@Test func thrownBallIsChasedByTheTwoNearest() {
    let d = quiet()
    d.ballThrown()
    let ball = Item(kind: .ball, position: CGPoint(x: 300, y: 0))
    let out = d.update(cats: [pet(0, x: 0), pet(1, x: 280), pet(2, x: 350), pet(3, x: 290, mood: .sluggish)],
                       items: [ball], ballRolling: true, now: i0)
    #expect(Set(out.keys) == [1, 2])
    #expect(out[1]?.steps.contains(.kickBall) == true)   // nearest kicks
    #expect(out[2]?.steps.contains(.kickBall) == false)  // the other only runs after it
    #expect(d.users[.ball] == 1)
}

@Test func napperMovesToTheBed() {
    let d = quiet()
    d.chances.bedFromNap = 1
    let bed = Item(kind: .bed, position: CGPoint(x: 600, y: 0))
    let out = d.update(cats: [pet(0, x: 0, activity: "nap", startedAt: i0)], items: [bed], ballRolling: false,
                       now: i0.addingTimeInterval(0.5))
    guard case .sleepOnBed(let s)? = out[0]?.steps.last else { Issue.record("no bed script"); return }
    #expect(out[0]?.steps.first == .goToItem(.bed, .walk))
    #expect(ItemDirector.bedSeconds.contains(s))
    // The same nap is not sent twice.
    d.release(cat: 0)
    #expect(d.update(cats: [pet(0, x: 0, activity: "nap", startedAt: i0)], items: [bed], ballRolling: false,
                     now: i0.addingTimeInterval(1)).isEmpty)
}

@Test func calmCatSometimesSitsInTheBox() {
    let d = quiet()
    d.chances.box = 1
    let box = Item(kind: .box, position: CGPoint(x: 600, y: 0))
    let out = d.update(cats: [pet(0, x: 0)], items: [box], ballRolling: false, now: i0)
    guard case .sitInBox(let s)? = out[0]?.steps.last else { Issue.record("no box script"); return }
    #expect(ItemDirector.boxSeconds.contains(s))
}
```
- [ ] **Step 3: Run — compile errors.**
- [ ] **Step 4: Implement.**

`SocialDirector.swift` — extend `ScriptStep`:
```swift
public enum ScriptStep: Equatable, Sendable {
    case face(Facing)
    case play(SpriteClip, TimeInterval)
    case goTo(CGPoint, Gait)
    case wait(TimeInterval)
    case swapWords(with: Int)
    /// Walk beside / onto an item; the spot is worked out when the step starts (the ball moves).
    case goToItem(ItemKind, Gait)
    /// Take a portion from the bowl and eat it (skipped when the bowl is empty).
    case eatFromBowl
    /// Stalk, pounce, then swipe the ball away (kicked at `ItemDirector.kickAt`).
    case kickBall
    case sitInBox(TimeInterval)
    case sleepOnBed(TimeInterval)
}
```
`SpriteAnimator.swift` — next to `swipe`:
```swift
    /// Crouched, head low: stalking a toy (played in place).
    public static func stalk(_ f: Facing) -> SpriteClip { SpriteClip(row: f == .left ? 34 : 35, frames: 11, fps: 10) }
```
(swap 34/35 if Step 1 showed row 35 faces left).

`Sources/KotobaCore/ItemDirector.swift`:
```swift
import CoreGraphics
import Foundation

/// What item logic needs to know about one cat this tick (position = walker origin).
public struct ItemPet: Sendable {
    public var id: Int
    public var screen: Int
    public var position: CGPoint
    /// Not hovered, pet idle, no quiz, no script running.
    public var isFree: Bool
    public var isMoving: Bool
    public var fullness: Double
    public var mood: Mood
    public var activity: String?
    public var activityStartedAt: Date?

    public init(id: Int, screen: Int, position: CGPoint, isFree: Bool, isMoving: Bool, fullness: Double,
                mood: Mood, activity: String?, activityStartedAt: Date?) {
        self.id = id; self.screen = screen; self.position = position; self.isFree = isFree
        self.isMoving = isMoving; self.fullness = fullness; self.mood = mood
        self.activity = activity; self.activityStartedAt = activityStartedAt
    }
}

/// Sends cats to items: hungry cats to the bowl, nappers to the bed, now and then one into the
/// box or after the ball. One cat per item until `release`. Pure: cats and items in, scripts out.
public final class ItemDirector {
    public struct Chances: Sendable {
        /// Per update (~2 Hz).
        public var ball: Double
        public var box: Double
        /// When a nap starts and the bed is free.
        public var bedFromNap: Double
        public var bedFromNapSluggish: Double
        public init(ball: Double = 0.02, box: Double = 0.01, bedFromNap: Double = 0.6, bedFromNapSluggish: Double = 0.9) {
            self.ball = ball; self.box = box; self.bedFromNap = bedFromNap; self.bedFromNapSluggish = bedFromNapSluggish
        }
    }

    public static let hungryBelow: Double = 50
    public static let eatSeconds: TimeInterval = 3
    /// `.kickBall`: stalk until 1.2 s, pounce until `kickAt`, kick, swipe until `kickSeconds`.
    public static let kickAt: TimeInterval = 2.0
    public static let kickSeconds: TimeInterval = 3.2
    public static let boxSeconds: ClosedRange<TimeInterval> = 8...15
    public static let bedSeconds: ClosedRange<TimeInterval> = 15...25
    /// A fresh nap counts for this long.
    static let napWindow: TimeInterval = 2

    public var chances = Chances()
    /// Which cat uses each item.
    public private(set) var users: [ItemKind: Int] = [:]

    private var rng: any RandomNumberGenerator
    private var napsSeen: [Int: Date] = [:]
    private var thrown = false

    public init(rng: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        self.rng = rng
    }

    /// The cat's script ended or was cancelled: its item is free again.
    public func release(cat id: Int) {
        users = users.filter { $0.value != id }
    }

    /// The user threw the ball: the next update sends the nearest cats after it.
    public func ballThrown() { thrown = true }

    public func update(cats: [ItemPet], items: [Item], ballRolling: Bool, now: Date) -> [Int: Script] {
        var out: [Int: Script] = [:]
        var free = cats.filter(\.isFree)
        func take(_ id: Int, _ kind: ItemKind, _ steps: [ScriptStep]) {
            out[id] = Script(kind: nil, partner: nil, steps: steps)
            users[kind] = id
            free.removeAll { $0.id == id }
        }
        func item(_ kind: ItemKind) -> Item? { items.first { $0.kind == kind } }
        func near(_ it: Item) -> [ItemPet] { free.filter { $0.screen == it.screen } }
        func distance(_ c: ItemPet, _ it: Item) -> CGFloat {
            hypot(c.position.x - it.position.x, c.position.y - it.position.y)
        }
        let calm = { (c: ItemPet) in !c.isMoving && c.activity == nil }

        // Bowl: the hungriest cat below 50.
        if let bowl = item(.bowl), bowl.portions > 0, users[.bowl] == nil,
           let cat = near(bowl).filter({ $0.fullness < Self.hungryBelow }).min(by: { $0.fullness < $1.fullness }) {
            take(cat.id, .bowl, [.goToItem(.bowl, .walk), .eatFromBowl])
        }

        // Thrown ball: the two nearest lively cats run after it; the nearest kicks it.
        if thrown, let ball = item(.ball) {
            thrown = false
            let chasers = near(ball).filter { $0.mood != .sluggish }
                .sorted { distance($0, ball) < distance($1, ball) }.prefix(2)
            for (i, cat) in chasers.enumerated() {
                if i == 0, users[.ball] == nil {
                    take(cat.id, .ball, [.wait(1.2), .goToItem(.ball, .run), .kickBall])
                } else {
                    out[cat.id] = Script(kind: nil, partner: nil, steps: [.wait(1.2), .goToItem(.ball, .run)])
                    free.removeAll { $0.id == cat.id }
                }
            }
        }

        // Ball: now and then a lively, calm cat plays with it (and maybe chases it once more).
        if let ball = item(.ball), !ballRolling, users[.ball] == nil, roll(chances.ball) {
            let players = near(ball).filter { calm($0) && $0.mood != .sluggish }
            let happy = players.filter { $0.mood == .happy }
            if let cat = (happy.isEmpty ? players : happy).randomElement(using: &rng) {
                var steps: [ScriptStep] = [.goToItem(.ball, .walk), .kickBall]
                if roll(0.5) { steps += [.wait(1.5), .goToItem(.ball, .run), .kickBall] }
                take(cat.id, .ball, steps)
            }
        }

        // Bed: a nap that just started moves onto the bed.
        for cat in free where cat.activity == "nap" {
            guard let start = cat.activityStartedAt, napsSeen[cat.id] != start,
                  now.timeIntervalSince(start) < Self.napWindow else { continue }
            napsSeen[cat.id] = start
            guard let bed = item(.bed), bed.screen == cat.screen, users[.bed] == nil,
                  roll(cat.mood == .sluggish ? chances.bedFromNapSluggish : chances.bedFromNap) else { continue }
            take(cat.id, .bed, [.goToItem(.bed, .walk), .sleepOnBed(TimeInterval.random(in: Self.bedSeconds, using: &rng))])
        }

        // Box: now and then a calm cat sits in it.
        if let box = item(.box), users[.box] == nil, roll(chances.box),
           let cat = near(box).filter(calm).randomElement(using: &rng) {
            take(cat.id, .box, [.goToItem(.box, .walk), .sitInBox(TimeInterval.random(in: Self.boxSeconds, using: &rng))])
        }
        return out
    }

    private func roll(_ p: Double) -> Bool { p >= 1 || (p > 0 && Double.random(in: 0..<1, using: &rng) < p) }
}
```
`FlockController.runScript` — keep the app compiling until Task 9 by adding before the closing brace of the `switch`:
```swift
            case .goToItem, .eatFromBowl, .kickBall, .sitInBox, .sleepOnBed:
                break // items: wired in Task 9
```
- [ ] **Step 5: Tests pass + build; commit** `feat: item director sends cats to the bowl, ball, bed and box`.

---

### Task 6: Hình pixel cho vật phẩm

**Files:** Modify `scripts/make-pixel-icons.py`; output `Resources/Icons/icon-item-*.png`

**Interfaces:** Produces icons `item-bowl-empty` (20×10), `item-bowl-full` (20×10), `item-ball` (10×10), `item-bed` (36×12), `item-box` (30×22), `item-box-front` (30×14 = bottom 14 rows of `item-box`).

- [ ] **Step 1: Add drawers** (before `ICONS = {`):
```python
# MARK: Items (placed on screen)

def _row(s, w):
    return s.center(w, ".")


def item_bowl(full):
    p = {"h": rgb("f0a080"), "b": rgb("d06a4a"), "B": rgb("9a4430"), "i": rgb("5a2a20"),
         "k": rgb("aa6928"), "K": rgb("d1ab78"), "d": rgb("82491e")}
    w = 20
    top = [_row("", w), _row("", w), _row("", w)]
    if full:
        top = [_row("", w), _row("kKk", w), _row("dkKkkKkd", w)]
    rows = top + [
        _row("h" * 18, w),
        _row("b" + ("k" * 16 if full else "i" * 16) + "b", w),
        _row("b" * 17 + "B", w),
        _row("b" * 15 + "B", w),
        _row("b" * 13 + "B", w),
        _row("B" * 12, w),
        _row("", w),
    ]
    return outline(grid(rows, p))


def item_ball():
    im = Image.new("RGBA", (10, 10), CLEAR)
    ball(im, 4.5, 4.5, 3.8, rgb("b8405a"), rgb("e0607a"), rgb("f6a0b0"))
    for x, y in ((2, 4), (3, 3), (4, 2), (3, 6), (4, 5), (5, 4), (6, 3), (5, 7), (6, 6), (7, 5)):
        im.putpixel((x, y), rgb("b8405a"))       # yarn lines
    return outline(im)


def item_bed():
    im = Image.new("RGBA", (36, 12), CLEAR)
    d = ImageDraw.Draw(im)
    d.ellipse((1, 2, 34, 10), fill=rgb("7a5ab0"))     # rim
    d.ellipse((5, 3, 30, 8), fill=rgb("c8a8f0"))      # cushion
    d.line((8, 4, 14, 4), fill=rgb("e8d8ff"))         # highlight
    return outline(im)


def item_box():
    im = Image.new("RGBA", (30, 22), CLEAR)
    d = ImageDraw.Draw(im)
    light, mid, dark, inside = rgb("e0b878"), rgb("c8995a"), rgb("9a6e3a"), rgb("4a3018")
    d.polygon([(2, 7), (6, 1), (12, 1), (9, 7)], fill=mid)      # back-left flap
    d.polygon([(20, 7), (23, 1), (28, 1), (27, 7)], fill=mid)   # back-right flap
    d.rectangle((2, 6, 27, 8), fill=inside)                     # opening
    d.rectangle((2, 8, 27, 20), fill=light)                     # front face
    d.rectangle((2, 18, 27, 20), fill=mid)                      # shade at the bottom
    d.rectangle((13, 8, 16, 20), fill=rgb("d8c8a0"))            # tape
    d.line((27, 8, 27, 20), fill=dark)
    return outline(im)


def item_box_front():
    return item_box().crop((0, 8, 30, 22))
```
Add to `ICONS`:
```python
    "item-bowl-empty": lambda: item_bowl(False), "item-bowl-full": lambda: item_bowl(True),
    "item-ball": item_ball, "item-bed": item_bed, "item-box": item_box, "item-box-front": item_box_front,
```
- [ ] **Step 2: Generate + look** — `python3 scripts/make-pixel-icons.py --preview /private/tmp/…/items.png`, view it; fix anything that reads badly (shapes merged, wrong widths: every `grid` row must be exactly the image width).
- [ ] **Step 3: Commit** `feat: pixel art for bowl, yarn ball, bed and box`.

---

### Task 7: `AppModel` vật phẩm, cửa sổ Vật phẩm, menu

**Files:**
- Modify: `Sources/KotobaPet/AppModel.swift`
- Modify: `Sources/KotobaPet/UI/PixelIcon.swift`
- Create: `Sources/KotobaPet/Settings/ItemsView.swift` (view + window controller)
- Modify: `Sources/KotobaPet/MenuBarController.swift`, `Sources/KotobaPet/AppDelegate.swift`

**Interfaces:**
- Consumes: `Item`, `FillResult`, `PetLifeStore.items/setItems` (Task 3); `cheer` (Task 2).
- Produces (`AppModel`): observed `items: [Item]`; callbacks `onItemsChange: (() -> Void)?`, `onPlaceItem: ((ItemKind) -> Void)?`; `func item(_ kind) -> Item?`, `func isPlaced(_ kind) -> Bool`, `func requestPlace(_ kind)`, `func addItem(_ item: Item)`, `func removeItem(_ kind)`, `func moveItem(_ kind, screen: Int, position: CGPoint)`, `func bowlFillProblem(_ foodID: String) -> String?`, `func fillBowl(_ foodID: String)`, `func eatFromBowl(_ slot: Int) -> Bool`. `PixelIcon.item(_ kind:, in: Item?) -> String`. `ItemsWindowController(model:).show()`.

- [ ] **Step 1: `AppModel`**

Observed state (after `feedingSlot`):
```swift
    /// Items placed on screen (walking modes).
    private(set) var items: [Item] = []
```
Callbacks (next to `onFollowCursorChange`):
```swift
    /// Items were added, removed or a bowl changed: the flock redraws them.
    @ObservationIgnored var onItemsChange: (() -> Void)?
    /// "Đặt ra": the flock picks a free spot and calls `addItem`.
    @ObservationIgnored var onPlaceItem: ((ItemKind) -> Void)?
```
In `init` after `inventory = life.data.inventory`: `items = life.items`.

New section `// MARK: Items`:
```swift
    func item(_ kind: ItemKind) -> Item? { items.first { $0.kind == kind } }
    func isPlaced(_ kind: ItemKind) -> Bool { item(kind) != nil }

    func requestPlace(_ kind: ItemKind) {
        guard !isPlaced(kind), displayMode.isWalking else { return }
        onPlaceItem?(kind)
    }

    func addItem(_ item: Item) {
        guard !isPlaced(item.kind) else { return }
        items.append(item)
        saveItems()
    }

    func removeItem(_ kind: ItemKind) {
        items.removeAll { $0.kind == kind }
        saveItems()
    }

    /// Dragged or rolled somewhere; the view is already there, so no redraw.
    func moveItem(_ kind: ItemKind, screen: Int, position: CGPoint) {
        guard let i = items.firstIndex(where: { $0.kind == kind }) else { return }
        items[i].screen = screen
        items[i].position = position
        life.setItems(items)
    }

    /// Why the bowl cannot take this food now; nil when it can.
    func bowlFillProblem(_ foodID: String) -> String? {
        guard let bowl = item(.bowl), let food = FoodCatalog.food(id: foodID) else { return "Chưa đặt bát" }
        if bagCount(foodID) == 0 { return "Túi hết \(food.name)" }
        var probe = bowl
        switch probe.fill(food) {
        case .filled: return nil
        case .full: return "Bát đầy rồi"
        case .otherFood:
            let other = bowl.bowl.flatMap { FoodCatalog.food(id: $0.foodID)?.name } ?? "món khác"
            return "Bát đang đựng \(other)"
        }
    }

    func fillBowl(_ foodID: String) {
        guard bowlFillProblem(foodID) == nil, let food = FoodCatalog.food(id: foodID),
              let i = items.firstIndex(where: { $0.kind == .bowl }), life.take(food) else { return }
        items[i].fill(food)
        inventory = life.data.inventory
        saveItems()
    }

    /// A cat at the bowl takes one portion: fullness and happiness go up. False when empty.
    func eatFromBowl(_ slot: Int) -> Bool {
        guard cats.indices.contains(slot), let i = items.firstIndex(where: { $0.kind == .bowl }),
              let food = items[i].takePortion() else { return false }
        let now = Date()
        let catID = cats[slot].skin.id
        var needs = life.needs(for: catID, now: now)
        _ = needs.feed(food, now: now)
        needs.apply(.ate(food), now: now)
        life.setNeeds(needs, for: catID)
        brain(slot)?.ate(treat: food.isTreat, now: now)
        saveItems()
        refresh()
        return true
    }

    private func saveItems() {
        life.setItems(items)
        onItemsChange?()
    }
```

- [ ] **Step 2: `PixelIcon`** — add:
```swift
    /// Picture of an item; the bowl shows whether it has food.
    static func item(_ kind: ItemKind, in item: Item? = nil) -> String {
        switch kind {
        case .bowl: return (item?.portions ?? 0) > 0 ? "item-bowl-full" : "item-bowl-empty"
        default: return "item-\(kind.rawValue)"
        }
    }
```

- [ ] **Step 3: `Sources/KotobaPet/Settings/ItemsView.swift`:**
```swift
import AppKit
import SwiftUI
import KotobaCore

struct ItemsView: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Đặt đồ ra màn hình cho mèo chơi. Rê chuột vào đồ để kéo đi chỗ khác; bấm vào đồ để cất "
                 + "(bát: đổ đồ ăn; cuộn len: bấm để ném, chuột phải để cất).")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !model.displayMode.isWalking {
                Label("Chỉ dùng được ở chế độ đi lại.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            ForEach(ItemKind.allCases) { kind in
                let placed = model.item(kind)
                HStack(spacing: 10) {
                    PixelIconView(name: PixelIcon.item(kind, in: placed))
                        .frame(width: 56, alignment: .center)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(kind.name).font(.headline)
                        if kind == .bowl, let bowl = placed {
                            Text(bowlText(bowl)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if placed != nil {
                        Button("Cất đi") { model.removeItem(kind) }
                    } else {
                        Button("Đặt ra") { model.requestPlace(kind) }
                            .disabled(!model.displayMode.isWalking)
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private func bowlText(_ bowl: Item) -> String {
        guard let contents = bowl.bowl, let food = FoodCatalog.food(id: contents.foodID) else {
            return "Bát trống: bấm vào bát trên màn hình để đổ đồ ăn"
        }
        return "Đang có \(contents.portions)/\(Item.bowlCapacity) phần \(food.name)"
    }
}

/// "Vật phẩm…" window: one instance, brought to front when reopened.
final class ItemsWindowController {
    private let model: AppModel
    private var window: NSWindow?

    init(model: AppModel) { self.model = model }

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "KotobaPet – Vật phẩm"
            w.contentViewController = NSHostingController(rootView: ItemsView(model: model))
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
```

- [ ] **Step 4: Menu + delegate.** `MenuBarController`: add `private let openItems: () -> Void` and init parameter `openItems: @escaping () -> Void` (stored like `openSettings`); in `menuNeedsUpdate` before the `settings` item add `menu.addItem(ActionItem("Vật phẩm…") { [weak self] in self?.openItems() })`. `AppDelegate`: add `private var itemsWindow: ItemsWindowController!`, create it next to `settingsWindow`, pass `openItems: { [weak self] in self?.itemsWindow.show() }`.

- [ ] **Step 5: Build; commit** `feat: items in the app model, Vật phẩm window and menu`.

---

### Task 8: `ItemController` — vẽ, kéo, bấm vật phẩm, bóng lăn

**Files:**
- Create: `Sources/KotobaPet/Walker/ItemController.swift`
- Modify: `Sources/KotobaPet/Walker/FlockController.swift` (create/stop it, hover)

**Interfaces:**
- Consumes: `AppModel` items API (Task 7), `BallPhysics` (Task 4), `ItemDirector` (Task 5), `PixelIcon.item` (Task 7), `OverlayPanel`, `ActionItem`.
- Produces: `final class ItemController { let director: ItemDirector; init(model:mode:overlays:); func rebuild(); func stop(); func place(_ kind: ItemKind); func hoveredScreen(at mouse: CGPoint) -> Int?; func liveItems() -> [Item]; var isBallRolling: Bool; func approach(_ kind: ItemKind, catOrigin: CGPoint) -> (point: CGPoint, facing: Facing)?; func kickBall(facing: Facing); var onUserMovedItem: ((ItemKind) -> Void)? }`.

- [ ] **Step 1: Create `ItemController.swift`:**
```swift
import AppKit
import QuartzCore
import KotobaCore

/// One placed item on an overlay: a pixel picture the user can drag, click and right-click.
final class ItemNodeView: NSView {
    var onDrag: ((CGPoint) -> Void)?
    var onDragEnd: (() -> Void)?
    var onClick: (() -> Void)?
    var onRightClick: (() -> Void)?
    private var dragStart: (mouse: CGPoint, origin: CGPoint)?
    private var dragging = false

    init(image: CGImage?) {
        let size = CGSize(width: CGFloat(image?.width ?? 16) * PixelIcon.scale,
                          height: CGFloat(image?.height ?? 16) * PixelIcon.scale)
        super.init(frame: CGRect(origin: .zero, size: size))
        wantsLayer = true
        layer?.contents = image
        layer?.magnificationFilter = .nearest
        layer?.contentsGravity = .resize
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func setImage(_ image: CGImage?) { layer?.contents = image }

    override func mouseDown(with event: NSEvent) {
        dragStart = (NSEvent.mouseLocation, frame.origin)
        dragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart else { return }
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - start.mouse.x, dy = mouse.y - start.mouse.y
        if !dragging && dx * dx + dy * dy < 9 { return }
        dragging = true
        onDrag?(CGPoint(x: start.origin.x + dx, y: start.origin.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        if dragging { onDragEnd?() } else { onClick?() }
        dragging = false
        dragStart = nil
    }

    override func rightMouseDown(with event: NSEvent) { onRightClick?() }
}

/// The items of the walking modes: their views on the flock's overlays, dragging and clicking,
/// the rolling ball, and where a cat should stand to use each one.
final class ItemController {
    let director = ItemDirector()
    /// The user dragged or put away an item: scripts using it are cancelled.
    var onUserMovedItem: ((ItemKind) -> Void)?

    private let model: AppModel
    private let mode: DisplayMode
    private let overlays: [OverlayPanel]
    private var nodes: [ItemKind: ItemNodeView] = [:]
    private var ball: BallPhysics?
    private var ballTimer: Timer?
    private var lastBallStep = Date()

    init(model: AppModel, mode: DisplayMode, overlays: [OverlayPanel]) {
        self.model = model
        self.mode = mode
        self.overlays = overlays
    }

    // MARK: Views

    /// Redraws every item from the model (cheap: at most four views).
    func rebuild() {
        for (kind, node) in nodes where !model.isPlaced(kind) {
            node.removeFromSuperview()
            nodes[kind] = nil
            if kind == .ball { stopBall() }
        }
        for item in model.items {
            var item = item
            if !overlays.indices.contains(item.screen) {       // its screen is gone
                item.screen = 0
                item.position = defaultSpot(for: item.kind, size: size(of: item.kind))
                model.moveItem(item.kind, screen: 0, position: item.position)
            }
            let node = nodes[item.kind] ?? makeNode(item.kind)
            node.setImage(PixelIcon.image(PixelIcon.item(item.kind, in: item)))
            let overlay = overlays[item.screen]
            if node.superview !== overlay.contentView {
                node.removeFromSuperview()
                overlay.contentView?.addSubview(node, positioned: .below, relativeTo: nil) // under the cats
            }
            if item.kind != .ball || !(ball?.isRolling ?? false) {
                node.setFrameOrigin(clamped(item.position, kind: item.kind, screen: item.screen))
            }
            if item.kind == .ball, ball == nil { ball = BallPhysics(position: node.frame.origin) }
        }
    }

    func stop() {
        stopBall()
        nodes.values.forEach { $0.removeFromSuperview() }
        nodes = [:]
    }

    private func makeNode(_ kind: ItemKind) -> ItemNodeView {
        let node = ItemNodeView(image: PixelIcon.image(PixelIcon.item(kind)))
        node.onDrag = { [weak self, weak node] origin in
            guard let self, let node, let screen = self.screen(of: kind) else { return }
            node.setFrameOrigin(self.clamped(origin, kind: kind, screen: screen))
            if kind == .ball { self.stopBall(); self.ball?.position = node.frame.origin }
        }
        node.onDragEnd = { [weak self, weak node] in
            guard let self, let node, let screen = self.screen(of: kind) else { return }
            self.model.moveItem(kind, screen: screen, position: node.frame.origin)
            self.onUserMovedItem?(kind)
        }
        node.onClick = { [weak self] in
            guard let self else { return }
            if kind == .ball { self.throwBall() } else { self.showMenu(kind) }
        }
        node.onRightClick = { [weak self] in self?.showMenu(kind) }
        nodes[kind] = node
        return node
    }

    private func showMenu(_ kind: ItemKind) {
        guard let node = nodes[kind] else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        if kind == .bowl {
            for food in FoodCatalog.all {
                let problem = model.bowlFillProblem(food.id)
                let title = "Đổ \(food.name) (còn \(model.bagCount(food.id)))" + (problem.map { " — \($0)" } ?? "")
                let item = ActionItem(title) { [weak self] in self?.model.fillBowl(food.id) }
                item.isEnabled = problem == nil
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }
        menu.addItem(ActionItem("Cất \(kind.name.lowercased())") { [weak self] in
            self?.onUserMovedItem?(kind)
            self?.model.removeItem(kind)
        })
        menu.popUp(positioning: nil, at: CGPoint(x: node.bounds.midX, y: node.bounds.maxY), in: node)
    }

    // MARK: Geometry

    private func size(of kind: ItemKind) -> CGSize {
        nodes[kind]?.frame.size ?? CGSize(width: 30, height: 15)
    }

    private func screen(of kind: ItemKind) -> Int? {
        guard let node = nodes[kind] else { return nil }
        return overlays.firstIndex { $0.contentView === node.superview }
    }

    private func area(_ kind: ItemKind, screen: Int) -> CGRect {
        let o = overlays[screen].frame.size, s = size(of: kind)
        return CGRect(x: 0, y: 0, width: max(0, o.width - s.width),
                      height: mode == .wander ? max(0, o.height - s.height) : 0)
    }

    private func clamped(_ p: CGPoint, kind: ItemKind, screen: Int) -> CGPoint {
        let a = area(kind, screen: screen)
        return CGPoint(x: min(max(p.x, a.minX), a.maxX), y: mode == .wander ? min(max(p.y, a.minY), a.maxY) : 0)
    }

    /// Bottom of the home screen, spread out so items don't land on each other.
    private func defaultSpot(for kind: ItemKind, size: CGSize) -> CGPoint {
        let width = overlays.first?.frame.width ?? 800
        let slot = CGFloat(ItemKind.allCases.firstIndex(of: kind) ?? 0)
        return CGPoint(x: width * 0.3 + slot * 110, y: 0)
    }

    func place(_ kind: ItemKind) {
        model.addItem(Item(kind: kind, screen: 0, position: defaultSpot(for: kind, size: size(of: kind))))
    }

    /// Screen index of the item under the mouse (global coordinates), if any.
    func hoveredScreen(at mouse: CGPoint) -> Int? {
        for node in nodes.values {
            guard let i = overlays.firstIndex(where: { $0.contentView === node.superview }) else { continue }
            let o = overlays[i].frame
            if node.frame.offsetBy(dx: o.minX, dy: o.minY).contains(mouse) { return i }
        }
        return nil
    }

    /// The model's items, with the ball where it is right now.
    func liveItems() -> [Item] {
        model.items.map { item in
            guard item.kind == .ball, let b = ball else { return item }
            var live = item
            live.position = b.position
            return live
        }
    }

    /// Where a cat (sprite view origin) stands to use the item, and which way it faces.
    func approach(_ kind: ItemKind, catOrigin: CGPoint) -> (point: CGPoint, facing: Facing)? {
        guard let node = nodes[kind] else { return nil }
        let r = node.frame
        let w = SpriteSheet.displaySize.width
        switch kind {
        case .bowl, .ball:
            // The body is the middle third of the sprite view: stand with it touching the item.
            let fromLeft = catOrigin.x + w / 2 < r.midX
            return (CGPoint(x: fromLeft ? r.minX - w * 0.64 : r.maxX - w * 0.36, y: r.minY),
                    fromLeft ? .right : .left)
        case .bed:
            return (CGPoint(x: r.midX - w / 2, y: r.minY + 2), catOrigin.x < r.midX ? .right : .left)
        case .box:
            return (CGPoint(x: r.midX - w / 2, y: r.minY), .right)
        }
    }

    // MARK: Ball

    var isBallRolling: Bool { ball?.isRolling ?? false }

    func kickBall(facing: Facing) {
        let dy: CGFloat = mode == .wander ? CGFloat.random(in: -0.6...0.6) : 0
        ball?.kick(direction: CGVector(dx: facing == .right ? 1 : -1, dy: dy), speed: CGFloat.random(in: 150...280))
        startBall()
    }

    private func throwBall() {
        let angle = mode == .wander ? CGFloat.random(in: 0..<(2 * .pi)) : (Bool.random() ? 0 : .pi)
        ball?.kick(direction: CGVector(dx: cos(angle), dy: sin(angle)), speed: 320)
        director.ballThrown()
        startBall()
    }

    /// 60 fps only while the ball rolls (≤ ~1.5 s).
    private func startBall() {
        guard ballTimer == nil, isBallRolling else { return }
        lastBallStep = Date()
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.stepBall() }
        RunLoop.main.add(t, forMode: .common)
        ballTimer = t
    }

    private func stopBall() {
        ballTimer?.invalidate()
        ballTimer = nil
    }

    private func stepBall() {
        guard var b = ball, let node = nodes[.ball], let screen = screen(of: .ball) else { return stopBall() }
        let now = Date()
        b.step(dt: now.timeIntervalSince(lastBallStep), bounds: area(.ball, screen: screen),
               horizontalOnly: mode != .wander)
        lastBallStep = now
        ball = b
        node.setFrameOrigin(b.position)
        if !b.isRolling {
            stopBall()
            model.moveItem(.ball, screen: screen, position: b.position)
        }
    }
}
```
- [ ] **Step 2: Wire into `FlockController`.**
  - Property: `private var items: ItemController?` and `private var mouseScreen: Int?`.
  - In `start(on:visible:)`, right after `overlays = …`:
```swift
        let items = ItemController(model: model, mode: mode, overlays: overlays)
        self.items = items
        items.rebuild()
        model.onItemsChange = { [weak self] in self?.items?.rebuild() }
        model.onPlaceItem = { [weak self] kind in self?.items?.place(kind) }
```
  - In `stop()`: `items?.stop(); items = nil; model.onItemsChange = nil; model.onPlaceItem = nil`.
  - `updateHover(now:)`: delete the loop `for (i, o) in overlays.enumerated() { o.ignoresMouseEvents = … }` and insert, right before `guard target != expandedSlot else { return }`:
```swift
        // The overlay takes the mouse over a hovered cat, or else over an item (drag, click).
        let itemScreen = target == nil ? items?.hoveredScreen(at: mouse) : nil
        let wanted = target.map { actors[$0].screen } ?? itemScreen
        if wanted != mouseScreen {
            mouseScreen = wanted
            for (i, o) in overlays.enumerated() { o.ignoresMouseEvents = i != wanted }
        }
```
- [ ] **Step 3: Build; quick manual check** — `scripts/build-app.sh && open build/KotobaPet.app`; 🐾 › Vật phẩm… › Đặt ra cả 4; kéo thử; bấm bát → menu đổ đồ; bấm cuộn len → lăn; chuột phải → Cất. (Mèo chưa dùng đồ — Task 9.)
- [ ] **Step 4: Commit** `feat: items on screen: drag, click menus, throw the ball`.

---

### Task 9: Mèo dùng vật phẩm — chạy director và các bước mới

**Files:**
- Modify: `Sources/KotobaPet/Walker/FlockController.swift`
- Modify: `Sources/KotobaPet/UI/WalkerView.swift` (`inBox` overlay)

**Interfaces:**
- Consumes: `ItemController` (Task 8), `ItemDirector`/`ItemPet`/`ScriptStep` (Task 5), `AppModel.eatFromBowl`, `cheer` (Tasks 2, 7), `SpriteAnimator.stalk/jump/swipe/eat/lie/sleep/idle`.
- Produces: `WalkerState.inBox: Bool`.

- [ ] **Step 1: State.** `WalkerState`: add `var inBox = false` (doc: "Sitting in the box: the box's front is drawn over the cat."). `PetActor`: add
```swift
    /// The current step has done its one-off action (take a portion, kick).
    var stepEntered = false
    /// Where `.goToItem` is heading.
    var itemSpot: (point: CGPoint, facing: Facing)?
    /// Called whenever the script ends or is cancelled.
    var onScriptEnd: (() -> Void)?
```
and in `endScript()` add `state.inBox = false`, `itemSpot = nil`, `stepEntered = false`, then `onScriptEnd?()` as the last line.
In `start(on:visible:)`, after creating each actor: `actor.onScriptEnd = { [weak self] in self?.items?.director.release(cat: slot) }`.
In `start(_ script:on:now:)` add `a.stepEntered = false` and `a.itemSpot = nil`.

- [ ] **Step 2: `runScript` — shared walk helper and new steps.** Add helper:
```swift
    /// Issues the walk, then follows it; true while the cat is still on its way.
    private func walk(_ a: PetActor, to p: CGPoint, gait: Gait, now: Date) -> Bool {
        if !a.goToIssued {
            a.faceOverride = nil
            a.state.scriptClip = nil
            a.stopAnimation(at: a.liveOrigin)
            a.planner.relocate(to: a.host.frame.origin, now: now)
            a.planner.goTo(p, gait: gait, now: now)
            a.goToIssued = true
            let speed = (gait == .run ? WalkPlanner.runSpeed : WalkPlanner.speed) * a.planner.speedFactor
            a.goToDeadline = now.addingTimeInterval(Double(hypot(p.x - a.planner.position.x,
                                                                 p.y - a.planner.position.y) / speed) + 2)
            return true
        }
        if !a.planner.isResting && now < a.goToDeadline { return true }
        a.goToIssued = false
        return false
    }

    private func show(_ a: PetActor, _ clip: SpriteClip) {
        if a.state.scriptClip != clip { a.state.scriptClip = clip }
    }
```
Replace the `.goTo` case body with `if walk(a, to: p, gait: gait, now: now) { return false }`, and replace the Task 5 placeholder case with:
```swift
            case .goToItem(let kind, let gait):
                if !a.goToIssued {
                    guard let spot = items?.approach(kind, catOrigin: a.liveOrigin) else { break } // item gone
                    a.itemSpot = spot
                }
                if let spot = a.itemSpot, walk(a, to: spot.point, gait: gait, now: now) { return false }
                a.faceOverride = a.itemSpot?.facing
                a.itemSpot = nil
            case .eatFromBowl:
                if !a.stepEntered {
                    a.stepEntered = true
                    if !model.eatFromBowl(a.slot) { break } // bowl emptied meanwhile
                }
                if elapsed < ItemDirector.eatSeconds {
                    show(a, SpriteAnimator.eat(a.faceOverride ?? a.state.facing))
                    return true
                }
                a.state.scriptClip = nil
            case .kickBall:
                let f = a.faceOverride ?? a.state.facing
                if elapsed < 1.2 { show(a, SpriteAnimator.stalk(f)); return true }
                if elapsed < ItemDirector.kickAt { show(a, SpriteAnimator.jump(f)); return true }
                if !a.stepEntered {
                    a.stepEntered = true
                    items?.kickBall(facing: f)
                    model.cheer(a.slot, .kickedBall)
                }
                if elapsed < ItemDirector.kickSeconds { show(a, SpriteAnimator.swipe(f)); return true }
                a.state.scriptClip = nil
            case .sitInBox(let s):
                if elapsed < s {
                    if !a.state.inBox { a.state.inBox = true }
                    show(a, SpriteAnimator.idle)
                    return true
                }
                a.state.inBox = false
                a.state.scriptClip = nil
                model.cheer(a.slot, .rested)
            case .sleepOnBed(let s):
                let f = a.faceOverride ?? a.state.facing
                if elapsed < 2 { show(a, SpriteAnimator.lie(f)); return true }
                if elapsed < 2 + s { show(a, SpriteAnimator.sleep(f)); return true }
                a.state.scriptClip = nil
                model.cheer(a.slot, .rested)
```
Where `a.stepIndex += 1` happens, add `a.stepEntered = false` right after it.

- [ ] **Step 3: Run the director.** Add:
```swift
    /// Sends free cats to items (before social: items come first).
    private func runItems(now: Date) {
        guard let items else { return }
        let cats: [ItemPet] = actors.map { a in
            let cat = model.cats[a.slot]
            let info = model.activityInfo(a.slot)
            let free = !a.state.isExpanded && !hidden && a.script == nil && cat.petState == .idle
                && cat.quiz == nil && a.crossing == nil && a.planner.exiting == nil
            return ItemPet(id: a.slot, screen: a.screen, position: a.liveOrigin, isFree: free,
                           isMoving: a.state.motion != nil, fullness: Double(cat.fullness), mood: cat.mood,
                           activity: info.name, activityStartedAt: info.start)
        }
        let scripts = items.director.update(cats: cats, items: items.liveItems(), ballRolling: items.isBallRolling, now: now)
        for (slot, script) in scripts.sorted(by: { $0.key < $1.key }) where actors.indices.contains(slot) {
            start(script, on: actors[slot], now: now)
        }
    }
```
In `tick()`: `if tickCount % Self.socialEvery == 0 { runItems(now: now); runSocial(now: now) }`.
Sluggish cats skip interactions: in `runSocial`, extend `free` with `&& cat.mood != .sluggish`.
In `start(on:visible:)` after creating `items`: 
```swift
        items.onUserMovedItem = { [weak self] kind in
            guard let self, let slot = self.items?.director.users[kind], self.actors.indices.contains(slot) else { return }
            self.cancelScript(self.actors[slot])
        }
```

- [ ] **Step 4: Box front over the cat** — `WalkerView`: on the `PetView(...)` chain, after `.frame(width:height:)` add
```swift
                .overlay(alignment: .bottom) {
                    if walker.inBox { PixelIconView(name: "item-box-front") }
                }
```

- [ ] **Step 5: Build + full tests; commit** `feat: cats eat from the bowl, play ball, nap on the bed, sit in the box`.

---

### Task 10: Build, kiểm tra bằng tay, README

- [ ] **Step 1:** `scripts/test.sh 2>&1 | grep -E "✘|Test run with"` — all pass.
- [ ] **Step 2:** `pkill -x KotobaPet; scripts/build-app.sh && open build/KotobaPet.app`.
- [ ] **Step 3: Manual checks** (mode "Đi khắp màn hình"):
  - Vật phẩm… › Đặt ra cả 4: hiện ở mép dưới màn chính, cách nhau, dưới mèo.
  - Kéo từng món; chế độ mép dưới chỉ kéo ngang.
  - Bấm bát → menu đổ đồ; đổ 5 phần hạt → phần thứ 6 mờ "Bát đầy rồi"; đổ cá → mờ "Bát đang đựng Hạt".
  - Sửa tay `fullness` một con thành 40 trong `pet-life.json`, mở lại app: con đó đi tới bát ăn 3 s, bát vơi, No/Vui tăng.
  - Bấm cuộn len: lăn, nảy, dừng; 1–2 con chạy theo, con gần nhất rình–vồ–đập.
  - Đợi một con ngủ trưa: nó tới nệm. Đợi một con vào hộp: chỉ thấy nửa trên.
  - Trả lời sai một câu: Vui con đó giảm 10 (ô cho ăn hiện `No … · Vui …`).
  - Chuyển chế độ góc: vật phẩm ẩn; quay lại: hiện đúng chỗ.
  - Hai màn hình: kéo bát sang màn kia; chỉ mèo màn đó tới ăn.
- [ ] **Step 4: README** — thêm sau mục "Đố từ & cho ăn":
```markdown
## Vật phẩm & thanh Vui

🐾 › Vật phẩm… để đặt ra màn hình bát ăn, cuộn len, nệm và hộp (chỉ ở chế độ đi lại). Rê chuột vào đồ để kéo; bấm bát để đổ đồ ăn từ túi (tối đa 5 phần) — mèo nào No dưới 50 sẽ tự lại ăn. Bấm cuộn len để ném, chuột phải để cất. Mèo tự tìm tới nệm khi ngủ trưa và thỉnh thoảng chui vào hộp.

Mỗi con có thanh **Vui** (bắt đầu 100): trả lời sai −10, hết giờ −5, được ăn/chơi/nằm nệm thì tăng, đói lâu thì giảm. Vui thấp thì mèo ù lì, nằm nhiều, đi chậm và không chơi.
```
- [ ] **Step 5: Commit** `docs: items and happiness in the README`.
