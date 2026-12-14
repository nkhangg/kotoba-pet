# Walking Overlay Refactor Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax.

**Goal:** Smooth 60 fps walking at ~0 % app CPU by animating a view inside a stationary click-through overlay instead of moving a window.
**Spec:** `docs/superpowers/specs/2026-12-14-walking-pet-design.md` §10.

- [ ] **Task 1 — `WalkPlanner.target`** (TDD). Test: after the first tick of a leg, `target` is non-nil
  and (bottom edge) `target.y == bounds.minY`; after `hold`, `target == nil`; while resting `nil`.
  Implement: `public var target: CGPoint? { guard !held, resumeAt == nil, case .moving(let t, _) = phase else { return nil }; return t }`.
  Commit `feat: expose WalkPlanner leg target`.
- [ ] **Task 2 — Overlay walker.** Rewrite `Sources/KotobaPet/Walker/WalkerController.swift` with
  `OverlayPanel`, `WalkerHostView` (self-sizing via `invalidateIntrinsicContentSize` → `fittingSize`,
  drag via mouseDown/Dragged/Up with 3 pt threshold), and `WalkerController(model:mode:)` with
  `start(on:visible:)`, `stop()`, `isVisible`, `setVisible(_:)`; 15 Hz poll; `NSAnimationContext`
  linear moves; hold = stop at presentation origin + `planner.relocate`; collapse → relocate to
  host origin; clamp expanded card inside overlay. Update `AppDelegate` (corner panel only for
  `.corner`; `togglePanel` acts on the active window) and remove `FloatingPanel.setRoot`.
- [ ] **Task 3 — Verify.** Build; log host presentation frame vs planner to confirm coordinates;
  simulate hover with a temporary env flag, screenshot expanded card; measure app CPU walking
  (< 1 %) and WindowServer vs baseline; remove instrumentation; commit
  `perf: walk via Core Animation inside a click-through overlay`.
