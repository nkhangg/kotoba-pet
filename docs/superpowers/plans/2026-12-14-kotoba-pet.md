# KotobaPet Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a macOS menu-bar app that shows a floating, always-on-top card rotating Japanese vocabulary from JSON files, with an animated pixel-art cat.

**Architecture:** SPM package with a pure-logic library `KotobaCore` (models, loader, rotator, progress store, pet sprites/state machine — all unit-tested) and an executable `KotobaPet` (AppKit + SwiftUI shell: panel, menu bar, hotkey, speech). A shell script wraps the release binary into `build/KotobaPet.app`.

**Tech Stack:** Swift 6.3 toolchain (language mode 5), SwiftUI + AppKit, Observation, AVFoundation, Carbon (hotkey), ServiceManagement, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-14-kotoba-pet-design.md`

## Global Constraints

- macOS 14+ (`platforms: [.macOS(.v14)]`), `swiftLanguageModes: [.v5]`.
- Machine has Command Line Tools only: run tests **only** via `scripts/test.sh` (adds Testing.framework search paths). Never plain `swift test`.
- Vocab folder: `~/Documents/KotobaPet/`. Progress file: `~/Library/Application Support/KotobaPet/progress.json`.
- Word identity: `word + "|" + (reading ?? "")`.
- Panel width 340 pt, default bottom-right with 20 pt margin, pet sprite 32×32 rendered at 64 pt.
- Default interval 60 s; options 30 s / 1 / 2 / 5 min. Default order random. Hide-known default on. Auto-speak default off.
- Hotkey ⌥J (fixed). Bundle id `local.kotobapet`. `LSUIElement = true`.
- All user-facing strings in Vietnamese exactly as written in this plan.
- No third-party dependencies.
- Deviation from spec §9 (approved by plan author): folder reload uses 2 s polling of a fingerprint (names + sizes + mtimes) instead of a `DispatchSource` watcher, because in-place file edits don't fire directory events. Marking the **last** eligible word known with hide-known on shows the celebrate state immediately.

## File Structure

```
kotoba-pet/
├─ Package.swift
├─ Resources/Info.plist
├─ scripts/test.sh                  # swift test with CLT framework paths
├─ scripts/build-app.sh             # release build → build/KotobaPet.app
├─ Sources/KotobaCore/
│  ├─ VocabModels.swift             # VocabWord, VocabSet
│  ├─ VocabLoader.swift             # LoadError, LoadResult, VocabLoader
│  ├─ VocabRotator.swift            # OrderMode, VocabRotator
│  ├─ ProgressStore.swift           # SetProgress, ProgressData, ProgressStore
│  ├─ PetSprites.swift              # PetFrame, PetSprites (pixel data)
│  ├─ PetAnimator.swift             # frame/hop/breath math
│  └─ PetBrain.swift                # PetState, PetBrain state machine
├─ Sources/KotobaPet/
│  ├─ main.swift                    # NSApplication bootstrap
│  ├─ AppDelegate.swift             # wires panel, menu, hotkey, model
│  ├─ AppSettings.swift             # UserDefaults wrapper
│  ├─ AppModel.swift                # @Observable glue
│  ├─ SampleData.swift              # first-run sample JSON
│  ├─ Speaker.swift                 # AVSpeechSynthesizer wrapper
│  ├─ FolderWatcher.swift           # fingerprint polling
│  ├─ HotkeyManager.swift           # Carbon ⌥J
│  ├─ MenuBarController.swift       # status item + menu, ActionItem
│  └─ UI/
│     ├─ FloatingPanel.swift        # NSPanel + DraggableHostingView
│     ├─ HoverReader.swift          # tracking-area hover (works when panel not key)
│     ├─ ContentView.swift          # card layout, ControlBar, bubble
│     ├─ VocabCardView.swift
│     ├─ PetView.swift              # TimelineView + particles
│     └─ PixelSpriteView.swift      # Canvas renderer + Color(hex:)
└─ Tests/KotobaCoreTests/
   ├─ TestSupport.swift             # SeededRNG, makeSet, tempDir
   ├─ VocabModelsTests.swift
   ├─ VocabLoaderTests.swift
   ├─ VocabRotatorTests.swift
   ├─ ProgressStoreTests.swift
   ├─ PetSpritesTests.swift
   └─ PetBrainTests.swift
```

---

### Task 1: Package scaffold, test runner, models

**Files:**
- Create: `Package.swift`, `scripts/test.sh`, `Sources/KotobaCore/VocabModels.swift`, `Sources/KotobaPet/main.swift` (placeholder), `Tests/KotobaCoreTests/TestSupport.swift`, `Tests/KotobaCoreTests/VocabModelsTests.swift`
- Modify: `.gitignore`

**Interfaces:**
- Produces: `VocabWord(word:reading:meaning:example:exampleMeaning:)` with `id: String`, `speechText: String`; `VocabSet(fileName:name:words:)`; test helpers `SeededRNG(seed:)`, `makeSet(_ n: Int, fileName:) -> VocabSet`, `makeTempDir() -> URL`.

- [ ] **Step 1: Create `Package.swift`**

```swift
// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "KotobaPet",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "KotobaPet", targets: ["KotobaPet"])],
    targets: [
        .target(name: "KotobaCore"),
        .executableTarget(name: "KotobaPet", dependencies: ["KotobaCore"]),
        .testTarget(name: "KotobaCoreTests", dependencies: ["KotobaCore"]),
    ],
    swiftLanguageModes: [.v5]
)
```

- [ ] **Step 2: Create `scripts/test.sh`** and `chmod +x scripts/test.sh`

```bash
#!/usr/bin/env bash
# Runs swift test. With Command Line Tools only, Testing.framework is not on the
# default search path, so pass it explicitly.
set -euo pipefail
cd "$(dirname "$0")/.."
if xcode-select -p | grep -q CommandLineTools; then
  F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
  L=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
  exec swift test -Xswiftc -F"$F" -Xlinker -F"$F" \
    -Xlinker -rpath -Xlinker "$F" -Xlinker -rpath -Xlinker "$L" "$@"
else
  exec swift test "$@"
fi
```

- [ ] **Step 3: Placeholder executable** `Sources/KotobaPet/main.swift`

```swift
print("KotobaPet")
```

- [ ] **Step 4: Append to `.gitignore`**

```
build/
```

- [ ] **Step 5: Write test support + failing model test**

`Tests/KotobaCoreTests/TestSupport.swift`:

```swift
import Foundation
@testable import KotobaCore

/// Deterministic RNG (SplitMix64) for shuffle tests.
struct SeededRNG: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

func makeSet(_ n: Int, fileName: String = "t.json") -> VocabSet {
    VocabSet(fileName: fileName, name: "T",
             words: (0..<n).map { VocabWord(word: "w\($0)", meaning: "m\($0)") })
}

