# KotobaPet — Walking Pet Mode Design Spec

**Date:** 2026-12-14
**Status:** Approved in brainstorming, pending spec review
**Builds on:** `2026-12-14-kotoba-pet-design.md` (corner card app, already implemented)

## 1. Goal

Let the pixel cat carry the current vocabulary word on a small sign and walk around the
screen, as an alternative to sitting in the corner card. More visible, still unobtrusive.

## 2. Display Modes

New menu item 🐾 › **Chế độ** with three options (persisted in `UserDefaults`, key `displayMode`):

| Mode | Menu title | Behavior |
|---|---|---|
| `.corner` | Ngồi ở góc | Existing corner card, unchanged |
| `.bottomEdge` | Đi dọc mép dưới | Walks back and forth along the bottom of the screen's visible frame (just above the Dock). **Default.** |
| `.wander` | Đi khắp màn hình | Walks to random points anywhere in the visible frame |

Only one cat/panel exists at a time. Switching mode swaps the panel content in place.

## 3. Walking Behavior

### 3.1 Movement
- Speed: **40 pt/s** (constant, straight lines).
- **Bottom edge:** each leg picks a random distance **200–600 pt** in the current facing
  direction, clamped to the bounds; if the clamped distance is < 40 pt, the cat turns around
  and walks the leg the other way. After each leg it rests **4–10 s**.
- **Wander:** each leg targets a uniformly random point inside the bounds. After each leg it
  rests **6–15 s**.
- Facing is `.right` when the target x is greater than current x, `.left` when smaller,
  unchanged when equal.
- While resting the cat uses the existing front-facing sitting frames (idle blink / tail flick).

### 3.2 Bounds
- Bounds = `visibleFrame` of the screen containing the panel's centre, shrunk so the whole
  panel (collapsed size) stays inside: origin range `x ∈ [minX, maxX − width]`,
  `y ∈ [minY, maxY − height]`.
- Bottom edge mode keeps `y = minY` of that range.
- Recomputed on `NSApplication.didChangeScreenParametersNotification` and after a drag; the
  position is clamped into the new bounds.
- The cat never crosses to another screen on its own; dragging it to another screen moves it
  there.

### 3.3 Interaction
- **While moving:** panel `ignoresMouseEvents = true` (clicks pass through).
- Every tick the controller checks `NSEvent.mouseLocation`; when the pointer is inside the
  panel frame: **hold** — cat stops, faces front, `ignoresMouseEvents = false`, sign expands
  to the full card (word, reading, meaning, example, controls ◀ ▶ 🔊 ✓ and position/countdown).
- When the pointer leaves: sign collapses immediately; walking resumes **1.5 s** later
  (release delay). Re-entering within the delay cancels the resume.
- Click on cat → existing poke reaction. Hover counts as user interaction (wakes sleepy cat).
- **Drag** (while held, panel accepts mouse) moves the panel; on drag end the planner is
  relocated to the new origin. In bottom-edge mode y snaps to the bottom of the bounds.
- While held, the panel resizes for the expanded card keeping the cat's feet point fixed
  (bottom-left corner of the panel stays put; the card grows upward and to the right, and is
  clamped back inside the screen if it would overflow).

### 3.4 Interplay with existing states
- Pet `sleepy` → cat stops where it is and sleeps (planner held); resumes when woken.
- Pet `celebrate` (all words known) → stays in place celebrating.
- Pet transient states (`excited` hop on word change, `talking`, `happy`, `poked`) play
  in place; walking continues afterwards (`excited` does not stop walking; `talking`,
  `happy`, `poked` hold for their duration).
- ⌥J hides the panel: rotation countdown pauses (existing) **and** walking pauses.

## 4. Sign (collapsed)

- Above the cat's head, centred on the cat: word **22 pt bold**, below it `reading · meaning`
  at **11 pt** (reading omitted if nil), single lines, truncated with "…" if wider than
  **170 pt**.
- Same tinted-glass background and opacity setting as the corner card, corner radius 10,
  same text shadows.
- Collapsed panel size ≈ 180 × 120 pt (sign ≈ 50 pt + cat 64 pt + spacing).
- All-known state: sign reads "Hết từ rồi!" ; no sets: "Chưa có từ nào~".

## 5. Sprites

- Add 4 side-view walking frames `walk1…walk4` (32×32, same palette, facing right): body in
  profile, legs alternating through a 4-step cycle, one front paw raised (holding the sign
  pole), scarf visible, tail behind.
- Facing left = horizontal flip in the UI layer (no extra frames).
- Walking frame cycle at **8 fps** while moving and the pet state is `idle`; otherwise the
  existing frame rules apply.

## 6. Architecture

