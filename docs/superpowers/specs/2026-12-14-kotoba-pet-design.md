# KotobaPet — Design Spec

**Date:** 2026-12-14
**Status:** Approved in brainstorming, pending spec review

## 1. Goal

A small macOS app for passive Japanese vocabulary learning. A floating panel sits in a
screen corner, shows one word at a time from a user-supplied JSON list, and rotates to the
next word on a timer (default 1 minute). A pixel-art pet in the panel reacts to events to
keep the experience lively.

## 2. Platform & Tech

- macOS only, native Swift 6 + SwiftUI (AppKit where needed: `NSPanel`, `NSStatusItem`).
- Built with Swift Package Manager from the command line (no Xcode project). Machine has
  Command Line Tools only, so tests use **Swift Testing** (`import Testing`); if it is
  unavailable, fall back to a small custom test runner executable. Verify in the plan's
  first task.
- A `scripts/build-app.sh` script wraps the SPM release binary into `KotobaPet.app`
  (Info.plist with `LSUIElement = true`, so no Dock icon).
- Project location: `do-something/kotoba-pet/`.

## 3. Vocabulary Data Format

One JSON file = one word set. Files live in `~/Documents/KotobaPet/`.

```json
{
  "name": "JLPT N3 - Bài 1",
  "words": [
    {
      "word": "勉強",
      "reading": "べんきょう",
      "meaning": "học tập",
      "example": "毎日日本語を勉強します。",
      "exampleMeaning": "Mỗi ngày tôi học tiếng Nhật."
    },
    { "word": "約束", "reading": "やくそく", "meaning": "lời hứa, hẹn" }
  ]
}
```

- Required per word: `word`, `meaning`. Optional: `reading`, `example`, `exampleMeaning`.
- `name` is optional; if missing, the file name (without extension) is used.
- On first launch, if the folder does not exist, it is created with one sample file
  (`sample-n5.json`, ~10 words).
- Word identity (for progress) = `word + "|" + (reading ?? "")`, so reordering a file keeps
  "known" marks.

## 4. Architecture

App has no Dock icon; it has a menu bar item (🐾) and one floating panel.

| Unit | Responsibility | Depends on |
|---|---|---|
| `VocabWord`, `VocabSet` | Plain model types (Codable) | — |
| `VocabLoader` | Scan folder, decode each `.json`, return valid sets + per-file errors; skip invalid words | FileManager |
| `VocabRotator` | Current word, timer countdown, next/prev, order mode, known-word filtering, "all known" state | injected `Clock`, injected RNG |
| `ProgressStore` | Persist known-word IDs per set, selected set, position | file at `~/Library/Application Support/KotobaPet/progress.json` |
| `Settings` | Interval, order, selected set, hide-known, auto-speak, panel position, launch at login | `UserDefaults` |
| `Speaker` | Speak Japanese text; report whether a Japanese voice exists | `AVSpeechSynthesizer` |
| `PetSprites` | Pixel matrices + palette for each animation frame | — |
| `PetView` / `PetState` | Render current frame, drive state machine | `PetSprites` |
| `VocabCardView` | Word/reading/meaning/example layout + hover controls | — |
| `FloatingPanel` | Non-activating, always-on-top, all Spaces + full-screen, draggable, remembers position | AppKit |
| `HotkeyManager` | Global ⌥J toggle via Carbon `RegisterEventHotKey` (no Accessibility permission) | Carbon |
| `FolderWatcher` | Watch vocab folder, trigger reload on change (debounced) | `DispatchSource` |
| `MenuBarController` | Status item + menu | all of the above via `AppModel` |
| `AppModel` | `@Observable` glue object wiring everything together | all |

Logic units (`VocabLoader`, `VocabRotator`, `ProgressStore`) have no UI imports and are
unit-tested.

## 5. Floating Panel UI

Approx. 340×130 pt (grows with example sentence), default position bottom-right, 20 pt
margin.

```
┌────────────────────────────────────────┐
│  [pet]               勉強               │
│                     べんきょう           │
│                     học tập            │
│          毎日日本語を勉強します。          │
│          Mỗi ngày tôi học tiếng Nhật.   │
│  ◀  ▶  🔊  ✓      N3-Bài1 · 12/80  ⏱1:23│  ← visible on hover only
└────────────────────────────────────────┘
```

- Vibrancy background (`.ultraThinMaterial`), rounded corners, follows light/dark mode.
- Word large; reading and meaning smaller; example lines smaller still, shown only if present.
- Hover bar: Prev, Next, Speak, Toggle-known (✓ filled when known), set name, position
  `index/total`, countdown `m:ss`.
- Drag anywhere to move; position saved on drag end.
- Word change uses a short cross-fade (~0.3 s).
- Known words (when "hide known" is off) show a small ✓ badge next to the word.

## 6. Pet

Original design: cream-colored pixel cat with a small red scarf. 32×32 sprite rendered at
2× (64 pt), nearest-neighbor scaling. Frames are defined in code as character matrices
mapped to a palette.

