# Cat Flock: several cats, each carrying its own word

Date: 2026-12-14 · Status: approved in conversation · Builds on `2026-12-14-walking-pet-design.md` (§10 overlay)

## 1. Goal

In the walking modes, several cats share the screen. Each carries a different word, they change
words on their own staggered beat, and they interact (greet, play, nap together, swap words,
follow each other). A Settings window previews the cats and holds all preferences.

## 2. Cats come from sprite sheets

- Every `cat-<id>.png` bundled in `Contents/Resources` (copied from `Resources/Cats/`) is one cat.
  All sheets use the pack's layout (64×64 frames, same rows).
- Display names: `orange` → "Mèo cam", `black` → "Mèo đen", `white` → "Mèo trắng"; any other
  id → "Mèo <id>". Order: known ids first in that order, then others alphabetically.
- Adding a sheet and rebuilding adds a cat; no code change.
- The current `CatBreed` enum becomes `CatSkin` (id + name), discovered at launch.

## 3. Which cats are shown

- Setting `enabledCats: [String]` (skin ids). Default: `["orange"]`; migrated from the old
  `catBreed` setting when present. Never empty (the last one cannot be turned off).
- Walking modes: one cat per enabled skin, in catalog order.
- Corner mode: exactly one cat — the first enabled skin. The cat chooser is a radio there
  (choosing a cat in corner mode moves it to the front of `enabledCats`, others stay enabled).

## 4. Words: `WordDealer` (KotobaCore)

Replaces `VocabRotator`. Ordering logic (random shuffle-bag / file order, hide known) is kept.

- N **slots**, one per shown cat. Each slot: current word index (or nil), own back/forward
  history, own countdown, `assignedAt` (when it got its word).
- **Staggered**: when the slot count is set to N, slot *i* gets deadline
  `now + interval × (i+1)/N`; after each change the deadline is `now + interval`.
- **No duplicates**: a new word is drawn from the shared order, skipping indices held by other
  slots. If fewer eligible words remain than slots, the extra slots hold nil (no sign).
- `next(slot)`, `prev(slot)` (prev skips words now held by another slot), `toggleKnown(slot)`
  (as today: the word stays with its ✓ badge so a second click can undo it, and is skipped
  later; when no eligible word is left, every slot becomes empty),
  `tick(now) -> [slot]` (slots whose word changed), `pause/resume` (all slots),
  `setInterval`, `setOrder`, `setHideKnown`, `resetKnown`, `replaceSet` (keeps words still present).
- `swap(a, b, now)`: exchanges the two words when both `assignedAt` are ≥ 10 s ago; resets both
  deadlines to `now + interval`. Returns whether it swapped.
- Progress: known words per set as today; saved position = slot 0's index.
- Corner mode = 1 slot; same code path.

## 5. Per-cat state

- One `PetBrain` per cat: excited when its own word changes, talking while its word is spoken,
  happy when its word is marked known, poked when clicked. Sleepy (no interaction for 10 min)
  and celebrate (all words known) apply to every cat: user interaction is broadcast, celebrate
  is set on all brains.
- One `IdleDirector` per cat (random activities, unchanged).
- Auto-speak speaks the word of the cat whose word just changed.

## 6. Flock in the walking overlay

- `FlockController` replaces `WalkerController`: one `OverlayPanel`, one 15 Hz tick, N
  `CatActor`s. A `CatActor` owns its fixed-size `WalkerHostView`, `WalkPlanner`, motion state
  and hover state (all from the current single-cat controller, moved per cat).
- Start positions: spread evenly across the overlay width (bottom edge) / random (wander).
- `WalkPlanner.goTo(_ point: CGPoint, gait: Gait, now: Date)`: starts a leg to that point now
  (clamped), overriding rest. `isIdle` (resting, not held) for the social logic.

## 7. Interactions: `SocialDirector` (KotobaCore, pure, seeded RNG)

Input each tick: per cat `id, position, facing, isMoving, isBusy` (hovered, pet state not idle,
or in an interaction), `activityName` (from IdleDirector), `wordAge`. Output: commands —
`goTo(cat, point, gait)`, `face(cat, facing)`, `play(cat, [CatClip steps])`, `swapWords(a, b)`,
`release(cat)`. Each interaction can be switched off (settings).

| # | Interaction | Trigger | Sequence |
|---|---|---|---|
| 1 | Greet | two free cats within 120 pt (bottom: |dx|; wander: distance); pair cooldown 60 s | both stop, face each other, meow 2 s |
| 4 | Swap words | right after a greet, p = 0.5, both words ≥ 10 s old | `swapWords`; signs cross-fade |
| 2 | Play | right after a greet, p = 0.35 | A swipe toward B 1.2 s; B hiss or jump 1.2 s; B runs away 150–250 pt, A runs to 60 pt behind B's destination; both sit |
| 3 | Nap together | a cat starts a nap and another free cat exists, p = 0.4 | the other walks to 70 pt beside the napper, faces it, lies 2 s, naps for the napper's remaining nap |
| 5 | Follow | a cat starts a leg and another free cat exists, p = 0.2 | follower goes to the leader's destination offset 70 pt behind (opposite to the leader's heading), same gait, 0.8 s later |

- **Separation**: when two cats rest within 50 pt outside an interaction, the later one walks
  80–150 pt away.
- **Sign stacking**: signs whose cats are horizontally within a sign width are stacked; the cat
  further right gets its sign lifted by the other sign's height + 4 pt. The hovered cat is on top.
- **Hover**: one expanded cat at a time. Hovering a cat in an interaction cancels it; the partner
  is released.

## 8. Settings window

Menu 🐾 › "Cài đặt…" (⌘,). A regular window (~560×440) with a sidebar:

- **Mèo**: grid of cards — animated preview at 2× (cycles walk, run, lick, nap, …; hover shows
  the walk), name, checkbox (radio in corner mode), hint on adding `cat-<tên>.png` sheets.
- **Hiển thị**: mode, background opacity slider with a sample sign, interaction switches (5).
- **Từ vựng**: set, interval, order, hide known, auto speak, open folder, reload, reset progress.
- **Hệ thống**: launch at login, ⌥J hint.

The status menu keeps: show/hide, Chế độ, Bộ từ, Cài đặt…, open folder, quit.

## 9. Targets and testing

- App CPU < 2 % with 3 cats walking (≈0.7 % today with 1).
- Unit tests: `CatSkin` naming/order, `WordDealer` (stagger, no duplicates, extra slots nil,
  prev skipping held words, swap guard, known handling, ported rotator behaviour),
  `WalkPlanner.goTo`, `SocialDirector` (each trigger, cooldown, swap guard, nap placement,
  follow offset, switches off, busy cats ignored).
- UI: screenshots with a temporary debug flag forcing interactions; CPU measured with 3 cats.
