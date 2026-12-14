import AppKit
import Foundation
import Observation
import KotobaCore

@Observable
final class AppModel {
    // MARK: Observed UI state
    private(set) var hasSets = false
    private(set) var isAllKnown = false
    private(set) var setName = ""
    private(set) var backgroundOpacity = 0.3
    /// One per shown cat (walking modes: every enabled cat; corner: one).
    private(set) var cats: [CatSlotModel]
    // Preferences mirrored here so the Settings window updates live.
    private(set) var displayMode: DisplayMode
    private(set) var enabledCats: [String]
    private(set) var enabledInteractions: Set<Interaction>
    private(set) var crossScreens: Bool
    private(set) var followCursor: Bool
    private(set) var interval: TimeInterval
    private(set) var order: OrderMode
    private(set) var hideKnown: Bool
    private(set) var autoSpeak: Bool
    private(set) var selectedFileName: String?

    /// Mode or cat list changed: the app delegate rebuilds the corner card / flock.
    @ObservationIgnored var onLayoutChange: (() -> Void)?
    @ObservationIgnored var onInteractionsChange: ((Set<Interaction>) -> Void)?
    @ObservationIgnored var onFollowCursorChange: ((Bool) -> Void)?

    // MARK: Plumbing
    @ObservationIgnored let folderURL: URL
    @ObservationIgnored let settings = AppSettings()
    @ObservationIgnored private var loadResult = LoadResult()
    @ObservationIgnored private var dealer: WordDealer?
    @ObservationIgnored private let progress: ProgressStore
    @ObservationIgnored private var brains: [PetBrain]
    @ObservationIgnored private var directors: [IdleDirector]
    @ObservationIgnored private var walking: [(moving: Bool, facing: Facing)]
    @ObservationIgnored private let speaker = Speaker()
    @ObservationIgnored private var speakingSlot = 0
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var panelVisible = true

    init(folderURL: URL, progressURL: URL) {
        self.folderURL = folderURL
        self.progress = ProgressStore(fileURL: progressURL)
        self.backgroundOpacity = settings.backgroundOpacity
        displayMode = settings.displayMode
        enabledCats = settings.enabledCats
        enabledInteractions = settings.enabledInteractions
        crossScreens = settings.crossScreens
        followCursor = settings.followCursor
        interval = settings.interval
        order = settings.order
        hideKnown = settings.hideKnown
        autoSpeak = settings.autoSpeak
        let now = Date()
        cats = [CatSlotModel(slot: 0, skin: Self.firstSkin(settings.enabledCats))]
        brains = [PetBrain(now: now)]
        directors = [IdleDirector()]
        walking = [(false, .right)]
    }

    var sets: [VocabSet] { loadResult.sets }
    var loadErrors: [LoadError] { loadResult.errors }
    var speechAvailable: Bool { speaker.isAvailable }

    // MARK: Lifecycle

