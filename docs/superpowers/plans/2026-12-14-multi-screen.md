# Multi-Screen Walking Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Cats walk across all connected screens: one overlay per screen, cats hand off through shared edges.

**Architecture:** `ScreenLayout` (KotobaCore) finds doors between screen frames. `WalkPlanner` gets exits: legs
may end at a door and report `exited`. `FlockController` owns one `OverlayPanel` per screen, slides a cat half
out, moves its host view to the neighbouring overlay, gives it a new planner there and walks it in. Social,
hover, neighbours and sign stacking run per screen.

**Tech Stack:** Swift 6.3, SwiftPM, AppKit + SwiftUI, Swift Testing. `scripts/test.sh`, `scripts/build-app.sh`.

## Global Constraints

- Spec: `docs/superpowers/specs/2026-12-14-multi-screen-design.md`.
- Doors: frames share an edge within 1 pt, shared stretch ≥ 40 pt.
- Wander exit chance 0.25; enter 120–400 pt after crossing.
- Bottom-edge mode uses only left/right doors.
- Setting `crossScreens`, default true, in Settings › Hiển thị. Off or 1 screen = current behaviour.
- Corner mode unchanged. No Accessibility permission. Commits end with
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- After manual tests restore the user's defaults: `displayMode wander`, `defaults delete local.kotobapet enabledCats`.

---

### Task 1: ScreenLayout finds doors between screens

**Files:**
- Create: `Sources/KotobaCore/ScreenLayout.swift`
- Test: `Tests/KotobaCoreTests/ScreenLayoutTests.swift`

**Interfaces:**
- Produces: `enum Edge { left, right, top, bottom; var opposite: Edge }`,
  `struct Door { edge: Edge; to: Int; span: ClosedRange<CGFloat> }`,
  `struct ScreenLayout(frames: [CGRect])` with `doors(from: Int) -> [Door]`, `static minSpan = 40`.

- [ ] **Step 1: Write the failing tests**

```swift
import CoreGraphics
import Testing
@testable import KotobaCore

// The user's real layout: Mi 27 (main, left) and HP E243i (right, 73 pt lower, taller).
private let mi = CGRect(x: 0, y: 0, width: 1920, height: 1080)
private let hp = CGRect(x: 1920, y: -73, width: 1920, height: 1200)

@Test func sideBySideScreensShareADoor() {
    let layout = ScreenLayout(frames: [mi, hp])
    #expect(layout.doors(from: 0) == [Door(edge: .right, to: 1, span: 0...1080)])
    #expect(layout.doors(from: 1) == [Door(edge: .left, to: 0, span: 0...1080)])
}

@Test func stackedScreensShareTopAndBottom() {
    let top = CGRect(x: 200, y: 1080, width: 1440, height: 900)
    let layout = ScreenLayout(frames: [mi, top])
    #expect(layout.doors(from: 0) == [Door(edge: .top, to: 1, span: 200...1640)])
    #expect(layout.doors(from: 1) == [Door(edge: .bottom, to: 0, span: 200...1640)])
}

@Test func separatedOrBarelyTouchingScreensHaveNoDoor() {
    let apart = CGRect(x: 2000, y: 0, width: 1920, height: 1080)
    #expect(ScreenLayout(frames: [mi, apart]).doors(from: 0).isEmpty)
    let corner = CGRect(x: 1920, y: 1050, width: 1920, height: 1080) // shares 30 pt only
    #expect(ScreenLayout(frames: [mi, corner]).doors(from: 0).isEmpty)
}

@Test func edgeOpposites() {
    #expect(Edge.left.opposite == .right && Edge.top.opposite == .bottom)
}
```

- [ ] **Step 2: Run** `scripts/test.sh` — expect compile errors (no `ScreenLayout`).

- [ ] **Step 3: Implement**