func makeTempDir() -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("kotoba-tests-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
```

`Tests/KotobaCoreTests/VocabModelsTests.swift`:

```swift
import Testing
@testable import KotobaCore

@Test func wordIdCombinesWordAndReading() {
    #expect(VocabWord(word: "勉強", reading: "べんきょう", meaning: "học").id == "勉強|べんきょう")
    #expect(VocabWord(word: "ここ", meaning: "chỗ này").id == "ここ|")
}

@Test func speechTextPrefersReading() {
    #expect(VocabWord(word: "勉強", reading: "べんきょう", meaning: "học").speechText == "べんきょう")
    #expect(VocabWord(word: "ここ", meaning: "chỗ này").speechText == "ここ")
}
```

- [ ] **Step 6: Run tests, expect compile failure**

Run: `scripts/test.sh`
Expected: FAIL — `cannot find 'VocabWord' in scope`.

- [ ] **Step 7: Implement `Sources/KotobaCore/VocabModels.swift`**

```swift
import Foundation

public struct VocabWord: Equatable, Hashable, Sendable {
    public let word: String
    public let reading: String?
    public let meaning: String
    public let example: String?
    public let exampleMeaning: String?

    public init(word: String, reading: String? = nil, meaning: String,
                example: String? = nil, exampleMeaning: String? = nil) {
        self.word = word
        self.reading = reading
        self.meaning = meaning
        self.example = example
        self.exampleMeaning = exampleMeaning
    }

    /// Stable identity used for progress tracking.
    public var id: String { word + "|" + (reading ?? "") }

    /// Text handed to the speech synthesizer.
    public var speechText: String { reading ?? word }
}

public struct VocabSet: Equatable, Sendable {
    /// File name including extension, e.g. "n3-bai1.json". Key for progress.
    public let fileName: String
    public let name: String
    public let words: [VocabWord]

    public init(fileName: String, name: String, words: [VocabWord]) {
        self.fileName = fileName
        self.name = name
        self.words = words
    }
}
```

- [ ] **Step 8: Run tests, expect pass**

Run: `scripts/test.sh`
Expected: `Test run with 2 tests ... passed`.

- [ ] **Step 9: Commit**

```bash
git add -A && git commit -m "feat: scaffold package, test runner and vocab models"
```

---

### Task 2: VocabLoader

**Files:**
- Create: `Sources/KotobaCore/VocabLoader.swift`, `Tests/KotobaCoreTests/VocabLoaderTests.swift`

**Interfaces:**
- Consumes: `VocabWord`, `VocabSet`, `makeTempDir()`.
- Produces: `LoadError(fileName:reason:)`, `LoadResult(sets:errors:)`, `VocabLoader.load(folder: URL) -> LoadResult`, `VocabLoader.parse(data: Data, fileName: String) -> Result<VocabSet, LoadError>`, `VocabLoader.fingerprint(folder: URL) -> String`.

- [ ] **Step 1: Write failing tests** `Tests/KotobaCoreTests/VocabLoaderTests.swift`

```swift
import Foundation
import Testing
@testable import KotobaCore

private func parse(_ json: String, file: String = "a.json") -> Result<VocabSet, LoadError> {
    VocabLoader.parse(data: Data(json.utf8), fileName: file)
}

@Test func parsesValidSet() throws {
    let r = parse("""
    {"name":"N3","words":[
      {"word":"勉強","reading":"べんきょう","meaning":"học tập",
       "example":"毎日勉強します。","exampleMeaning":"Học mỗi ngày."},
      {"word":"約束","meaning":"lời hứa"}]}
    """)
    let set = try r.get()
    #expect(set.name == "N3")
    #expect(set.fileName == "a.json")
    #expect(set.words.count == 2)
    #expect(set.words[0].example == "毎日勉強します。")
    #expect(set.words[1].reading == nil)
}

@Test func missingNameFallsBackToFileName() throws {
    let set = try parse(#"{"words":[{"word":"水","meaning":"nước"}]}"#, file: "n5-bai1.json").get()
    #expect(set.name == "n5-bai1")
}

@Test func skipsInvalidWordsAndBlanksOptionalFields() throws {
    let set = try parse("""
    {"words":[
      {"word":"水","meaning":"nước","reading":"  ","example":""},
      {"word":"","meaning":"x"},
      {"meaning":"no word"},
      {"word":"no meaning"},
      {"word":123,"meaning":"wrong type"},
      "not an object"]}
    """).get()
    #expect(set.words == [VocabWord(word: "水", meaning: "nước")])
}

@Test func malformedJSONReportsError() {
    guard case .failure(let e) = parse("{ not json") else { Issue.record("expected failure"); return }
    #expect(e.fileName == "a.json")
    #expect(e.reason.hasPrefix("JSON không hợp lệ"))
}

@Test func missingWordsKeyReportsError() {
    guard case .failure(let e) = parse(#"{"name":"x"}"#) else { Issue.record("expected failure"); return }
    #expect(e.reason == "thiếu trường 'words'")
}

@Test func noValidWordsReportsError() {
    guard case .failure(let e) = parse(#"{"words":[{"word":"x"}]}"#) else { Issue.record("expected failure"); return }
    #expect(e.reason == "không có từ hợp lệ")
}

@Test func loadsFolderSortedAndCollectsErrors() throws {
    let dir = makeTempDir()
    try #"{"words":[{"word":"b","meaning":"b"}]}"#.write(to: dir.appendingPathComponent("b.json"), atomically: true, encoding: .utf8)
    try #"{"words":[{"word":"a","meaning":"a"}]}"#.write(to: dir.appendingPathComponent("a.json"), atomically: true, encoding: .utf8)
    try "{oops".write(to: dir.appendingPathComponent("broken.json"), atomically: true, encoding: .utf8)
    try "ignore me".write(to: dir.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)

    let result = VocabLoader.load(folder: dir)
    #expect(result.sets.map(\.fileName) == ["a.json", "b.json"])
    #expect(result.errors.map(\.fileName) == ["broken.json"])
}

@Test func missingFolderLoadsNothing() {
    let result = VocabLoader.load(folder: URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString)"))
    #expect(result.sets.isEmpty && result.errors.isEmpty)
}

@Test func fingerprintChangesWhenFileChanges() throws {
    let dir = makeTempDir()
    let file = dir.appendingPathComponent("a.json")
    try "{}".write(to: file, atomically: true, encoding: .utf8)
    let before = VocabLoader.fingerprint(folder: dir)
    #expect(before == VocabLoader.fingerprint(folder: dir))
    try "{\"words\":[]}".write(to: file, atomically: true, encoding: .utf8)
    #expect(before != VocabLoader.fingerprint(folder: dir))
}
```

- [ ] **Step 2: Run, expect failure**

Run: `scripts/test.sh`
Expected: FAIL — `cannot find 'VocabLoader' in scope`.

- [ ] **Step 3: Implement `Sources/KotobaCore/VocabLoader.swift`**

```swift
import Foundation

public struct LoadError: Equatable, Sendable {
    public let fileName: String
    public let reason: String
    public init(fileName: String, reason: String) {
        self.fileName = fileName
        self.reason = reason
    }
}

public struct LoadResult: Equatable, Sendable {
    public var sets: [VocabSet]
    public var errors: [LoadError]
    public init(sets: [VocabSet] = [], errors: [LoadError] = []) {
        self.sets = sets
        self.errors = errors
    }
}

public enum VocabLoader {
    public static func load(folder: URL) -> LoadResult {
        var result = LoadResult()
        for url in jsonFiles(in: folder) {
            let name = url.lastPathComponent
            guard let data = try? Data(contentsOf: url) else {
                result.errors.append(LoadError(fileName: name, reason: "không đọc được file"))
                continue
            }
            switch parse(data: data, fileName: name) {
            case .success(let set): result.sets.append(set)
            case .failure(let error): result.errors.append(error)
            }
        }
        return result
    }

    public static func parse(data: Data, fileName: String) -> Result<VocabSet, LoadError> {
        let raw: RawSet
        do {
            raw = try JSONDecoder().decode(RawSet.self, from: data)
        } catch {
            return .failure(LoadError(fileName: fileName, reason: describe(error)))
        }
        let words = raw.words.compactMap(\.value).compactMap(makeWord)
        guard !words.isEmpty else {
            return .failure(LoadError(fileName: fileName, reason: "không có từ hợp lệ"))
        }
        let baseName = (fileName as NSString).deletingPathExtension
        return .success(VocabSet(fileName: fileName, name: clean(raw.name) ?? baseName, words: words))
    }

    /// Cheap change detector: names, sizes and modification dates of the JSON files.
    public static func fingerprint(folder: URL) -> String {
        jsonFiles(in: folder).map { url in
            let v = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let size = v?.fileSize ?? -1
            let mtime = v?.contentModificationDate?.timeIntervalSince1970 ?? 0
            return "\(url.lastPathComponent):\(size):\(mtime)"
        }.joined(separator: "|")
    }

    static func jsonFiles(in folder: URL) -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles])) ?? []
        return urls
            .filter { $0.pathExtension.lowercased() == "json" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    static func describe(_ error: Error) -> String {
        guard let error = error as? DecodingError else { return error.localizedDescription }
        switch error {
        case .dataCorrupted(let ctx):
            if let underlying = ctx.underlyingError as NSError?,
               let detail = underlying.userInfo[NSDebugDescriptionErrorKey] as? String {
                return "JSON không hợp lệ (\(detail))"
            }
            return "JSON không hợp lệ"
        case .keyNotFound(let key, _):
            return "thiếu trường '\(key.stringValue)'"
        case .typeMismatch(_, let ctx), .valueNotFound(_, let ctx):
            let path = ctx.codingPath.map(\.stringValue).joined(separator: ".")
            return "sai kiểu dữ liệu" + (path.isEmpty ? "" : " tại '\(path)'")
        @unknown default:
            return "lỗi không xác định"
        }
    }

    private static func makeWord(_ raw: RawWord) -> VocabWord? {
        guard let word = clean(raw.word), let meaning = clean(raw.meaning) else { return nil }
        return VocabWord(word: word, reading: clean(raw.reading), meaning: meaning,
                         example: clean(raw.example), exampleMeaning: clean(raw.exampleMeaning))
    }

    private static func clean(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }
}

// MARK: - Lenient decoding

private struct RawSet: Decodable {
    let name: String?
    let words: [Lossy<RawWord>]

    enum CodingKeys: String, CodingKey { case name, words }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try? c.decode(String.self, forKey: .name)
        words = try c.decode([Lossy<RawWord>].self, forKey: .words)
    }
}

private struct RawWord: Decodable {
    let word, reading, meaning, example, exampleMeaning: String?

    enum CodingKeys: String, CodingKey { case word, reading, meaning, example, exampleMeaning }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        word = try? c.decode(String.self, forKey: .word)
        reading = try? c.decode(String.self, forKey: .reading)
        meaning = try? c.decode(String.self, forKey: .meaning)
        example = try? c.decode(String.self, forKey: .example)
        exampleMeaning = try? c.decode(String.self, forKey: .exampleMeaning)
    }
}

/// Decodes to nil instead of failing the whole array.
private struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}
```

- [ ] **Step 4: Run, expect pass**

Run: `scripts/test.sh`
Expected: all tests pass (11).

- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "feat: add VocabLoader with lenient JSON parsing"
```

---

### Task 3: VocabRotator — navigation and ordering

**Files:**
- Create: `Sources/KotobaCore/VocabRotator.swift`, `Tests/KotobaCoreTests/VocabRotatorTests.swift`

**Interfaces:**
- Consumes: `VocabSet`, `VocabWord`, `SeededRNG`, `makeSet`.
- Produces (used by Task 4 and AppModel):
  - `enum OrderMode: String, Codable, Sendable, CaseIterable { case random, sequential }`
  - `final class VocabRotator`:
    `init(set: VocabSet, known: Set<String> = [], order: OrderMode = .random, hideKnown: Bool = true, interval: TimeInterval = 60, startIndex: Int? = nil, rng: any RandomNumberGenerator = SystemRandomNumberGenerator())`
    read-only: `set`, `known`, `order`, `hideKnown`, `interval`, `currentIndex: Int?`, `current: VocabWord?`, `isAllKnown: Bool`, `currentIsKnown: Bool`, `knownCount: Int`
    methods: `next(now:)`, `prev(now:)`, `setOrder(_:)`, `replaceSet(_:now:)`

- [ ] **Step 1: Write failing tests** `Tests/KotobaCoreTests/VocabRotatorTests.swift`