    func start() {
        SampleData.installIfNeeded(at: folderURL)
        speaker.onStart = { [weak self] in
            guard let self else { return }
            self.brain(self.speakingSlot)?.speakingStarted(now: Date())
            self.refresh()
        }
        speaker.onFinish = { [weak self] in
            guard let self else { return }
            self.brain(self.speakingSlot)?.speakingEnded(now: Date())
            self.refresh()
        }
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
            dealer = nil
            selectedFileName = nil
            setCelebrating(false, now: now)
            refresh()
            return
        }
        if let d = dealer, selectedFileName == chosen.fileName {
            d.replaceSet(chosen, now: now)
            setCelebrating(d.isAllKnown, now: now)
        } else {
            activate(chosen, now: now)
        }
        refresh()
    }

    // MARK: Cats

    /// Shows these cats (one slot each). Existing cats keep their words and moods.
    func setCats(_ skins: [CatSkin]) {
        let skins = skins.isEmpty ? [Self.firstSkin(settings.enabledCats)] : skins
        let now = Date()
        if cats.count > skins.count {
            cats.removeLast(cats.count - skins.count)
            brains.removeLast(brains.count - skins.count)
            directors.removeLast(directors.count - skins.count)
            walking.removeLast(walking.count - skins.count)
        }
        while cats.count < skins.count {
            cats.append(CatSlotModel(slot: cats.count, skin: skins[cats.count]))
            brains.append(PetBrain(now: now))
            directors.append(IdleDirector())
            walking.append((false, .right))
        }
        for (cat, skin) in zip(cats, skins) where cat.skin != skin { cat.skin = skin }
        dealer?.setSlotCount(skins.count, now: now)
        refresh()
    }

    /// Enabled skins that have a bundled sheet, in catalog order (never empty).
    var enabledSkins: [CatSkin] {
        let ids = Set(settings.enabledCats)
        let skins = CatSheet.skins.filter { ids.contains($0.id) }
        return skins.isEmpty ? [Self.firstSkin(settings.enabledCats)] : skins
    }

    /// First enabled skin that has a bundled sheet.
    static func firstSkin(_ ids: [String]) -> CatSkin {
        let available = CatSheet.skins
        return ids.lazy.map(CatSkin.init).first(where: available.contains) ?? available.first ?? CatSkin(id: "orange")
    }

    /// Walking modes: show or hide a cat. The last cat cannot be turned off.
    func setCatEnabled(_ id: String, _ on: Bool) {
        var ids = enabledCats
        if on {
            guard !ids.contains(id) else { return }
            ids.append(id)
        } else {
            guard ids.count > 1, ids.contains(id) else { return }
            ids.removeAll { $0 == id }
        }
        storeCats(ids)
    }

    /// Corner mode (radio): this cat goes first; the others stay enabled for walking modes.
    func setOnlyCat(_ id: String) {
        guard enabledCats.first != id else { return }
        storeCats([id] + enabledCats.filter { $0 != id })
    }

    private func storeCats(_ ids: [String]) {
        settings.enabledCats = ids
        enabledCats = ids
        onLayoutChange?()
    }

    func setDisplayMode(_ mode: DisplayMode) {
        guard mode != displayMode else { return }
        settings.displayMode = mode
        displayMode = mode
        onLayoutChange?()
    }

    func setFollowCursor(_ on: Bool) {
        guard on != followCursor else { return }
        settings.followCursor = on
        followCursor = on
        onFollowCursorChange?(on)
    }

    func setCrossScreens(_ on: Bool) {
        guard on != crossScreens else { return }
        settings.crossScreens = on
        crossScreens = on
        onLayoutChange?()
    }

    func setInteraction(_ interaction: Interaction, _ on: Bool) {
        if on { enabledInteractions.insert(interaction) } else { enabledInteractions.remove(interaction) }
        settings.enabledInteractions = enabledInteractions
        onInteractionsChange?(enabledInteractions)
    }

    // MARK: User actions (per cat)

    func next(_ slot: Int) { move(slot) { $0.next(slot: slot, now: $1) } }
    func prev(_ slot: Int) { move(slot) { $0.prev(slot: slot, now: $1) } }

    func speak(_ slot: Int) {
        guard let word = dealer?.word(slot) else { return }
        userInteracted()
        speakingSlot = slot
        speaker.speak(word.speechText)
    }

    func toggleKnown(_ slot: Int) {
        guard let d = dealer, let file = selectedFileName, slot < d.slotCount else { return }
        let now = Date()
        let nowKnown = d.toggleKnown(slot: slot)
        progress.setKnown(d.known, for: file)
        if nowKnown { brain(slot)?.markedKnown(now: now) } else { userInteracted() }
        setCelebrating(d.isAllKnown, now: now)
        refresh()
    }

    func pokePet(_ slot: Int) { brain(slot)?.poked(now: Date()); refresh() }

    /// Hover, clicks… keep every cat awake.
    func userInteracted() {
        let now = Date()
        brains.forEach { $0.userInteracted(now: now) }
        refresh()
    }

    /// Two cats trade words (an interaction). False when a word is too fresh.
    @discardableResult
    func swapWords(_ a: Int, _ b: Int) -> Bool {
        guard let d = dealer, max(a, b) < d.slotCount, d.swap(a, b, now: Date()) else { return false }
        cats[a].wordChanged()
        cats[b].wordChanged()
        savePosition()
        refresh()
        return true
    }

    func wordAge(_ slot: Int) -> TimeInterval? {
        guard let d = dealer, slot < d.slotCount, d.word(slot) != nil else { return nil }
        return d.wordAge(slot, now: Date())
    }

    /// Reported by the walker; corner mode never moves (always resting, facing the card).
    func setWalker(_ slot: Int, moving: Bool, facing: Facing) {
        guard walking.indices.contains(slot) else { return }
        walking[slot] = (moving, facing)
        if moving { _ = updateActivity(slot, now: Date()) }
    }

    /// The walker waits while an activity plays (e.g. a nap), so the cat doesn't stand up mid-way.
    func activityHoldsWalk(_ slot: Int) -> Bool { directors.indices.contains(slot) && directors[slot].holdsWalk }

    func activityInfo(_ slot: Int) -> (name: String?, start: Date?, end: Date?) {
        guard directors.indices.contains(slot) else { return (nil, nil, nil) }
        let d = directors[slot]
        return (d.currentName, d.currentStart, d.currentEnd)
    }

    // MARK: Settings

    func selectSet(_ fileName: String) {
        guard let set = loadResult.sets.first(where: { $0.fileName == fileName }) else { return }
        activate(set, now: Date())
        cats.forEach { $0.wordChanged() }
        refresh()
    }

    func setInterval(_ value: TimeInterval) {
        settings.interval = value
        interval = value
        dealer?.setInterval(value, now: Date())
        refresh()
    }

    func setOrder(_ value: OrderMode) {
        settings.order = value
        order = value
        dealer?.setOrder(value)
    }

    func setHideKnown(_ value: Bool) {
        settings.hideKnown = value
        hideKnown = value
        dealer?.setHideKnown(value)
        setCelebrating(dealer?.isAllKnown ?? false, now: Date())
        refresh()
    }

    func setAutoSpeak(_ value: Bool) {
        settings.autoSpeak = value
        autoSpeak = value
    }

    func setBackgroundOpacity(_ value: Double) {
        settings.backgroundOpacity = value
        backgroundOpacity = value
    }

    func resetCurrentSet() {
        guard let d = dealer, let file = selectedFileName else { return }
        d.resetKnown()
        progress.reset(set: file)
        setCelebrating(false, now: Date())
        cats.forEach { $0.wordChanged() }
        refresh()
    }

    func setPanelVisible(_ visible: Bool) {
        panelVisible = visible
        let now = Date()
        if visible { dealer?.resume(now: now) } else { dealer?.pause(now: now) }
    }

    func openFolder() { NSWorkspace.shared.open(folderURL) }

    func knownCount(for set: VocabSet) -> Int {
        if set.fileName == selectedFileName, let d = dealer { return d.knownCount }
        let known = progress.known(for: set.fileName)
        return set.words.filter { known.contains($0.id) }.count
    }

    // MARK: Private

    private func brain(_ slot: Int) -> PetBrain? { brains.indices.contains(slot) ? brains[slot] : nil }

    private func setCelebrating(_ on: Bool, now: Date) {
        brains.forEach { $0.setCelebrating(on, now: now) }
    }

    private func activate(_ set: VocabSet, now: Date) {
        selectedFileName = set.fileName
        progress.selectedSet = set.fileName
        let d = WordDealer(set: set, known: progress.known(for: set.fileName),
                           order: settings.order, hideKnown: settings.hideKnown,
                           interval: settings.interval, slotCount: cats.count,
                           startIndex: progress.position(for: set.fileName))
        d.start(now: now)
        if !panelVisible { d.pause(now: now) }
        dealer = d
        setCelebrating(d.isAllKnown, now: now)
        savePosition()
    }

    private func move(_ slot: Int, _ action: (WordDealer, Date) -> Void) {
        guard let d = dealer, slot < d.slotCount else { return }
        let now = Date()
        userInteracted()
        action(d, now)
        wordDidChange(slot, now: now)
        refresh()
    }

    private func tick() {
        let now = Date()
        if let d = dealer {
            for slot in d.tickSlots(now: now) { wordDidChange(slot, now: now) }
        }
        brains.forEach { $0.tick(now: now) }
        refresh()
    }

    private func wordDidChange(_ slot: Int, now: Date) {
        guard cats.indices.contains(slot) else { return }
        cats[slot].wordChanged()
        brain(slot)?.wordChanged(now: now)
        setCelebrating(dealer?.isAllKnown ?? false, now: now)
        if slot == 0 { savePosition() }
        if settings.autoSpeak, let word = dealer?.word(slot) {
            speakingSlot = slot
            speaker.speak(word.speechText)
        }
    }

    private func savePosition() {
        guard let d = dealer, let file = selectedFileName, let index = d.index(0) else { return }
        progress.setPosition(index, for: file)
    }

    private func updateActivity(_ slot: Int, now: Date) -> CatClip? {
        directors[slot].update(now: now, resting: !walking[slot].moving, facing: walking[slot].facing)
    }

    private func refresh() {
        let now = Date()
        let d = dealer
        update(\.isAllKnown, d?.isAllKnown ?? false)
        update(\.setName, d?.set.name ?? "")
        for cat in cats {
            let i = cat.slot
            let has = d.map { i < $0.slotCount } ?? false
            let index = has ? d?.index(i) : nil
            let secs = Int((has ? d?.remaining(slot: i, now: now) ?? 0 : 0).rounded(.up))
            cat.apply(word: has ? d?.word(i) : nil,
                      isKnown: has ? d?.isKnown(i) ?? false : false,
                      position: index.map { "\($0 + 1)/\(d?.set.words.count ?? 0)" } ?? "",
                      remaining: String(format: "%d:%02d", secs / 60, secs % 60),
                      petState: brains[i].state, petStateSince: brains[i].stateSince,
                      activity: updateActivity(i, now: now))
        }
    }

    private func update<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<AppModel, T>, _ value: T) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }
}
