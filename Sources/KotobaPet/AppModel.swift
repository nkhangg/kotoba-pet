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
    private(set) var backgroundOpacity = 0.3
    private(set) var catSkin = CatSkin(id: "orange")

    // MARK: Plumbing
    @ObservationIgnored let folderURL: URL
    @ObservationIgnored let settings = AppSettings()
    @ObservationIgnored private(set) var selectedFileName: String?
    @ObservationIgnored private var loadResult = LoadResult()
    @ObservationIgnored private var rotator: VocabRotator?
    @ObservationIgnored private let progress: ProgressStore
    @ObservationIgnored private let brain = PetBrain(now: Date())
    @ObservationIgnored private let director = IdleDirector()
    @ObservationIgnored private var walkerMoving = false
    @ObservationIgnored private var walkerFacing: Facing = .right
    /// Random idle activity (lick, nap, eat…) shown while the cat is resting; nil = default sit.
    private(set) var activityClip: CatClip?
    @ObservationIgnored private let speaker = Speaker()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var panelVisible = true

    init(folderURL: URL, progressURL: URL) {
        self.folderURL = folderURL
        self.progress = ProgressStore(fileURL: progressURL)
        self.backgroundOpacity = settings.backgroundOpacity
        self.catSkin = Self.firstSkin(settings.enabledCats)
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

    /// Reported by the walker; corner mode never moves (always resting, facing the card).
    func setWalker(moving: Bool, facing: Facing) {
        walkerMoving = moving
        walkerFacing = facing
        if moving { updateActivity(now: Date()) }
    }

    /// The walker waits while an activity plays (e.g. a nap), so the cat doesn't stand up mid-way.
    var activityHoldsWalk: Bool { director.holdsWalk }

    private func updateActivity(now: Date) {
        update(\.activityClip, director.update(now: now, resting: !walkerMoving, facing: walkerFacing))
    }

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

    func setBackgroundOpacity(_ value: Double) {
        settings.backgroundOpacity = value
        backgroundOpacity = value
    }

    func resetCurrentSet() {
        guard let r = rotator, let file = selectedFileName else { return }
        r.resetKnown()
        progress.reset(set: file)
        brain.setCelebrating(false, now: Date())
        wordChangeID += 1
        refresh()
    }

    /// Corner-style choice: this cat goes first; the others stay enabled.
    func setCatSkin(_ skin: CatSkin) {
        settings.enabledCats = [skin.id] + settings.enabledCats.filter { $0 != skin.id }
        catSkin = skin
    }

    /// First enabled skin that has a bundled sheet.
    static func firstSkin(_ ids: [String]) -> CatSkin {
        let available = CatSheet.skins
        return ids.lazy.map(CatSkin.init).first(where: available.contains) ?? available.first ?? CatSkin(id: "orange")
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
        updateActivity(now: now)
    }

    /// Assign only on change, so SwiftUI isn't invalidated 4×/s for nothing.
    private func update<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<AppModel, T>, _ value: T) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }
}