```swift
import Foundation
import Testing
@testable import KotobaCore

let t0 = Date(timeIntervalSince1970: 1_000_000)

private func seq(_ n: Int, known: Set<String> = [], start: Int? = nil) -> VocabRotator {
    VocabRotator(set: makeSet(n), known: known, order: .sequential, startIndex: start)
}

@Test func sequentialStartsAtFirstAndWraps() {
    let r = seq(3)
    var seen = [r.current?.word]
    for _ in 0..<3 { r.next(now: t0); seen.append(r.current?.word) }
    #expect(seen == ["w0", "w1", "w2", "w0"])
}

@Test func sequentialHonoursStartIndex() {
    #expect(seq(3, start: 2).current?.word == "w2")
}

@Test func prevWalksBackAndNextReplaysForward() {
    let r = seq(4)
    r.next(now: t0); r.next(now: t0)              // w2
    r.prev(now: t0); #expect(r.current?.word == "w1")
    r.prev(now: t0); #expect(r.current?.word == "w0")
    r.prev(now: t0); #expect(r.current?.word == "w0") // no history left
    r.next(now: t0); #expect(r.current?.word == "w1")
    r.next(now: t0); #expect(r.current?.word == "w2")
    r.next(now: t0); #expect(r.current?.word == "w3")
}

@Test func randomCycleCoversEveryWordOnce() {
    let r = VocabRotator(set: makeSet(6), order: .random, rng: SeededRNG(seed: 42))
    for _ in 0..<5 {
        var cycle: Set<String> = [r.current!.word]
        for _ in 0..<5 { r.next(now: t0); cycle.insert(r.current!.word) }
        #expect(cycle.count == 6)
        r.next(now: t0)
    }
}

@Test func randomNeverRepeatsBackToBack() {
    for seed in UInt64(0)..<20 {
        let r = VocabRotator(set: makeSet(4), order: .random, rng: SeededRNG(seed: seed))
        var previous = r.current!.word
        for _ in 0..<40 {
            r.next(now: t0)
            #expect(r.current!.word != previous)
            previous = r.current!.word
        }
    }
}

@Test func randomHonoursStartIndex() {
    let r = VocabRotator(set: makeSet(6), order: .random, startIndex: 4, rng: SeededRNG(seed: 1))
    #expect(r.currentIndex == 4)
}

@Test func setOrderKeepsCurrentWord() {
    let r = seq(5)
    r.next(now: t0); r.next(now: t0)
    r.setOrder(.random)
    #expect(r.current?.word == "w2")
    r.setOrder(.sequential)
    #expect(r.current?.word == "w2")
    r.next(now: t0)
    #expect(r.current?.word == "w3")
}

@Test func replaceSetKeepsCurrentWordWhenPresent() {
    let r = seq(3)
    r.next(now: t0) // w1
    let reordered = VocabSet(fileName: "t.json", name: "T", words: [
        VocabWord(word: "w9", meaning: "m9"), VocabWord(word: "w1", meaning: "m1"), VocabWord(word: "w0", meaning: "m0"),
    ])
    r.replaceSet(reordered, now: t0)
    #expect(r.current?.word == "w1")
    #expect(r.currentIndex == 1)

    let without = VocabSet(fileName: "t.json", name: "T", words: [VocabWord(word: "w7", meaning: "m7")])
    r.replaceSet(without, now: t0)
    #expect(r.current?.word == "w7")
}
```

- [ ] **Step 2: Run, expect failure**

Run: `scripts/test.sh`
Expected: FAIL — `cannot find 'VocabRotator' in scope`.

- [ ] **Step 3: Implement `Sources/KotobaCore/VocabRotator.swift`** (full file, including the known-word and timer members that Task 4 tests)

```swift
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

    public var current: VocabWord? { currentIndex.map { set.words[$0] } }
    public var isAllKnown: Bool { currentIndex == nil }
    public var currentIsKnown: Bool { current.map { known.contains($0.id) } ?? false }
    public var knownCount: Int { set.words.filter { known.contains($0.id) }.count }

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

    private var hasEligible: Bool { set.words.indices.contains(where: isEligible) }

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
```

- [ ] **Step 4: Run, expect pass**

Run: `scripts/test.sh`
Expected: all tests pass.

- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "feat: add VocabRotator navigation, shuffle-bag and ordering"
```

---

### Task 4: VocabRotator — known words and countdown

**Files:**
- Modify: `Tests/KotobaCoreTests/VocabRotatorTests.swift` (append)
- Implementation already present from Task 3; fix it if any test fails.

**Interfaces:**
- Produces: `toggleKnown() -> Bool`, `setHideKnown(_:)`, `resetKnown()`, `start(now:)`, `pause(now:)`, `resume(now:)`, `remaining(now:) -> TimeInterval`, `tick(now:) -> Bool`, `setInterval(_:now:)`, `isPaused`.

- [ ] **Step 1: Append tests**

```swift
@Test func hideKnownSkipsKnownWords() {
    let r = seq(3, known: ["w1|"])
    var seen = [r.current?.word]
    for _ in 0..<2 { r.next(now: t0); seen.append(r.current?.word) }
    #expect(seen == ["w0", "w2", "w0"])
}

@Test func showsKnownWordsWhenHideKnownOff() {
    let r = VocabRotator(set: makeSet(2), known: ["w0|", "w1|"], order: .sequential, hideKnown: false)
    #expect(r.current?.word == "w0")
    #expect(r.currentIsKnown)
}

@Test func markingKnownDoesNotJumpButIsSkippedLater() {
    let r = seq(3)
    #expect(r.toggleKnown() == true)
    #expect(r.current?.word == "w0")
    #expect(r.currentIsKnown)
    var seen: [String?] = []
    for _ in 0..<3 { r.next(now: t0); seen.append(r.current?.word) }
    #expect(seen == ["w1", "w2", "w1"])
    #expect(r.knownCount == 1)
}

@Test func unmarkingKnownRestoresWord() {
    let r = seq(2)
    r.toggleKnown()
    #expect(r.toggleKnown() == false)
    #expect(r.knownCount == 0)
}

@Test func markingLastEligibleWordMeansAllKnown() {
    let r = seq(2)
    r.toggleKnown()       // w0
    r.next(now: t0)       // w1
    r.toggleKnown()
    #expect(r.isAllKnown)
    #expect(r.current == nil)
    r.next(now: t0)
    #expect(r.isAllKnown)

    r.setHideKnown(false)
    #expect(r.current != nil)
}

@Test func resetKnownBringsWordsBack() {
    let r = seq(1)
    r.toggleKnown()
    #expect(r.isAllKnown)
    r.resetKnown()
    #expect(r.current?.word == "w0")
    #expect(r.knownCount == 0)
}

@Test func countdownAdvancesWhenElapsed() {
    let r = seq(3)
    r.start(now: t0)
    #expect(r.remaining(now: t0.addingTimeInterval(10)) == 50)
    #expect(r.tick(now: t0.addingTimeInterval(59)) == false)
    #expect(r.tick(now: t0.addingTimeInterval(60)) == true)
    #expect(r.current?.word == "w1")
    #expect(r.remaining(now: t0.addingTimeInterval(70)) == 50)
}

@Test func manualNextResetsCountdown() {
    let r = seq(3)
    r.start(now: t0)
    r.next(now: t0.addingTimeInterval(30))
    #expect(r.remaining(now: t0.addingTimeInterval(30)) == 60)
}

@Test func pauseFreezesCountdown() {
    let r = seq(3)
    r.start(now: t0)
    r.pause(now: t0.addingTimeInterval(20))
    #expect(r.isPaused)
    #expect(r.remaining(now: t0.addingTimeInterval(500)) == 40)
    #expect(r.tick(now: t0.addingTimeInterval(500)) == false)
    r.resume(now: t0.addingTimeInterval(500))
    #expect(r.remaining(now: t0.addingTimeInterval(510)) == 30)
    #expect(r.tick(now: t0.addingTimeInterval(540)) == true)
}

@Test func setIntervalRestartsCountdown() {
    let r = seq(3)
    r.start(now: t0)
    r.setInterval(120, now: t0.addingTimeInterval(10))
    #expect(r.remaining(now: t0.addingTimeInterval(10)) == 120)
}
```

- [ ] **Step 2: Run tests**

Run: `scripts/test.sh`
Expected: all pass. If any fails, fix `VocabRotator.swift` (not the test) and re-run.

- [ ] **Step 3: Commit**

```bash
git add -A && git commit -m "test: cover rotator known-word handling and countdown"
```

---

### Task 5: ProgressStore

**Files:**
- Create: `Sources/KotobaCore/ProgressStore.swift`, `Tests/KotobaCoreTests/ProgressStoreTests.swift`

**Interfaces:**
- Produces: `ProgressStore(fileURL: URL, now: Date = Date())`, `selectedSet: String?` (get/set, persists), `known(for: String) -> Set<String>`, `setKnown(_: Set<String>, for: String)`, `position(for: String) -> Int?`, `setPosition(_: Int?, for: String)`, `reset(set: String)`, `save() throws`. Every mutator persists immediately.

- [ ] **Step 1: Write failing tests**

```swift
import Foundation
import Testing
@testable import KotobaCore

@Test func freshStoreIsEmpty() {
    let store = ProgressStore(fileURL: makeTempDir().appendingPathComponent("sub/progress.json"))
    #expect(store.selectedSet == nil)
    #expect(store.known(for: "a.json").isEmpty)
    #expect(store.position(for: "a.json") == nil)
}

@Test func roundTripsThroughDisk() {
    let url = makeTempDir().appendingPathComponent("sub/progress.json")
    let a = ProgressStore(fileURL: url)
    a.selectedSet = "a.json"
    a.setKnown(["x|", "y|y"], for: "a.json")
    a.setPosition(7, for: "a.json")

    let b = ProgressStore(fileURL: url)
    #expect(b.selectedSet == "a.json")
    #expect(b.known(for: "a.json") == ["x|", "y|y"])
    #expect(b.position(for: "a.json") == 7)
}

@Test func resetClearsKnownButKeepsPosition() {
    let url = makeTempDir().appendingPathComponent("progress.json")
    let s = ProgressStore(fileURL: url)
    s.setKnown(["x|"], for: "a.json")
    s.setPosition(3, for: "a.json")
    s.reset(set: "a.json")
    let reloaded = ProgressStore(fileURL: url)
    #expect(reloaded.known(for: "a.json").isEmpty)
    #expect(reloaded.position(for: "a.json") == 3)
}

@Test func corruptFileIsBackedUpAndIgnored() throws {
    let dir = makeTempDir()
    let url = dir.appendingPathComponent("progress.json")
    try "garbage".write(to: url, atomically: true, encoding: .utf8)
    let now = Date(timeIntervalSince1970: 1234)
    let store = ProgressStore(fileURL: url, now: now)
    #expect(store.selectedSet == nil)
    #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("progress.corrupt-1234.json").path))
    #expect(!FileManager.default.fileExists(atPath: url.path))
}
```

- [ ] **Step 2: Run, expect failure**

Run: `scripts/test.sh`
Expected: FAIL — `cannot find 'ProgressStore' in scope`.

- [ ] **Step 3: Implement `Sources/KotobaCore/ProgressStore.swift`**

```swift
import Foundation

public struct SetProgress: Codable, Equatable, Sendable {
    public var known: [String]
    public var position: Int?
    public init(known: [String] = [], position: Int? = nil) {
        self.known = known
        self.position = position
    }
}

public struct ProgressData: Codable, Equatable, Sendable {
    public var sets: [String: SetProgress]
    public var selectedSet: String?
    public init(sets: [String: SetProgress] = [:], selectedSet: String? = nil) {
        self.sets = sets
        self.selectedSet = selectedSet
    }
}

/// Known words + position per set, persisted as JSON. Every mutation saves immediately.
public final class ProgressStore {
    public let fileURL: URL
    public private(set) var data: ProgressData