```swift
import CoreGraphics

public enum Edge: Sendable, Hashable {
    case left, right, top, bottom
    public var opposite: Edge {
        switch self { case .left: .right; case .right: .left; case .top: .bottom; case .bottom: .top }
    }
}

/// A stretch of a screen's edge shared with a neighbouring screen.
public struct Door: Equatable, Sendable {
    public let edge: Edge
    public let to: Int
    /// Global coordinates along the edge: y for left/right, x for top/bottom.
    public let span: ClosedRange<CGFloat>
    public init(edge: Edge, to: Int, span: ClosedRange<CGFloat>) { self.edge = edge; self.to = to; self.span = span }
}

/// How screens touch each other (frames in global coordinates).
public struct ScreenLayout: Sendable {
    public static let tolerance: CGFloat = 1
    public static let minSpan: CGFloat = 40
    public let frames: [CGRect]

    public init(frames: [CGRect]) { self.frames = frames }

    public func doors(from i: Int) -> [Door] {
        let a = frames[i]
        var out: [Door] = []
        for (j, b) in frames.enumerated() where j != i {
            let ys = overlap(a.minY...a.maxY, b.minY...b.maxY)
            let xs = overlap(a.minX...a.maxX, b.minX...b.maxX)
            if abs(a.maxX - b.minX) <= Self.tolerance, let ys { out.append(Door(edge: .right, to: j, span: ys)) }
            if abs(a.minX - b.maxX) <= Self.tolerance, let ys { out.append(Door(edge: .left, to: j, span: ys)) }
            if abs(a.maxY - b.minY) <= Self.tolerance, let xs { out.append(Door(edge: .top, to: j, span: xs)) }
            if abs(a.minY - b.maxY) <= Self.tolerance, let xs { out.append(Door(edge: .bottom, to: j, span: xs)) }
        }
        return out
    }

    private func overlap(_ a: ClosedRange<CGFloat>, _ b: ClosedRange<CGFloat>) -> ClosedRange<CGFloat>? {
        let lo = max(a.lowerBound, b.lowerBound), hi = min(a.upperBound, b.upperBound)
        return hi - lo >= Self.minSpan ? lo...hi : nil
    }
}
```

- [ ] **Step 4: Run** `scripts/test.sh` — all pass.
- [ ] **Step 5: Commit** `feat: ScreenLayout finds doors between screens`.

---

### Task 2: WalkPlanner exits

**Files:**
- Modify: `Sources/KotobaCore/WalkPlanner.swift`
- Test: `Tests/KotobaCoreTests/WalkPlannerTests.swift`

**Interfaces:**
- Consumes: `Edge` (Task 1).
- Produces: `struct Exit { edge: Edge; span: ClosedRange<CGFloat> }` (local origin coords along the edge),
  `WalkPlanner.exits: [Exit]`, `exitChance: Double = 0.25`, `exiting: Exit?` (current leg ends at a door),
  `WalkSnapshot.exited: Exit?` (set on the tick the door is reached).

- [ ] **Step 1: Write the failing tests** (append)

```swift
@Test func bottomEdgeLegPastADoorLeavesTheScreen() {
    let b = CGRect(x: 0, y: 0, width: 1000, height: 0)
    let p = planner(.bottomEdge, b, start: CGPoint(x: 990, y: 0), seed: 4)
    p.exits = [Exit(edge: .right, span: 0...0)]
    var exited: Exit?
    for i in 1...6000 where exited == nil {
        exited = p.tick(now: at(Double(i) * 0.1)).exited
    }
    #expect(exited == Exit(edge: .right, span: 0...0))
    #expect(p.position.x == 1000)
}

@Test func withoutExitsTheEdgeIsAWall() {
    let b = CGRect(x: 0, y: 0, width: 1000, height: 0)
    let p = planner(.bottomEdge, b, start: CGPoint(x: 990, y: 0), seed: 4)
    var any = false
    for i in 1...6000 { any = any || p.tick(now: at(Double(i) * 0.1)).exited != nil }
    #expect(!any)
}

@Test func wanderPicksADoorPoint() {
    let b = CGRect(x: 0, y: 0, width: 800, height: 600)
    let p = planner(.wander, b, start: CGPoint(x: 100, y: 100), seed: 6)
    p.exitChance = 1
    p.exits = [Exit(edge: .left, span: 200...300)]
    _ = p.tick(now: w0)
    let t = p.target!
    #expect(t.x == 0 && (200...300).contains(t.y))
    #expect(p.exiting?.edge == .left)
}

@Test func goToCancelsAnExitLeg() {
    let b = CGRect(x: 0, y: 0, width: 800, height: 600)
    let p = planner(.wander, b, start: CGPoint(x: 100, y: 100), seed: 6)
    p.exitChance = 1
    p.exits = [Exit(edge: .left, span: 200...300)]
    _ = p.tick(now: w0)
    p.goTo(CGPoint(x: 400, y: 400), gait: .walk, now: w0)
    #expect(p.exiting == nil)
}
```