| State | Trigger | Animation | Returns to |
|---|---|---|---|
| `idle` | default | breathing loop; random blink / tail flick every 3–6 s | — |
| `excited` | word changed | single hop | idle |
| `talking` | speaking | mouth open/close loop + ♪ floating | idle when speech ends |
| `happy` | marked known | hop + ✨/heart particles | idle |
| `poked` | click on pet | startle hop + random speech bubble (「がんばって！」「すごい！」「もう一回？」「にゃ〜」) for 2 s | idle |
| `sleepy` | no user interaction for 10 min | sleeping loop + "Z…z" | idle on any click / hover |
| `celebrate` | all words in set known | dance loop + bubble "Hết từ rồi! Chọn bộ khác nhé" | stays until set changes / reset |

Auto-rotation does **not** count as user interaction for the sleepy timer.

## 7. Behavior

### Rotation
- Interval options: 30 s, 1 min (default), 2 min, 5 min.
- Order: **Random** (default) = shuffle-bag: shuffle all eligible words, go through the whole
  bag, then reshuffle (avoid the first new word equalling the last old word). **Sequential**
  = file order, wraps around.
- Next/Prev buttons move immediately and reset the countdown. Prev walks back through history
  (in Random mode, the bag order).
- When the panel is hidden (⌥J or menu), the countdown pauses.
- "Hide known words" (default on): known words are excluded from rotation. If off, all words
  rotate.
- If every word in the set is known and hide-known is on → `celebrate` state, no word shown.

### Known marks
- ✓ button toggles known for the current word (mark → pet `happy`; unmark → no animation).
- Marking a word known while hide-known is on does **not** jump immediately; it is excluded
  from the next rotation onward.
- "Reset progress for current set…" asks for confirmation, then clears known marks for that set.

### Speech
- 🔊 speaks `reading ?? word` using a `ja-JP` voice.
- "Auto-speak on word change" setting, default **off**.
- If no `ja-JP` voice is installed: 🔊 disabled, tooltip: "Cài giọng tiếng Nhật trong System
  Settings › Accessibility › Spoken Content".

### Hotkey
- ⌥J toggles panel visibility globally. Fixed in v1 (not user-configurable).

### Persistence
- Settings in `UserDefaults`.
- Progress JSON: `{ "sets": { "<file name>": { "known": ["勉強|べんきょう", ...], "position": 12 } }, "selectedSet": "<file name>" }`.
  Sets keyed by file name.
- `position` is the file-order index of the current word. On restart: Sequential mode resumes
  at `position`; Random mode starts a fresh shuffle-bag beginning with the word at `position`.
  Panel position and visibility are also restored.

## 8. Menu Bar

```
🐾
├─ Ẩn/Hiện ô từ vựng          ⌥J
├─ ────────────
├─ Bộ từ ▸  ✓ N3-Bài1 (12/80)      ← (known/total)
│           N3-Bài2 (0/65)
│           ⚠️ broken.json: <reason>  (disabled item)
├─ Chuyển từ sau ▸  30s · 1 phút · 2 phút · 5 phút
├─ Thứ tự ▸  Ngẫu nhiên · Theo file
├─ ✓ Ẩn từ đã thuộc
├─ Tự phát âm khi đổi từ
├─ ────────────
├─ Mở thư mục từ vựng…
├─ Tải lại bộ từ
├─ Reset tiến độ bộ hiện tại…
├─ Khởi động cùng máy            (SMAppService.mainApp)
└─ Thoát
```

## 9. Error Handling

- Invalid JSON file → skipped; listed in menu as disabled "⚠️ <file>: <reason>" (decoder error
  summary incl. line when available). App never crashes on data.
- Word missing `word` or `meaning` (or empty after trim) → that word skipped; rest of set loads.
- Set with zero valid words → treated like an invalid file ("không có từ hợp lệ").
- No valid sets → card shows pet + "Chưa có từ nào~ Thả file JSON vào thư mục nhé!"; clicking
  the card opens the folder.
- Corrupt `progress.json` → renamed to `progress.corrupt-<timestamp>.json`, start fresh.
- Selected set file removed → fall back to the first valid set.
- Folder changed on disk → `FolderWatcher` reloads (debounce 0.5 s); current word kept if it
  still exists, otherwise move to next.

## 10. Testing

Unit tests (Swift Testing) for logic units:
- `VocabLoader`: valid file; malformed JSON; missing required fields; empty `words`; missing
  `name`; non-JSON files ignored.
- `VocabRotator`: next/prev; sequential wrap; shuffle-bag covers every word once per cycle and
  no immediate repeat across cycles; known words skipped when hide-known on; all-known state;
  countdown with injected clock; pause/resume.
- `ProgressStore`: round-trip save/load; corrupt file recovery; reset set.

UI: manual checklist after `scripts/build-app.sh` — panel floats above full-screen app, drag &
position restore, hover bar, each pet state, ⌥J, speech, menu items, live folder reload.

## 11. Out of Scope (v1)

iCloud sync, spaced repetition (SRS), multiple pets/skins, quiz mode, configurable hotkey,
in-app word editor, Windows/Linux.