    public init(fileURL: URL, now: Date = Date()) {
        self.fileURL = fileURL
        guard let raw = try? Data(contentsOf: fileURL) else {
            data = ProgressData()
            return
        }
        if let decoded = try? JSONDecoder().decode(ProgressData.self, from: raw) {
            data = decoded
        } else {
            let backup = fileURL.deletingLastPathComponent()
                .appendingPathComponent("progress.corrupt-\(Int(now.timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            data = ProgressData()
        }
    }

    public var selectedSet: String? {
        get { data.selectedSet }
        set { data.selectedSet = newValue; persist() }
    }

    public func known(for set: String) -> Set<String> { Set(data.sets[set]?.known ?? []) }

    public func setKnown(_ ids: Set<String>, for set: String) {
        data.sets[set, default: SetProgress()].known = ids.sorted()
        persist()
    }

    public func position(for set: String) -> Int? { data.sets[set]?.position }

    public func setPosition(_ position: Int?, for set: String) {
        data.sets[set, default: SetProgress()].position = position
        persist()
    }

    public func reset(set: String) {
        data.sets[set]?.known = []
        persist()
    }

    public func save() throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(data).write(to: fileURL, options: .atomic)
    }

    private func persist() { try? save() }
}
```

- [ ] **Step 4: Run, expect pass**

Run: `scripts/test.sh`
Expected: all pass.

- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "feat: add ProgressStore with corrupt-file recovery"
```

---

### Task 6: Pet sprites, animator and brain

**Files:**
- Create: `Sources/KotobaCore/PetSprites.swift`, `Sources/KotobaCore/PetAnimator.swift`, `Sources/KotobaCore/PetBrain.swift`, `Tests/KotobaCoreTests/PetSpritesTests.swift`, `Tests/KotobaCoreTests/PetBrainTests.swift`

**Interfaces:**
- Produces:
  - `enum PetFrame: CaseIterable, Sendable { case idle, blink, talk, tailFlick }`
  - `PetSprites.size == 32`, `PetSprites.palette: [Character: UInt32]` (RGB hex), `PetSprites.frames: [PetFrame: [[Character]]]` (`"."` = transparent)
  - `enum PetState: Equatable, Sendable { case idle, excited, talking, happy, poked(String), sleepy, celebrate }`
  - `PetBrain(now: Date, pick: @escaping (Int) -> Int = { Int.random(in: 0..<$0) })` with `state`, `stateSince: Date`, `wordChanged(now:)`, `speakingStarted(now:)`, `speakingEnded(now:)`, `markedKnown(now:)`, `poked(now:)`, `userInteracted(now:)`, `setCelebrating(_:now:)`, `tick(now:)`; statics `sleepAfter = 600`, `phrases`
  - `PetAnimator.frame(for: PetState, t: TimeInterval) -> PetFrame`, `PetAnimator.hopOffset(for: PetState, elapsed: TimeInterval, t: TimeInterval) -> Double` (negative = up, points), `PetAnimator.breathScale(for: PetState, t: TimeInterval) -> Double`

- [ ] **Step 1: Write failing tests**

`Tests/KotobaCoreTests/PetSpritesTests.swift`:

```swift
import Testing
@testable import KotobaCore

@Test func everyFrameIs32x32WithKnownColors() {
    for frame in PetFrame.allCases {
        let grid = PetSprites.frames[frame]!
        #expect(grid.count == 32)
        for row in grid {
            #expect(row.count == 32)
            for ch in row { #expect(ch == "." || PetSprites.palette[ch] != nil, "bad char \(ch)") }
        }
    }
}

@Test func framesDifferFromIdle() {
    let idle = PetSprites.frames[.idle]!
    for frame in [PetFrame.blink, .talk, .tailFlick] {
        #expect(PetSprites.frames[frame]! != idle)
    }
}

@Test func animatorPicksFrames() {
    #expect(PetAnimator.frame(for: .idle, t: 1.0) == .idle)
    #expect(PetAnimator.frame(for: .idle, t: 4.05) == .blink)
    #expect(PetAnimator.frame(for: .idle, t: 5.4) == .tailFlick)
    #expect(PetAnimator.frame(for: .talking, t: 0.0) == .talk)
    #expect(PetAnimator.frame(for: .talking, t: 0.16) == .idle)
    #expect(PetAnimator.frame(for: .sleepy, t: 1.0) == .blink)
}

@Test func excitedHopRisesAndLands() {
    #expect(PetAnimator.hopOffset(for: .excited, elapsed: 0, t: 0) == 0)
    #expect(abs(PetAnimator.hopOffset(for: .excited, elapsed: 0.3, t: 0) + 8) < 0.001)
    #expect(PetAnimator.hopOffset(for: .excited, elapsed: 0.7, t: 0) == 0)
    #expect(PetAnimator.hopOffset(for: .idle, elapsed: 0.3, t: 0) == 0)
}
```

`Tests/KotobaCoreTests/PetBrainTests.swift`:

```swift
import Foundation
import Testing
@testable import KotobaCore

private let base = Date(timeIntervalSince1970: 5_000)
private func at(_ s: TimeInterval) -> Date { base.addingTimeInterval(s) }

@Test func startsIdle() {
    #expect(PetBrain(now: base).state == .idle)
}

@Test func wordChangeHopsThenReturnsToIdle() {
    let b = PetBrain(now: base)
    b.wordChanged(now: at(1))
    #expect(b.state == .excited)
    #expect(b.stateSince == at(1))
    b.tick(now: at(1.7))
    #expect(b.state == .idle)
}

@Test func fallsAsleepAfterTenMinutesWithoutInteraction() {
    let b = PetBrain(now: base)
    b.tick(now: at(599))
    #expect(b.state == .idle)
    b.tick(now: at(600))
    #expect(b.state == .sleepy)
}

@Test func autoRotationDoesNotWakeButInteractionDoes() {
    let b = PetBrain(now: base)
    b.tick(now: at(700))
    b.wordChanged(now: at(701))
    #expect(b.state == .sleepy)
    b.userInteracted(now: at(702))
    #expect(b.state == .idle)
}

@Test func pokeShowsPhraseForTwoSeconds() {
    let b = PetBrain(now: base, pick: { _ in 1 })
    b.poked(now: at(1))
    #expect(b.state == .poked("すごい！"))
    b.tick(now: at(3.1))
    #expect(b.state == .idle)
}

@Test func markedKnownIsHappy() {
    let b = PetBrain(now: base)
    b.markedKnown(now: at(1))
    #expect(b.state == .happy)
    b.tick(now: at(2.3))
    #expect(b.state == .idle)
}

@Test func talkingWhileSpeaking() {
    let b = PetBrain(now: base)
    b.speakingStarted(now: at(1))
    #expect(b.state == .talking)
    b.speakingEnded(now: at(2))
    #expect(b.state == .idle)
}

@Test func celebrateOverridesExceptPoke() {
    let b = PetBrain(now: base, pick: { _ in 0 })
    b.setCelebrating(true, now: at(1))
    #expect(b.state == .celebrate)
    b.wordChanged(now: at(2))
    #expect(b.state == .celebrate)
    b.poked(now: at(3))
    #expect(b.state == .poked("がんばって！"))
    b.tick(now: at(5.1))
    #expect(b.state == .celebrate)
    b.setCelebrating(false, now: at(6))
    #expect(b.state == .idle)
}
```

- [ ] **Step 2: Run, expect failure**

Run: `scripts/test.sh`
Expected: FAIL — `cannot find 'PetFrame' in scope`.

- [ ] **Step 3: Implement `Sources/KotobaCore/PetSprites.swift`**

The cat is drawn as a 16-column left half that is mirrored, then patched per frame. In a patch, `.` means "leave unchanged".

```swift
import Foundation

public enum PetFrame: CaseIterable, Sendable {
    case idle, blink, talk, tailFlick
}

public enum PetSprites {
    public static let size = 32

    /// k outline · c cream · s shade · p pink · r/R scarf · e eye · w highlight
    public static let palette: [Character: UInt32] = [
        "k": 0x3B2A20, "c": 0xF6E7C8, "s": 0xE2CBA4, "p": 0xF2A7B4,
        "r": 0xD94A4A, "R": 0xA83232, "e": 0x1E1E1E, "w": 0xFFFFFF,
    ]

    public static let frames: [PetFrame: [[Character]]] =
        Dictionary(uniqueKeysWithValues: PetFrame.allCases.map { ($0, build($0)) })

    private static let leftHalf: [String] = [
        "................", // 0
        "................", // 1
        "................", // 2
        "......kk........", // 3  ear tip
        ".....kpck.......", // 4
        ".....kppck......", // 5
        ".....kpppckkkkkk", // 6  head top
        "....kcpccccccccc", // 7
        "....kccccccccccc", // 8
        "...kcccccccccccc", // 9
        "...kcccccccccccc", // 10
        "...kccccewcccccc", // 11 eye
        "...kcccceecccccc", // 12
        "...kcccceecccccc", // 13
        "...kcppcccccckck", // 14 cheek + mouth
        "...kcppccccccccc", // 15
        "....kccccccccccc", // 16
        ".....krrrrrrrrrr", // 17 scarf
        ".....kRRRRRRRRRR", // 18
        ".....kcccccccccc", // 19 body
        "....kccccccccccc", // 20
        "....kscccccccccc", // 21
        "....kscccccccccc", // 22
        "....kscccccccccc", // 23
        "....kscccccccccc", // 24
        "....kscccccccccc", // 25
        "....kscccccccccc", // 26
        "....kkcccckccccc", // 27 paws
        ".....kkkkkkkkkkk", // 28
        "................", // 29
        "................", // 30
        "................", // 31
    ]

    private struct Patch {
        let x: Int
        let y: Int
        let rows: [String]
    }

    private static let scarfTail = Patch(x: 9, y: 19, rows: ["rR", "rR", "RR"])
    private static let tailRest = Patch(x: 28, y: 18, rows: [
        "..kk", ".kck", "kcsk", "kcsk", "kcsk", "kcsk", "kcsk", "kcsk", "kssk", ".kk.",
    ])
    private static let tailFlick = Patch(x: 28, y: 16, rows: [
        ".kk.", "kcck", "kcsk", "kcsk", "kcsk", "kcsk", "kcsk", "kcsk", "kcsk", "kcsk", "kssk", ".kk.",
    ])
    private static let eyeClosedLeft = Patch(x: 8, y: 11, rows: ["cc", "kk", "cc"])
    private static let eyeClosedRight = Patch(x: 22, y: 11, rows: ["cc", "kk", "cc"])
    private static let mouthOpen = Patch(x: 14, y: 14, rows: ["kkkk", "kppk", ".kk."])

    private static func build(_ frame: PetFrame) -> [[Character]] {
        var grid = leftHalf.map { row -> [Character] in
            let left = Array(row)
            return left + left.reversed()
        }
        var patches = [scarfTail]
        switch frame {
        case .idle: patches.append(tailRest)
        case .blink: patches += [tailRest, eyeClosedLeft, eyeClosedRight]
        case .talk: patches += [tailRest, mouthOpen]
        case .tailFlick: patches.append(tailFlick)
        }
        for patch in patches { apply(patch, to: &grid) }
        return grid
    }

    private static func apply(_ patch: Patch, to grid: inout [[Character]]) {
        for (dy, row) in patch.rows.enumerated() {
            for (dx, ch) in row.enumerated() where ch != "." {
                let x = patch.x + dx, y = patch.y + dy
                guard y < grid.count, x < grid[y].count else { continue }
                grid[y][x] = ch
            }
        }
    }
}
```