- [ ] **Step 2: Run** — compile errors (no `Exit`).

- [ ] **Step 3: Implement**

In `WalkPlanner.swift`:

```swift
/// A door on one side of the walk bounds (span along that side, in origin coordinates).
public struct Exit: Equatable, Sendable {
    public let edge: Edge
    public let span: ClosedRange<CGFloat>
    public init(edge: Edge, span: ClosedRange<CGFloat>) { self.edge = edge; self.span = span }
}
```

`WalkSnapshot` gets `public var exited: Exit? = nil`.

Planner members:

```swift
    /// Sides that lead to another screen. Bottom-edge mode uses only left/right.
    public var exits: [Exit] = []
    /// Wander mode: chance that a new leg heads for a door.
    public var exitChance: Double = 0.25
    /// The current leg ends at this door.
    public private(set) var exiting: Exit?
```

- `startLeg`: first line `exiting = nil`.
  - Wander: before the normal target, `if !exits.isEmpty, Double.random(in: 0..<1, using: &rng) < exitChance`
    → `let e = exits.randomElement(using: &rng)!`, target on that side (`left` x=minX, `right` x=maxX,
    `bottom` y=minY, `top` y=maxY; along-coordinate random in `e.span` clamped to bounds), `exiting = e`.
  - Bottom edge: `let raw = position.x + direction * length`; if `raw > bounds.maxX` and there is an exit with
    edge `.right` (or `raw < bounds.minX` and `.left`), target is that side at `bounds.minY`, `exiting` = it;
    tried for `direction` first, then `-direction`, before the existing `edgeTarget`.
- Arrival in `tick` (`step >= distance`): if `exiting` is set, return a snapshot with `exited = exiting`,
  clear it and rest until `now` (the controller takes the cat away).
- `goTo` and `relocate`: `exiting = nil`.
- Door legs skip personal space.

- [ ] **Step 4: Run** — all pass (including the old planner tests).
- [ ] **Step 5: Commit** `feat: WalkPlanner legs can leave through doors`.

---

### Task 3: crossScreens setting

**Files:**
- Modify: `Sources/KotobaPet/AppSettings.swift`, `Sources/KotobaPet/AppModel.swift`,
  `Sources/KotobaPet/Settings/SettingsView.swift`

**Interfaces:**
- Produces: `AppSettings.crossScreens: Bool` (default true), `AppModel.crossScreens` (observed),
  `AppModel.setCrossScreens(_:)` which stores it and calls `onLayoutChange`.

- [ ] **Step 1:** AppSettings:

```swift
    /// Walking modes: cats walk across all connected screens.
    var crossScreens: Bool {
        get { defaults.object(forKey: "crossScreens") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "crossScreens") }
    }
```

- [ ] **Step 2:** AppModel: `private(set) var crossScreens: Bool` (init from settings) and

```swift
    func setCrossScreens(_ on: Bool) {
        guard on != crossScreens else { return }
        settings.crossScreens = on
        crossScreens = on
        onLayoutChange?()
    }
```

- [ ] **Step 3:** SettingsView `DisplayPane`, after the mode picker:

```swift
        Toggle("Đi qua các màn hình", isOn: Binding(get: { model.crossScreens }, set: { model.setCrossScreens($0) }))
            .disabled(model.displayMode == .corner || NSScreen.screens.count < 2)
        Text("Mèo đi qua cạnh chung sang màn bên cạnh.").font(.caption).foregroundStyle(.secondary)
```

- [ ] **Step 4:** `scripts/test.sh` builds and passes. Commit `feat: crossScreens setting`.

---

### Task 4: FlockController across screens

**Files:**
- Modify: `Sources/KotobaPet/Walker/FlockController.swift`, `Sources/KotobaPet/AppDelegate.swift`

**Interfaces:**
- Consumes: `ScreenLayout`, `Door`, `Exit`, `WalkPlanner.exits/exiting`, `WalkSnapshot.exited`, `AppModel.crossScreens`.
- Produces: `FlockController.onScreensChanged: (() -> Void)?`.