### KotobaCore (pure, unit-tested)
| Unit | Responsibility |
|---|---|
| `DisplayMode` | `enum DisplayMode: String, CaseIterable { case corner, bottomEdge, wander }` |
| `WalkPlanner` | Walking state machine. Inputs: bounds `CGRect` (origin range), start position, mode, injected RNG. API: `tick(now:) -> WalkSnapshot` (position, facing, isMoving), `hold(now:)`, `release(now:)`, `relocate(to:now:)`, `updateBounds(_:now:)`. Speed, leg and rest ranges as static constants. |
| `PetSprites` | + `PetFrame.walk1…walk4` |
| `PetAnimator` | `frame(for:t:isWalking:)` — walk cycle when walking & idle |

### KotobaPet (UI)
| Unit | Responsibility |
|---|---|
| `WalkerController` | Active only in walking modes. AppKit `Timer`: 30 fps while moving, 5 fps while resting/held. Each tick: planner tick → move panel; mouse-location hover check → hold/release, toggle `ignoresMouseEvents`, publish `isHeld`; respects hide (⌥J) and pet hold states. Observes screen changes and panel drags. |
| `WalkerView` | Collapsed: sign + `PetView` (with `isWalking`, `facing`). Held: full card reusing `VocabCardView` + `ControlBar` beside the cat. |
| `PetView` / `PetLayerView` | + `isWalking`, `facing` inputs; flips the sprite layer for `.left`. |
| `FloatingPanel` | Reused. `setContent(_:)` swaps root view; `resize(keepingBottomLeft:)` for expand/collapse. |
| `AppSettings` | + `displayMode` (default `.bottomEdge`). In walking modes the corner `panelOrigin` is not overwritten. |
| `MenuBarController` | + submenu **Chế độ**. |
| `AppDelegate` | Switches between corner layout and `WalkerController` on mode change. |

`ControlBar` becomes `internal` (was `private`) so `WalkerView` can reuse it.

## 7. Performance

- Walking: target **< 3 % CPU**; resting/held: **< 1 %**. Pet frames stay on Core Animation
  layers; panel moves via `setFrameOrigin` only.
- SwiftUI content of the collapsed sign only changes when the word / hold state changes.

## 8. Testing

Unit tests (Swift Testing):
- `WalkPlanner`: positions always inside bounds over a long simulated run (both modes);
  bottom-edge y constant; turns around at edges; leg length 200–600 pt (unless clamped);
  rest durations within mode ranges; speed ≈ 40 pt/s; `hold` freezes position; `release`
  resumes only after 1.5 s; `relocate` clamps and snaps y in bottom-edge mode;
  `updateBounds` clamps the position.
- Sprites: walk frames 32×32, palette-only, differ from each other.
- Animator: walk cycle order at 8 fps; non-idle states keep their frames while walking.

Manual (screenshots): cat walking along the bottom with sign, turning (flip), wander mode,
hover-to-hold expanding the card, mode switching, ⌥J, CPU measurement with `top`.

## 9. Out of Scope

Climbing screen edges, walking across monitors autonomously, multiple cats, physics
(falling/throwing), walking avoidance of windows.

## 10. Revision (2026-12-14): overlay + Core Animation

Measured after the first implementation: moving the panel costs CPU per step (12 Hz ≈ 2 %,
60 Hz ≈ 5 %), and 12 Hz looks choppy. A prototype with a stationary click-through window and
a Core Animation–driven layer ran a smooth 60 fps at ~0 % app CPU. So walking modes now use:

- **OverlayPanel**: transparent, borderless, `ignoresMouseEvents = true` window covering the
  walking area of one screen — bottom-edge mode: a strip of the visible frame, full width,
  **260 pt** tall (room for the expanded card); wander mode: the whole visible frame.
- **WalkerHostView** (NSHostingView of `WalkerView`) is a subview of the overlay, sized to
  its content, moved with `NSAnimationContext` linear animations (duration = distance / 40).
  Its presentation-layer frame is the live position.
- `WalkPlanner` keeps deciding legs and rests; it gains `target` (current leg destination).
  The controller polls at **15 Hz**: on a new target it starts an animation there; on hold it
  stops the animation at the presentation position and relocates the planner to it.
- Hover: mouse (converted to overlay coordinates) inside the presentation frame →
  expand + `ignoresMouseEvents = false`; leaving → collapse, pass-through again.
- Drag: handled by `WalkerHostView` (horizontal only in bottom-edge mode), within the
  overlay's screen. Dragging to another screen is no longer supported (the cat walks on the
  screen where the corner card was when the mode started).
- Expanded card is clamped inside the overlay.
- Targets: app CPU < 1 % while walking.