- [ ] **Step 4: Implement `Sources/KotobaCore/PetBrain.swift`**

```swift
import Foundation

public enum PetState: Equatable, Sendable {
    case idle, excited, talking, happy, poked(String), sleepy, celebrate
}

/// Decides the pet's mood from app events. Time is passed in for testability.
public final class PetBrain {
    public static let sleepAfter: TimeInterval = 600
    public static let phrases = ["がんばって！", "すごい！", "もう一回？", "にゃ〜"]

    public private(set) var state: PetState = .idle
    public private(set) var stateSince: Date

    private var transient: (state: PetState, until: Date)?
    private var talking = false
    private var celebrating = false
    private var lastInteraction: Date
    private let pick: (Int) -> Int

    public init(now: Date, pick: @escaping (Int) -> Int = { Int.random(in: 0..<$0) }) {
        lastInteraction = now
        stateSince = now
        self.pick = pick
    }

    /// Auto or manual word change. Does not count as interaction (won't wake a sleeping pet).
    public func wordChanged(now: Date) {
        if !isSleeping(now) { transient = (.excited, now.addingTimeInterval(0.6)) }
        recompute(now)
    }

    public func speakingStarted(now: Date) { talking = true; recompute(now) }
    public func speakingEnded(now: Date) { talking = false; recompute(now) }

    public func markedKnown(now: Date) {
        lastInteraction = now
        transient = (.happy, now.addingTimeInterval(1.2))
        recompute(now)
    }

    public func poked(now: Date) {
        lastInteraction = now
        let phrase = Self.phrases[pick(Self.phrases.count)]
        transient = (.poked(phrase), now.addingTimeInterval(2))
        recompute(now)
    }

    public func userInteracted(now: Date) {
        lastInteraction = now
        recompute(now)
    }

    public func setCelebrating(_ on: Bool, now: Date) {
        celebrating = on
        recompute(now)
    }

    public func tick(now: Date) { recompute(now) }

    private func isSleeping(_ now: Date) -> Bool {
        now.timeIntervalSince(lastInteraction) >= Self.sleepAfter
    }

    private func recompute(_ now: Date) {
        if let t = transient, now >= t.until { transient = nil }
        let next: PetState
        if let t = transient, case .poked = t.state {
            next = t.state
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
}
```

- [ ] **Step 5: Implement `Sources/KotobaCore/PetAnimator.swift`**

```swift
import Foundation

/// Pure animation math. `t` = absolute time (seconds), `elapsed` = time since state began.
public enum PetAnimator {
    public static func frame(for state: PetState, t: TimeInterval) -> PetFrame {
        switch state {
        case .idle:
            if t.truncatingRemainder(dividingBy: 4.0) < 0.15 { return .blink }
            if t.truncatingRemainder(dividingBy: 5.3) < 0.5 { return .tailFlick }
            return .idle
        case .excited, .happy, .poked:
            return .talk
        case .talking:
            return Int(t / 0.15) % 2 == 0 ? .talk : .idle
        case .sleepy:
            return .blink
        case .celebrate:
            return Int(t / 0.3) % 2 == 0 ? .talk : .tailFlick
        }
    }

    public static func hopOffset(for state: PetState, elapsed: TimeInterval, t: TimeInterval) -> Double {
        switch state {
        case .excited:
            return hop(elapsed, duration: 0.6, height: 8)
        case .happy:
            return elapsed < 1.2 ? hop(elapsed.truncatingRemainder(dividingBy: 0.6), duration: 0.6, height: 8) : 0
        case .poked:
            return hop(elapsed, duration: 0.4, height: 10)
        case .celebrate:
            return hop(t.truncatingRemainder(dividingBy: 0.5), duration: 0.5, height: 6)
        default:
            return 0
        }
    }

    public static func breathScale(for state: PetState, t: TimeInterval) -> Double {
        let period = state == .sleepy ? 5.0 : 3.0
        return 1 + 0.025 * sin(2 * .pi * t / period)
    }

    static func hop(_ elapsed: TimeInterval, duration: Double, height: Double) -> Double {
        guard elapsed >= 0, elapsed < duration else { return 0 }
        return -sin(.pi * elapsed / duration) * height
    }
}
```

- [ ] **Step 6: Run, expect pass**

Run: `scripts/test.sh`
Expected: all pass.

- [ ] **Step 7: Commit**

```bash
git add -A && git commit -m "feat: add pixel cat sprites, animator and pet state machine"
```

---

### Task 7: App shell — floating panel with sprite preview

Goal: a runnable `.app` showing the floating panel (static text + idle pet) at bottom-right, draggable, no Dock icon.

**Files:**
- Create: `Resources/Info.plist`, `scripts/build-app.sh`, `Sources/KotobaPet/AppDelegate.swift`, `Sources/KotobaPet/AppSettings.swift`, `Sources/KotobaPet/UI/FloatingPanel.swift`, `Sources/KotobaPet/UI/HoverReader.swift`, `Sources/KotobaPet/UI/PixelSpriteView.swift`, `Sources/KotobaPet/UI/PetView.swift`
- Modify: `Sources/KotobaPet/main.swift`

**Interfaces:**
- Consumes: `PetSprites`, `PetAnimator`, `PetState`, `OrderMode`.
- Produces: `FloatingPanel(rootView:)` with `onMoved: ((CGPoint) -> Void)?` and `place(at: CGPoint?)`; `HoverReader(onChange:)`; `PixelSpriteView(grid:)`; `PetView(state:since:)`; `AppSettings` with `interval`, `order`, `hideKnown`, `autoSpeak`, `panelOrigin: CGPoint?`, `panelVisible`.

- [ ] **Step 1: `Resources/Info.plist`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>local.kotobapet</string>
    <key>CFBundleName</key><string>KotobaPet</string>
    <key>CFBundleDisplayName</key><string>KotobaPet</string>
    <key>CFBundleExecutable</key><string>KotobaPet</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
```

- [ ] **Step 2: `scripts/build-app.sh`** and `chmod +x scripts/build-app.sh`

```bash
#!/usr/bin/env bash
# Builds a release binary and wraps it into build/KotobaPet.app (ad-hoc signed).
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product KotobaPet
BIN="$(swift build -c release --show-bin-path)/KotobaPet"
APP=build/KotobaPet.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/KotobaPet"
cp Resources/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP" >/dev/null
echo "Built $APP"
```

- [ ] **Step 3: `Sources/KotobaPet/AppSettings.swift`**

```swift
import Foundation
import KotobaCore

/// User preferences in UserDefaults. Defaults follow the spec.
final class AppSettings {
    private let defaults = UserDefaults.standard

    var interval: TimeInterval {
        get { let v = defaults.double(forKey: "interval"); return v > 0 ? v : 60 }
        set { defaults.set(newValue, forKey: "interval") }
    }

    var order: OrderMode {
        get { OrderMode(rawValue: defaults.string(forKey: "order") ?? "") ?? .random }
        set { defaults.set(newValue.rawValue, forKey: "order") }
    }

    var hideKnown: Bool {
        get { defaults.object(forKey: "hideKnown") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "hideKnown") }
    }

    var autoSpeak: Bool {
        get { defaults.bool(forKey: "autoSpeak") }
        set { defaults.set(newValue, forKey: "autoSpeak") }
    }

    var panelVisible: Bool {
        get { defaults.object(forKey: "panelVisible") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "panelVisible") }
    }

    var panelOrigin: CGPoint? {
        get {
            guard let a = defaults.array(forKey: "panelOrigin") as? [Double], a.count == 2 else { return nil }
            return CGPoint(x: a[0], y: a[1])
        }
        set {
            if let p = newValue {
                defaults.set([Double(p.x), Double(p.y)], forKey: "panelOrigin")
            } else {
                defaults.removeObject(forKey: "panelOrigin")
            }
        }
    }
}
```

- [ ] **Step 4: `Sources/KotobaPet/UI/FloatingPanel.swift`**

```swift
import AppKit
import SwiftUI

/// Borderless, non-activating, always-on-top panel on every Space (incl. full-screen apps).
final class FloatingPanel: NSPanel {
    var onMoved: ((CGPoint) -> Void)?

    init<Content: View>(rootView: Content) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 340, height: 130),
                   styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
        contentView = DraggableHostingView(rootView: rootView)
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: self,
                                               queue: .main) { [weak self] _ in
            guard let self else { return }
            self.onMoved?(self.frame.origin)
        }
    }

    override var canBecomeKey: Bool { true }

    /// Restores a saved origin if it is on a connected screen; otherwise bottom-right of main screen.
    func place(at saved: CGPoint?) {
        contentView?.layoutSubtreeIfNeeded()
        if let saved, NSScreen.screens.contains(where: { $0.frame.contains(saved) }) {
            setFrameOrigin(saved)
            return
        }
        guard let screen = NSScreen.main?.visibleFrame else { return }
        setFrameOrigin(NSPoint(x: screen.maxX - frame.width - 20, y: screen.minY + 20))
    }
}

/// Lets the user drag the panel from anywhere that is not a control.
final class DraggableHostingView<Content: View>: NSHostingView<Content> {
    override var mouseDownCanMoveWindow: Bool { true }
}
```

- [ ] **Step 5: `Sources/KotobaPet/UI/HoverReader.swift`**

```swift
import AppKit
import SwiftUI