- [ ] **Step 1: Screens and overlays.** Replace `overlay` with `screens: [NSScreen]` and `overlays: [OverlayPanel]`.
  In `start(on:visible:)`: `screens = crossScreens && NSScreen.screens.count > 1 ? [start] + others : [start]`
  (`start = screen ?? NSScreen.main`), one overlay each, laid out like today's `layoutOverlay`.
  `layout = ScreenLayout(frames: screens.map(\.frame))`.
- [ ] **Step 2: Actors per screen.** `CatActor` gets `var screen = 0` and `var doors: [Door] = []`.
  Cat `slot` starts on screen `slot % screens.count`; bottom-edge start x spreads the cats of that screen.
  `makePlanner(for actor, start:)` builds the planner with `walkBounds(for:)` of its screen, `neighbours` filtered
  to the same screen, and exits from `doorsFor(screen)`:
  - bottom edge: only `.left/.right` doors → `Exit(edge:, span: 0...0)`;
  - wander: left/right → span = door.span ∩ overlay y range, minus overlay.minY, upper bound minus
    `collapsedSize.height`, clamped to bounds; top/bottom → same with x and width. Drop empty spans.
  `actor.doors` keeps the matching `Door` for each exit (same order).
- [ ] **Step 3: Coordinates.** Every place that used `overlay` now uses `overlays[a.screen]`:
  `walkBounds`, `clamped`, `keepInside`, hover (`local = mouse - overlays[a.screen].frame.origin`, visible check per
  overlay), `screensChanged`. Hover sets `ignoresMouseEvents = (slot of that overlay != expanded)` on every overlay.
- [ ] **Step 4: Crossing.** `CatActor` gets `var crossing: (door: Door, until: Date)?`.
  In `step`, when `snap.exited` is set: find the door (`doors[planner.exits.firstIndex(of: exited)]`),
  slide to the half-out point (sprite 84×72 pt = `CatSheet.displaySize`):
  `right: x = width - w/2`, `left: x = -w/2`, `top: y = height - h/2`, `bottom: y = -h/2` (other coordinate unchanged),
  using `animate` with duration distance/speed, and set `crossing` until the slide ends.
  While `crossing` is set, skip the planner. When it ends call `handOff(a, door, now)`:
  - global point along the door = overlay origin + live origin;
  - new screen `j = door.to`; entry edge `door.edge.opposite`; entry origin in overlay j: mirror of the half-out point
    on that edge (`left: x = -w/2`, `right: x = width - w/2`, `bottom: y = -h/2`, `top: y = height - h/2`);
    other coordinate = global − overlay j origin (bottom-edge mode: y = 0), clamped to j's bounds;
  - `removeFromSuperview`, add to `overlays[j].contentView`, `stopAnimation(at: entry)`, `a.screen = j`,
    `makePlanner(for: a, start: clamped entry)`, then `planner.goTo(inward point 120–400 pt from the edge, gait: previous gait)`.
- [ ] **Step 5: Per-screen social and signs.** `runSocial`: group actors by screen; for each group with ≥ 2 cats call
  `social.update` with that screen's `socialBounds`. `isFree` also requires `crossing == nil && planner.exiting == nil`.
  `stackSigns` runs per group.
- [ ] **Step 6: Visibility & screens.** `setVisible`/`stop` act on all overlays. `screensChanged` calls `onScreensChanged`;
  AppDelegate sets `controller.onScreensChanged = { [weak self] in self?.applyMode() }`.
- [ ] **Step 7:** `scripts/test.sh` passes. Build with `scripts/build-app.sh`, run 1 cat in bottom-edge and wander mode;
  with a temporary `// DEBUG` log of hand-offs, screenshot a cat on the HP screen after crossing (both modes).
  Remove debug, commit `feat: cats walk across all screens`.

---

### Task 5: README, CPU, wrap-up

- [ ] README: section "Nhiều màn hình" (mèo qua cạnh chung, tuỳ chọn trong Cài đặt › Hiển thị).
- [ ] CPU with 1 and 3 cats (target < 2 % average). Restore user defaults.
- [ ] Full tests; commit `docs: multi-screen walking`. Report to the user with what to check by hand.