/// Hover detection that works even when the panel is not the key window.
struct HoverReader: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> TrackingView {
        let view = TrackingView()
        view.onChange = onChange
        return view
    }

    func updateNSView(_ view: TrackingView, context: Context) { view.onChange = onChange }

    final class TrackingView: NSView {
        var onChange: ((Bool) -> Void)?

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero,
                                           options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                           owner: self))
        }

        override func mouseEntered(with event: NSEvent) { onChange?(true) }
        override func mouseExited(with event: NSEvent) { onChange?(false) }
        override func hitTest(_ point: NSPoint) -> NSView? { nil } // never swallow clicks
    }
}
```

- [ ] **Step 6: `Sources/KotobaPet/UI/PixelSpriteView.swift`**

```swift
import SwiftUI
import KotobaCore

struct PixelSpriteView: View {
    let grid: [[Character]]

    var body: some View {
        Canvas { ctx, size in
            guard let width = grid.first?.count, width > 0 else { return }
            let px = size.width / CGFloat(width)
            for (y, row) in grid.enumerated() {
                for (x, ch) in row.enumerated() {
                    guard let hex = PetSprites.palette[ch] else { continue }
                    let rect = CGRect(x: CGFloat(x) * px, y: CGFloat(y) * px, width: px + 0.01, height: px + 0.01)
                    ctx.fill(Path(rect), with: .color(Color(hex: hex)))
                }
            }
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
```

- [ ] **Step 7: `Sources/KotobaPet/UI/PetView.swift`**

```swift
import SwiftUI
import KotobaCore

struct PetView: View {
    let state: PetState
    let since: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0 / 12.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let elapsed = context.date.timeIntervalSince(since)
            ZStack {
                PixelSpriteView(grid: PetSprites.frames[PetAnimator.frame(for: state, t: t)]!)
                    .frame(width: 64, height: 64)
                    .scaleEffect(x: 1, y: PetAnimator.breathScale(for: state, t: t), anchor: .bottom)
                    .offset(y: PetAnimator.hopOffset(for: state, elapsed: elapsed, t: t))
                particles(t: t)
            }
            .frame(width: 64, height: 64)
        }
    }

    @ViewBuilder
    private func particles(t: Double) -> some View {
        switch state {
        case .talking:
            Particle(text: "♪", t: t, period: 1.0, x: 22)
        case .happy:
            Particle(text: "✨", t: t, period: 1.2, x: -20)
            Particle(text: "❤️", t: t + 0.5, period: 1.2, x: 22)
        case .sleepy:
            Particle(text: "z", t: t, period: 2.0, x: 20)
            Particle(text: "Z", t: t + 1.0, period: 2.0, x: 26)
        case .celebrate:
            Particle(text: "🎉", t: t, period: 1.5, x: 24)
        default:
            EmptyView()
        }
    }
}

private struct Particle: View {
    let text: String
    let t: Double
    let period: Double
    let x: CGFloat

    var body: some View {
        let p = t.truncatingRemainder(dividingBy: period) / period
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.secondary)
            .offset(x: x, y: -14 - 22 * p)
            .opacity(1 - p)
    }
}
```

- [ ] **Step 8: Temporary preview `Sources/KotobaPet/AppDelegate.swift`** (replaced in Task 8)

```swift
import AppKit
import SwiftUI
import KotobaCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: FloatingPanel!
    private let settings = AppSettings()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let preview = HStack(spacing: 12) {
            PetView(state: .idle, since: Date()).padding(.top, 16)
            VStack(alignment: .leading) {
                Text("勉強").font(.system(size: 30, weight: .bold))
                Text("べんきょう").foregroundStyle(.secondary)
                Text("học tập")
            }
            Spacer()
        }
        .padding(14)
        .frame(width: 340)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

        panel = FloatingPanel(rootView: preview)
        panel.place(at: settings.panelOrigin)
        panel.onMoved = { [weak self] origin in self?.settings.panelOrigin = origin }
        panel.orderFrontRegardless()
    }
}
```

- [ ] **Step 9: Replace `Sources/KotobaPet/main.swift`**

```swift
import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
```

- [ ] **Step 10: Build and run**

Run: `scripts/build-app.sh && open build/KotobaPet.app && sleep 2 && screencapture -x /private/tmp/kotoba-shot.png`
Expected: `Built build/KotobaPet.app`. Then read the screenshot and confirm a rounded translucent card at the bottom-right containing the cat sprite (cream body, red scarf) and the word 勉強. No Dock icon appears. Drag the card, quit (`pkill KotobaPet`), reopen: the position is kept.

- [ ] **Step 11: Run unit tests still pass, then commit**

```bash
scripts/test.sh
git add -A && git commit -m "feat: add floating panel shell with pixel pet preview"
```

---

### Task 8: AppModel, speech, sample data and live card

Goal: the panel shows real words from `~/Documents/KotobaPet/`, rotates on a timer, hover bar works (prev/next/speak/known), pet reacts, folder edits reload.

**Files:**
- Create: `Sources/KotobaPet/AppModel.swift`, `Sources/KotobaPet/SampleData.swift`, `Sources/KotobaPet/Speaker.swift`, `Sources/KotobaPet/FolderWatcher.swift`, `Sources/KotobaPet/UI/ContentView.swift`, `Sources/KotobaPet/UI/VocabCardView.swift`
- Modify: `Sources/KotobaPet/AppDelegate.swift` (full replace)

**Interfaces:**
- Consumes: everything in `KotobaCore`, `AppSettings`, `FloatingPanel`, `HoverReader`, `PetView`.
- Produces `AppModel` (used by Task 9 menu):
  - observed: `current`, `currentIsKnown`, `isAllKnown`, `hasSets`, `setName`, `positionText`, `remainingText`, `petState`, `petStateSince`, `wordChangeID`
  - plain: `folderURL`, `settings`, `sets: [VocabSet]`, `loadErrors: [LoadError]`, `selectedFileName: String?`, `speechAvailable: Bool`
  - methods: `start()`, `reload()`, `next()`, `prev()`, `speak()`, `toggleKnown()`, `pokePet()`, `userInteracted()`, `selectSet(_ fileName: String)`, `setInterval(_:)`, `setOrder(_:)`, `setHideKnown(_:)`, `setAutoSpeak(_:)`, `resetCurrentSet()`, `setPanelVisible(_:)`, `openFolder()`, `knownCount(for: VocabSet) -> Int`

- [ ] **Step 1: `Sources/KotobaPet/SampleData.swift`**

```swift
import Foundation

enum SampleData {
    /// On first launch (folder missing), create the folder with one sample set.
    static func installIfNeeded(at folder: URL) {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: folder.path) else { return }
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try? json.write(to: folder.appendingPathComponent("sample-n5.json"), atomically: true, encoding: .utf8)
    }

    static let json = """
    {
      "name": "Mẫu N5",
      "words": [
        { "word": "学校", "reading": "がっこう", "meaning": "trường học" },
        { "word": "先生", "reading": "せんせい", "meaning": "giáo viên" },
        { "word": "友達", "reading": "ともだち", "meaning": "bạn bè" },
        { "word": "食べる", "reading": "たべる", "meaning": "ăn",
          "example": "朝ごはんを食べます。", "exampleMeaning": "Tôi ăn sáng." },
        { "word": "飲む", "reading": "のむ", "meaning": "uống" },
        { "word": "水", "reading": "みず", "meaning": "nước" },
        { "word": "時間", "reading": "じかん", "meaning": "thời gian" },
        { "word": "天気", "reading": "てんき", "meaning": "thời tiết",
          "example": "今日はいい天気ですね。", "exampleMeaning": "Hôm nay trời đẹp nhỉ." },
        { "word": "勉強", "reading": "べんきょう", "meaning": "học tập",
          "example": "毎日日本語を勉強します。", "exampleMeaning": "Mỗi ngày tôi học tiếng Nhật." },
        { "word": "約束", "reading": "やくそく", "meaning": "lời hứa, hẹn" }
      ]
    }
    """
}
```

- [ ] **Step 2: `Sources/KotobaPet/Speaker.swift`**

```swift
import AVFoundation

final class Speaker: NSObject, AVSpeechSynthesizerDelegate {
    var onStart: (() -> Void)?
    var onFinish: (() -> Void)?

    private let synth = AVSpeechSynthesizer()
    private let voice: AVSpeechSynthesisVoice? = {
        let ja = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "ja-JP" }
        return ja.first { $0.name == "Kyoko" } ?? ja.first { $0.name == "Otoya" }
            ?? AVSpeechSynthesisVoice(language: "ja-JP")
    }()

    override init() {
        super.init()
        synth.delegate = self
    }

    var isAvailable: Bool { voice != nil }

    func speak(_ text: String) {
        guard let voice else { return }
        synth.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = 0.45
        synth.speak(utterance)
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) {
        DispatchQueue.main.async { self.onStart?() }
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        DispatchQueue.main.async { self.onFinish?() }
    }

    func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {
        DispatchQueue.main.async { self.onFinish?() }
    }
}
```

- [ ] **Step 3: `Sources/KotobaPet/FolderWatcher.swift`**

```swift
import Foundation
import KotobaCore

/// Polls the vocab folder's fingerprint and calls `onChange` when files are added, removed or edited.
final class FolderWatcher {
    private var timer: Timer?
    private var last: String

    init(url: URL, interval: TimeInterval = 2, onChange: @escaping () -> Void) {
        last = VocabLoader.fingerprint(folder: url)
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = VocabLoader.fingerprint(folder: url)
            if now != self.last {
                self.last = now
                onChange()
            }
        }
    }

    deinit { timer?.invalidate() }
}
```

- [ ] **Step 4: `Sources/KotobaPet/AppModel.swift`**

```swift
import AppKit
import Foundation
import Observation
import KotobaCore

@Observable
final class AppModel {
    // MARK: Observed UI state
    private(set) var current: VocabWord?
    private(set) var currentIsKnown = false
    private(set) var isAllKnown = false
    private(set) var hasSets = false
    private(set) var setName = ""
    private(set) var positionText = ""
    private(set) var remainingText = ""
    private(set) var petState: PetState = .idle
    private(set) var petStateSince = Date()
    private(set) var wordChangeID = 0

    // MARK: Plumbing
    @ObservationIgnored let folderURL: URL
    @ObservationIgnored let settings = AppSettings()
    @ObservationIgnored private(set) var selectedFileName: String?
    @ObservationIgnored private var loadResult = LoadResult()
    @ObservationIgnored private var rotator: VocabRotator?
    @ObservationIgnored private let progress: ProgressStore
    @ObservationIgnored private let brain = PetBrain(now: Date())
    @ObservationIgnored private let speaker = Speaker()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var panelVisible = true

    init(folderURL: URL, progressURL: URL) {
        self.folderURL = folderURL
        self.progress = ProgressStore(fileURL: progressURL)
    }

    var sets: [VocabSet] { loadResult.sets }
    var loadErrors: [LoadError] { loadResult.errors }
    var speechAvailable: Bool { speaker.isAvailable }

    // MARK: Lifecycle

    func start() {
        SampleData.installIfNeeded(at: folderURL)
        speaker.onStart = { [weak self] in self?.brain.speakingStarted(now: Date()); self?.refresh() }
        speaker.onFinish = { [weak self] in self?.brain.speakingEnded(now: Date()); self?.refresh() }
        reload()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        watcher = FolderWatcher(url: folderURL) { [weak self] in self?.reload() }
    }

    func reload() {
        let now = Date()
        loadResult = VocabLoader.load(folder: folderURL)
        hasSets = !loadResult.sets.isEmpty
        let wanted = selectedFileName ?? progress.selectedSet
        guard let chosen = loadResult.sets.first(where: { $0.fileName == wanted }) ?? loadResult.sets.first else {
            rotator = nil
            selectedFileName = nil
            brain.setCelebrating(false, now: now)
            refresh()
            return
        }
        if let r = rotator, selectedFileName == chosen.fileName {
            r.replaceSet(chosen, now: now)
            brain.setCelebrating(r.isAllKnown, now: now)
        } else {
            activate(chosen, now: now)
        }
        refresh()
    }

    // MARK: User actions

    func next() { move { $0.next(now: $1) } }
    func prev() { move { $0.prev(now: $1) } }

    func speak() {
        guard let word = rotator?.current else { return }
        brain.userInteracted(now: Date())
        speaker.speak(word.speechText)
    }

    func toggleKnown() {
        guard let r = rotator, let file = selectedFileName else { return }
        let now = Date()
        let nowKnown = r.toggleKnown()
        progress.setKnown(r.known, for: file)
        if nowKnown { brain.markedKnown(now: now) } else { brain.userInteracted(now: now) }
        brain.setCelebrating(r.isAllKnown, now: now)
        refresh()
    }

    func pokePet() { brain.poked(now: Date()); refresh() }
    func userInteracted() { brain.userInteracted(now: Date()); refresh() }

    func selectSet(_ fileName: String) {
        guard let set = loadResult.sets.first(where: { $0.fileName == fileName }) else { return }
        activate(set, now: Date())
        wordChangeID += 1
        refresh()
    }

    func setInterval(_ value: TimeInterval) {
        settings.interval = value
        rotator?.setInterval(value, now: Date())
        refresh()
    }

    func setOrder(_ value: OrderMode) {
        settings.order = value
        rotator?.setOrder(value)
    }

    func setHideKnown(_ value: Bool) {
        settings.hideKnown = value
        rotator?.setHideKnown(value)
        brain.setCelebrating(rotator?.isAllKnown ?? false, now: Date())
        refresh()
    }

    func setAutoSpeak(_ value: Bool) { settings.autoSpeak = value }

    func resetCurrentSet() {
        guard let r = rotator, let file = selectedFileName else { return }
        r.resetKnown()
        progress.reset(set: file)
        brain.setCelebrating(false, now: Date())
        wordChangeID += 1
        refresh()
    }

    func setPanelVisible(_ visible: Bool) {
        panelVisible = visible
        let now = Date()
        if visible { rotator?.resume(now: now) } else { rotator?.pause(now: now) }
    }

    func openFolder() { NSWorkspace.shared.open(folderURL) }

    func knownCount(for set: VocabSet) -> Int {
        if set.fileName == selectedFileName, let r = rotator { return r.knownCount }
        let known = progress.known(for: set.fileName)
        return set.words.filter { known.contains($0.id) }.count
    }

    // MARK: Private

    private func activate(_ set: VocabSet, now: Date) {
        selectedFileName = set.fileName
        progress.selectedSet = set.fileName
        let r = VocabRotator(set: set, known: progress.known(for: set.fileName),
                             order: settings.order, hideKnown: settings.hideKnown,
                             interval: settings.interval, startIndex: progress.position(for: set.fileName))
        r.start(now: now)
        if !panelVisible { r.pause(now: now) }
        rotator = r
        brain.setCelebrating(r.isAllKnown, now: now)
        savePosition()
    }

    private func move(_ action: (VocabRotator, Date) -> Void) {
        guard let r = rotator else { return }
        let now = Date()
        brain.userInteracted(now: now)
        action(r, now)
        wordDidChange(now: now)
        refresh()
    }

    private func tick() {
        let now = Date()
        if let r = rotator, r.tick(now: now) { wordDidChange(now: now) }
        brain.tick(now: now)
        refresh()
    }

    private func wordDidChange(now: Date) {
        wordChangeID += 1
        brain.wordChanged(now: now)
        brain.setCelebrating(rotator?.isAllKnown ?? false, now: now)
        savePosition()
        if settings.autoSpeak, let word = rotator?.current { speaker.speak(word.speechText) }
    }

    private func savePosition() {
        guard let r = rotator, let file = selectedFileName, let index = r.currentIndex else { return }
        progress.setPosition(index, for: file)
    }

    private func refresh() {
        let now = Date()
        update(\.current, rotator?.current)
        update(\.currentIsKnown, rotator?.currentIsKnown ?? false)
        update(\.isAllKnown, rotator?.isAllKnown ?? false)
        update(\.setName, rotator?.set.name ?? "")
        if let r = rotator, let i = r.currentIndex {
            update(\.positionText, "\(i + 1)/\(r.set.words.count)")
        } else {
            update(\.positionText, "")
        }
        let secs = Int((rotator?.remaining(now: now) ?? 0).rounded(.up))
        update(\.remainingText, String(format: "%d:%02d", secs / 60, secs % 60))
        update(\.petState, brain.state)
        update(\.petStateSince, brain.stateSince)
    }

    /// Assign only on change, so SwiftUI isn't invalidated 4×/s for nothing.
    private func update<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<AppModel, T>, _ value: T) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }
}
```

- [ ] **Step 5: `Sources/KotobaPet/UI/VocabCardView.swift`**

```swift
import SwiftUI
import KotobaCore

struct VocabCardView: View {
    let word: VocabWord
    let showKnownBadge: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(word.word).font(.system(size: 30, weight: .bold))
                if showKnownBadge {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                }
            }
            if let reading = word.reading {
                Text(reading).font(.system(size: 15)).foregroundStyle(.secondary)
            }
            Text(word.meaning).font(.system(size: 15, weight: .medium))
            if let example = word.example {
                Text(example).font(.system(size: 12)).padding(.top, 4)
                if let meaning = word.exampleMeaning {
                    Text(meaning).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
        }
        .lineLimit(3)
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.disabled)
    }
}
```

- [ ] **Step 6: `Sources/KotobaPet/UI/ContentView.swift`**

```swift
import SwiftUI
import KotobaCore

struct ContentView: View {
    let model: AppModel
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            PetView(state: model.petState, since: model.petStateSince)
                .padding(.top, 16)
                .contentShape(Rectangle())
                .onTapGesture { model.pokePet() }
            VStack(alignment: .leading, spacing: 8) {
                card
                ControlBar(model: model)
                    .opacity(hovering ? 1 : 0)
                    .allowsHitTesting(hovering)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .frame(width: 340)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(alignment: .topLeading) { bubble }
        .background(HoverReader { inside in
            withAnimation(.easeInOut(duration: 0.15)) { hovering = inside }
            if inside { model.userInteracted() }
        })
        .animation(.easeInOut(duration: 0.3), value: model.wordChangeID)
        .animation(.spring(duration: 0.25), value: model.petState)
    }

    @ViewBuilder
    private var card: some View {
        if !model.hasSets {
            Text("Chưa có từ nào~\nThả file JSON vào thư mục nhé!")
                .font(.system(size: 14))
                .onTapGesture { model.openFolder() }
        } else if model.isAllKnown {
            Text("Hết từ rồi! Chọn bộ khác nhé")
                .font(.system(size: 15, weight: .semibold))
        } else if let word = model.current {
            VocabCardView(word: word, showKnownBadge: model.currentIsKnown)
                .id(model.wordChangeID)
                .transition(.opacity)
        }
    }

    @ViewBuilder
    private var bubble: some View {
        if case .poked(let phrase) = model.petState {
            Text(phrase)
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.background, in: Capsule())
                .shadow(radius: 2)
                .offset(x: 70, y: 6)
                .transition(.scale.combined(with: .opacity))
        }
    }
}

private struct ControlBar: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 10) {
            Button(action: model.prev) { Image(systemName: "chevron.left") }
            Button(action: model.next) { Image(systemName: "chevron.right") }
            Button(action: model.speak) { Image(systemName: "speaker.wave.2.fill") }
                .disabled(!model.speechAvailable)
                .help(model.speechAvailable
                      ? "Phát âm"
                      : "Cài giọng tiếng Nhật trong System Settings › Accessibility › Spoken Content")
            Button(action: model.toggleKnown) {
                Image(systemName: model.currentIsKnown ? "checkmark.circle.fill" : "checkmark.circle")
            }
            Spacer(minLength: 4)
            Text("\(model.setName) · \(model.positionText)  ⏱\(model.remainingText)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.head)
        }
        .buttonStyle(.borderless)
        .disabled(model.current == nil && !model.isAllKnown)
    }
}
```

- [ ] **Step 7: Replace `Sources/KotobaPet/AppDelegate.swift`**

```swift
import AppKit
import SwiftUI
import KotobaCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel!
    private var panel: FloatingPanel!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let fm = FileManager.default
        let folder = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("KotobaPet", isDirectory: true)
        let progressURL = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("KotobaPet/progress.json")

        model = AppModel(folderURL: folder, progressURL: progressURL)
        panel = FloatingPanel(rootView: ContentView(model: model))
        model.start()
        panel.place(at: model.settings.panelOrigin)
        panel.onMoved = { [weak self] origin in self?.model.settings.panelOrigin = origin }

        if model.settings.panelVisible {
            panel.orderFrontRegardless()
        } else {
            model.setPanelVisible(false)
        }
    }

    func togglePanel() {
        let show = !panel.isVisible
        if show { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
        model.setPanelVisible(show)
        model.settings.panelVisible = show
    }
}
```

- [ ] **Step 8: Build, run, verify**

Run: `pkill KotobaPet; scripts/build-app.sh && open build/KotobaPet.app && sleep 2 && screencapture -x /private/tmp/kotoba-shot.png`
Expected, verified by reading the screenshot and interacting:
- `~/Documents/KotobaPet/sample-n5.json` exists (if the folder didn't exist before).
- Card shows a sample word, reading and meaning; the pet breathes and blinks.
- Hover shows ◀ ▶ 🔊 ✓ and `Mẫu N5 · n/10 ⏱m:ss` counting down; ▶ changes word and the pet hops; 🔊 speaks with a Japanese voice (♪ shows); ✓ shows a heart/sparkle; clicking the pet shows a bubble phrase.
- Edit the sample JSON (change a meaning) and save: within ~2 s the card updates.

- [ ] **Step 9: Tests + commit**

```bash
scripts/test.sh
git add -A && git commit -m "feat: wire AppModel, speech, sample data and live vocab card"
```

---

### Task 9: Menu bar, global hotkey, launch at login

**Files:**
- Create: `Sources/KotobaPet/MenuBarController.swift`, `Sources/KotobaPet/HotkeyManager.swift`
- Modify: `Sources/KotobaPet/AppDelegate.swift`

**Interfaces:**
- Consumes: `AppModel` API from Task 8, `AppDelegate.togglePanel()`.
- Produces: `MenuBarController(model:togglePanel:)`, `HotkeyManager(action:)` + `registerOptionJ()`.

- [ ] **Step 1: `Sources/KotobaPet/HotkeyManager.swift`**

```swift
import Carbon
import Foundation

/// Global ⌥J via Carbon RegisterEventHotKey — needs no Accessibility permission.
final class HotkeyManager {
    private let action: () -> Void
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    init(action: @escaping () -> Void) { self.action = action }

    func registerOptionJ() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { manager.action() }
            return noErr
        }, 1, &spec, context, &handlerRef)

        let id = EventHotKeyID(signature: OSType(0x4B54_4250), id: 1) // 'KTBP'
        RegisterEventHotKey(UInt32(kVK_ANSI_J), UInt32(optionKey), id, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    deinit {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
    }
}
```

- [ ] **Step 2: `Sources/KotobaPet/MenuBarController.swift`**

```swift
import AppKit
import ServiceManagement
import KotobaCore

final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let model: AppModel
    private let togglePanel: () -> Void

    private static let intervals: [(TimeInterval, String)] = [
        (30, "30 giây"), (60, "1 phút"), (120, "2 phút"), (300, "5 phút"),
    ]

    init(model: AppModel, togglePanel: @escaping () -> Void) {
        self.model = model
        self.togglePanel = togglePanel
        super.init()
        statusItem.button?.title = "🐾"
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        statusItem.menu = menu
    }

    /// Rebuilt every time it opens so checkmarks and counts are current.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let toggle = ActionItem("Ẩn/Hiện ô từ vựng") { [weak self] in self?.togglePanel() }
        toggle.keyEquivalent = "j"
        toggle.keyEquivalentModifierMask = [.option]
        menu.addItem(toggle)
        menu.addItem(.separator())

        menu.addItem(submenu("Bộ từ", setItems()))
        menu.addItem(submenu("Chuyển từ sau", Self.intervals.map { secs, title in
            ActionItem(title, checked: model.settings.interval == secs) { [weak self] in self?.model.setInterval(secs) }
        }))
        menu.addItem(submenu("Thứ tự", [
            ActionItem("Ngẫu nhiên", checked: model.settings.order == .random) { [weak self] in self?.model.setOrder(.random) },
            ActionItem("Theo file", checked: model.settings.order == .sequential) { [weak self] in self?.model.setOrder(.sequential) },
        ]))
        menu.addItem(ActionItem("Ẩn từ đã thuộc", checked: model.settings.hideKnown) { [weak self] in
            guard let self else { return }
            self.model.setHideKnown(!self.model.settings.hideKnown)
        })
        menu.addItem(ActionItem("Tự phát âm khi đổi từ", checked: model.settings.autoSpeak) { [weak self] in
            guard let self else { return }
            self.model.setAutoSpeak(!self.model.settings.autoSpeak)
        })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Mở thư mục từ vựng…") { [weak self] in self?.model.openFolder() })
        menu.addItem(ActionItem("Tải lại bộ từ") { [weak self] in self?.model.reload() })
        menu.addItem(ActionItem("Reset tiến độ bộ hiện tại…") { [weak self] in self?.confirmReset() })
        menu.addItem(ActionItem("Khởi động cùng máy", checked: SMAppService.mainApp.status == .enabled) { [weak self] in
            self?.toggleLaunchAtLogin()
        })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Thoát") { NSApp.terminate(nil) })
    }

    private func setItems() -> [NSMenuItem] {
        var items: [NSMenuItem] = model.sets.map { set in
            let title = "\(set.name) (\(model.knownCount(for: set))/\(set.words.count))"
            return ActionItem(title, checked: set.fileName == model.selectedFileName) { [weak self] in
                self?.model.selectSet(set.fileName)
            }
        }
        for error in model.loadErrors {
            items.append(disabledItem("⚠️ \(error.fileName): \(error.reason)"))
        }
        if items.isEmpty { items.append(disabledItem("(chưa có bộ từ)")) }
        return items
    }

    private func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        sub.autoenablesItems = false
        items.forEach(sub.addItem)
        parent.submenu = sub
        return parent
    }

    private func disabledItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func confirmReset() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Reset tiến độ bộ \"\(model.setName)\"?"
        alert.informativeText = "Tất cả từ đã đánh dấu thuộc trong bộ này sẽ bị bỏ đánh dấu."
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Huỷ")
        if alert.runModal() == .alertFirstButtonReturn { model.resetCurrentSet() }
    }

    private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
    }
}

/// NSMenuItem that runs a closure.
final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, checked: Bool = false, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        state = checked ? .on : .off
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func fire() { handler() }
}
```

- [ ] **Step 3: Wire into `AppDelegate`** — add properties and setup

Add properties below `private var panel: FloatingPanel!`:

```swift
    private var menuBar: MenuBarController!
    private var hotkey: HotkeyManager!
```

Add at the end of `applicationDidFinishLaunching` (after the visibility `if/else`):

```swift
        menuBar = MenuBarController(model: model) { [weak self] in self?.togglePanel() }
        hotkey = HotkeyManager { [weak self] in self?.togglePanel() }
        hotkey.registerOptionJ()
```

- [ ] **Step 4: Build, run, verify**

Run: `pkill KotobaPet; scripts/build-app.sh && open build/KotobaPet.app`
Expected (check each):
- 🐾 appears in the menu bar; menu matches spec §8 with correct checkmarks.
- ⌥J from another app hides/shows the panel; while hidden the countdown does not move (hover after showing again).
- Bộ từ lists `Mẫu N5 (k/10)`; copy the sample to `test2.json` with a different `name` → appears within 2 s; selecting it switches the card. Put `{oops` in `broken.json` → `⚠️ broken.json: JSON không hợp lệ (…)` shown disabled.
- Changing interval to 30 giây restarts countdown at 0:30.
- Mark all 10 words known in a set → celebrate: "Hết từ rồi! Chọn bộ khác nhé" + 🎉 pet; Reset tiến độ… → confirm → words back.
- Turning off "Ẩn từ đã thuộc" shows known words with a green seal.
- "Khởi động cùng máy" toggles its checkmark (app must be in `build/` or `/Applications`).
- Quit from menu, reopen: same set, nearby position, same panel location.

- [ ] **Step 5: Tests + commit**

```bash
scripts/test.sh
git add -A && git commit -m "feat: add menu bar controls, ⌥J hotkey and launch at login"
```

---

### Task 10: Final verification and README

**Files:**
- Create: `README.md`

- [ ] **Step 1: Write `README.md`**

````markdown
# KotobaPet 🐾

Ô từ vựng tiếng Nhật nổi ở góc màn hình macOS, tự đổi từ sau mỗi khoảng thời gian, kèm một con mèo pixel.

## Build & chạy

```bash
scripts/test.sh          # unit tests
scripts/build-app.sh     # tạo build/KotobaPet.app
open build/KotobaPet.app
```

Muốn dùng lâu dài: kéo `build/KotobaPet.app` vào `/Applications`, rồi bật "Khởi động cùng máy" trong menu 🐾.

## Nạp từ vựng

Thả file `.json` vào `~/Documents/KotobaPet/` (app tự nạp lại sau ~2 giây):

```json
{
  "name": "JLPT N3 - Bài 1",
  "words": [
    { "word": "勉強", "reading": "べんきょう", "meaning": "học tập",
      "example": "毎日日本語を勉強します。", "exampleMeaning": "Mỗi ngày tôi học tiếng Nhật." },
    { "word": "約束", "reading": "やくそく", "meaning": "lời hứa, hẹn" }
  ]
}
```

Bắt buộc: `word`, `meaning`. Tuỳ chọn: `reading`, `example`, `exampleMeaning`.

## Điều khiển

- Rê chuột vào ô: ◀ ▶ đổi từ, 🔊 phát âm, ✓ đánh dấu đã thuộc
- Click vào mèo để chọc nó
- ⌥J: ẩn/hiện ô (đồng hồ tạm dừng khi ẩn)
- Menu 🐾: chọn bộ từ, thời gian, thứ tự, reset tiến độ…

Tiến độ lưu ở `~/Library/Application Support/KotobaPet/progress.json`.
````

- [ ] **Step 2: Full verification**

Run: `scripts/test.sh && pkill KotobaPet; scripts/build-app.sh && open build/KotobaPet.app`
Expected: all tests pass; app launches. Walk the spec §10 manual checklist once more, including: panel stays visible over a full-screen app (e.g. full-screen Safari) and on another Space. Check memory with `ps -o rss= -p $(pgrep KotobaPet)` — expect under ~80 MB.

- [ ] **Step 3: Commit**

```bash
git add -A && git commit -m "docs: add README"
```
