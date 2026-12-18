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
    private(set) var cats: [PetSlotModel]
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
    private(set) var quizEnabled: Bool
    private(set) var quizChance: Double
    private(set) var quizTimeout: TimeInterval
    private(set) var quizSound: Bool
    private(set) var chatterEnabled: Bool
    /// Skin ids of cats kept asleep (profile › Ngủ); the others roam free.
    private(set) var restingCats: Set<String>
    /// Spaced review: new words a day, and how long a sign hides the meaning.
    private(set) var newPerDay: Int
    private(set) var revealDelay: TimeInterval
    /// Spaced review of the active set.
    @ObservationIgnored private var review = ReviewBook()
    /// Per slot: the word last dealt (to notice a new one) and whether it was due for review then.
    @ObservationIgnored private var dealt: [(id: String?, wasDue: Bool)] = [(nil, false)]
    /// Shared food bag: food id → count.
    private(set) var inventory: [String: Int] = [:]
    /// The cat whose feed menu is open (inside its expanded card / the corner card).
    private(set) var feedingSlot: Int?
    /// Items placed on screen (walking modes).
    private(set) var items: [Item] = []
    /// The user holds the cat teaser: a feather dangles under the mouse (walking modes).
    private(set) var holdingWand = false

    /// Mode or cat list changed: the app delegate rebuilds the corner card / flock.
    @ObservationIgnored var onLayoutChange: (() -> Void)?
    @ObservationIgnored var onInteractionsChange: ((Set<Interaction>) -> Void)?
    @ObservationIgnored var onFollowCursorChange: ((Bool) -> Void)?
    /// Items were added, removed or a bowl changed: the flock redraws them.
    @ObservationIgnored var onItemsChange: (() -> Void)?
    /// A bowl or feeder says something in its bubble (item id, line).
    @ObservationIgnored var onItemSay: ((String, String) -> Void)?
    /// "Đặt ra": the flock picks a free spot and calls `addItem`.
    @ObservationIgnored var onPlaceItem: ((ItemKind) -> Void)?
    /// The teaser was picked up or put away.
    @ObservationIgnored var onWandChange: ((Bool) -> Void)?
    @ObservationIgnored private var lastWandCatch: [Int: Date] = [:]
    /// A cat earns happiness from the teaser at most this often.
    static let wandCooldown: TimeInterval = 15

    // MARK: Plumbing
    @ObservationIgnored let folderURL: URL
    @ObservationIgnored let settings = AppSettings()
    @ObservationIgnored private var loadResult = LoadResult()
    @ObservationIgnored private var dealer: WordDealer?
    @ObservationIgnored private let progress: ProgressStore
    @ObservationIgnored private let life: PetLifeStore
    @ObservationIgnored private let quizDesk = QuizDesk()
    /// Food dropped by the current quiz (shown on its card until it ends).
    @ObservationIgnored private var quizReward: Food?
    @ObservationIgnored private var lastPetted: [Int: Date] = [:]
    /// The running quiz already cost the cat its −5 for timing out.
    @ObservationIgnored private var quizTimeoutCounted = false
    static let pettingCooldown: TimeInterval = 60
    @ObservationIgnored private var brains: [PetBrain]
    @ObservationIgnored private var directors: [IdleDirector]
    /// Speech bubbles, one per slot.
    @ObservationIgnored private var chatters: [Chatter]
    @ObservationIgnored private var walking: [(moving: Bool, facing: Facing)]
    @ObservationIgnored private let speaker = Speaker()
    @ObservationIgnored private var speakingSlot = 0
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var panelVisible = true

    init(folderURL: URL, progressURL: URL, lifeURL: URL) {
        self.folderURL = folderURL
        self.progress = ProgressStore(fileURL: progressURL)
        self.life = PetLifeStore(fileURL: lifeURL)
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
        quizEnabled = settings.quizEnabled
        quizChance = settings.quizChance
        quizTimeout = settings.quizTimeout
        quizSound = settings.quizSound
        chatterEnabled = settings.chatter
        restingCats = settings.restingCats
        newPerDay = settings.newPerDay
        revealDelay = settings.revealDelay
        let now = Date()
        cats = [PetSlotModel(slot: 0, skin: Self.firstSkin(settings.enabledCats))]
        brains = [PetBrain(now: now)]
        directors = [IdleDirector()]
        chatters = [Chatter(now: now)]
        walking = [(false, .right)]
        inventory = life.data.inventory
        items = life.items
        for i in items.indices where items[i].kind == .feeder { topUp(i, announce: false) }
        applyResting(now: now)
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
    func setCats(_ skins: [PetSkin]) {
        let skins = skins.isEmpty ? [Self.firstSkin(settings.enabledCats)] : skins
        let now = Date()
        cancelQuiz(now: now)
        if cats.count > skins.count {
            cats.removeLast(cats.count - skins.count)
            brains.removeLast(brains.count - skins.count)
            directors.removeLast(directors.count - skins.count)
            chatters.removeLast(chatters.count - skins.count)
            walking.removeLast(walking.count - skins.count)
            dealt.removeLast(dealt.count - skins.count)
        }
        while cats.count < skins.count {
            cats.append(PetSlotModel(slot: cats.count, skin: skins[cats.count]))
            brains.append(PetBrain(now: now))
            directors.append(IdleDirector())
            chatters.append(Chatter(now: now))
            walking.append((false, .right))
            dealt.append((nil, false))
        }
        for (cat, skin) in zip(cats, skins) where cat.skin != skin { cat.skin = skin }
        applyResting(now: now)
        dealer?.setSlotCount(skins.count, now: now)
        refresh()
    }

    /// Enabled skins that have a bundled sheet, in catalog order (never empty).
    var enabledSkins: [PetSkin] {
        let ids = Set(settings.enabledCats)
        let skins = SpriteSheet.skins.filter { ids.contains($0.id) }
        return skins.isEmpty ? [Self.firstSkin(settings.enabledCats)] : skins
    }

    /// First enabled skin that has a bundled sheet.
    static func firstSkin(_ ids: [String]) -> PetSkin {
        let available = SpriteSheet.skins
        return ids.lazy.map(PetSkin.init).first(where: available.contains) ?? available.first ?? PetSkin(id: "orange")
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
        if !mode.isWalking { setHoldingWand(false) }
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

    /// Click on a cat: it reacts, and its feed menu opens (or closes). Not while it asks.
    func pokePet(_ slot: Int) {
        let now = Date()
        if brain(slot)?.poked(now: now) == true {   // poked once too often: it's angry
            if feedingSlot == slot { feedingSlot = nil }
            cheer(slot, .annoyed)
            return
        }
        if lastPetted[slot].map({ now.timeIntervalSince($0) >= Self.pettingCooldown }) ?? true {
            lastPetted[slot] = now
            cheer(slot, .petted)
        }
        feedingSlot = feedingSlot == slot || quizDesk.slot == slot ? nil : slot
        refresh()
    }

    /// Changes a cat's happiness (Vui) and saves it.
    func cheer(_ slot: Int, _ event: HappinessEvent) {
        guard cats.indices.contains(slot) else { return }
        let now = Date()
        let id = cats[slot].skin.id
        var needs = life.needs(for: id, now: now)
        needs.apply(event, now: now)
        life.setNeeds(needs, for: id)
        switch event {
        case .wrongAnswer: life.record(.wrong, for: id, now: now)
        case .timedOut: life.record(.timedOut, for: id, now: now)
        case .kickedBall:
            life.record(.kickedBall, for: id, now: now)
            say(slot, .kickedBall, now: now)
        case .rested: life.record(.rested, for: id, now: now)
        case .petted: life.record(.petted, for: id, now: now)
        case .playedWand:
            life.record(.playedWand, for: id, now: now)
            say(slot, .caughtFeather, now: now)
        case .annoyed:
            life.record(.angered, for: id, now: now)
            say(slot, .angry, now: now)
        case .climbed:
            life.record(.climbed, for: id, now: now)
            say(slot, .climbed, now: now)
        case .ate, .drank: break // counted at the bowl or feed menu
        }
        refresh()
    }

    /// Everything Settings › Hồ sơ shows about one cat (on screen or not). Read-only.
    func profile(_ skin: PetSkin) -> PetProfile {
        let now = Date()
        let needs = life.peekNeeds(for: skin.id, now: now)
        let slot = cats.first { $0.skin.id == skin.id }
        return PetProfile(skin: skin, isOut: slot != nil,
                          fullness: Int(needs.fullness(at: now).rounded()),
                          happiness: Int(needs.happiness(at: now).rounded()),
                          mood: needs.mood(at: now), hungry: needs.isHungry(at: now),
                          stats: life.stats(for: skin.id), since: life.firstSeen(skin.id),
                          word: slot?.word, state: slot?.petState, resting: isResting(skin))
    }

    /// The mouse pets the cat: it flops down and rolls. Not while it asks or eats.
    func strokePet(_ slot: Int) {
        guard let brain = brain(slot), quizDesk.slot != slot else { return }
        switch brain.state {
        case .eating, .refusing, .angry: return
        default: break
        }
        let now = Date()
        if feedingSlot == slot { feedingSlot = nil }
        if brain.isGrumpy(now) {                    // still cross: no petting
            brain.stroked(now: now)
            say(slot, .grumpy, now: now)
            refresh()
            return
        }
        if brain.state != .loved { say(slot, .loved, now: now) }
        brain.stroked(now: now)
        brains.forEach { $0.userInteracted(now: now) }
        if lastPetted[slot].map({ now.timeIntervalSince($0) >= Self.pettingCooldown }) ?? true {
            lastPetted[slot] = now
            cheer(slot, .petted)
        } else {
            refresh()
        }
    }

    func closeFeedMenu() {
        if feedingSlot != nil { feedingSlot = nil }
    }

    func bagCount(_ foodID: String) -> Int { inventory[foodID] ?? 0 }

    func feed(_ slot: Int, foodID: String) {
        guard cats.indices.contains(slot), let food = FoodCatalog.food(id: foodID), life.count(food.id) > 0
        else { return }
        let now = Date()
        if let b = brain(slot), b.isGrumpy(now) {   // still cross: turns the food down, keeps it in the bag
            b.refused(now: now)
            say(slot, .grumpy, now: now)
            refresh()
            return
        }
        let catID = cats[slot].skin.id
        var needs = life.needs(for: catID, now: now)
        switch needs.feed(food, now: now) {
        case .ate:
            life.take(food)
            needs.apply(.ate(food), now: now)
            life.setNeeds(needs, for: catID)
            life.record(.fed, for: catID, now: now)
            inventory = life.data.inventory
            brain(slot)?.ate(treat: food.isTreat, now: now)
            say(slot, .ate(treat: food.isTreat), now: now)
        case .full:
            brain(slot)?.refused(now: now)
            say(slot, .refused, now: now)
        }
        // The menu stays open to feed again; clicking the cat or moving away closes it.
        refresh()
    }

    func answerQuiz(_ slot: Int, choice: Int) {
        guard let session = quizDesk.session(for: slot) else { return }
        let now = Date()
        userInteracted()
        guard let phase = session.answer(choice, now: now) else { return }
        brain(slot)?.setQuizzing(false, now: now)
        if phase == .correct {
            let food = FoodCatalog.roll()
            life.add(food)
            topUpFeeders(waiting: food.id)
            inventory = life.data.inventory
            quizReward = food
            if cats.indices.contains(slot) { life.record(.correct, for: cats[slot].skin.id, now: now) }
            say(slot, .correct, now: now)
            brain(slot)?.markedKnown(now: now) // happy hop
        }
        reviewed(session.quiz.word, correct: phase == .correct, now: now)
        if case .wrong = phase {
            say(slot, .wrong, now: now)
            cheer(slot, .wrongAnswer)
        }
        refresh()
    }

    /// Hover, clicks… keep every cat awake.
    /// One cat wakes from a doze (hunger took it to the bowl).
    func wake(_ slot: Int) {
        brain(slot)?.userInteracted(now: Date())
        refresh()
    }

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

    // MARK: Items

    func items(of kind: ItemKind) -> [Item] { items.filter { $0.kind == kind } }
    func item(id: String) -> Item? { items.first { $0.id == id } }
    func canPlace(_ kind: ItemKind) -> Bool { displayMode.isWalking && items(of: kind).count < Item.maxPerKind }

    func requestPlace(_ kind: ItemKind) {
        guard canPlace(kind) else { return }
        onPlaceItem?(kind)
    }

    func addItem(_ item: Item) {
        guard items(of: item.kind).count < Item.maxPerKind, self.item(id: item.id) == nil else { return }
        items.append(item)
        saveItems()
        if item.kind == .feeder { itemSay(item.id, .feederOff) }
        if item.kind == .fountain { itemSay(item.id, .fountainPlaced) }
    }

    func removeItem(id: String) {
        items.removeAll { $0.id == id }
        dropOrphanedBalls()
        saveItems()
    }

    func removeAll(_ kind: ItemKind) {
        items.removeAll { $0.kind == kind }
        dropOrphanedBalls()
        saveItems()
    }

    /// The balls hanging from this cat tree.
    func hangingBalls(on treeID: String) -> [Item] { items.filter { $0.hangsFrom == treeID } }

    /// The first free hook on the tree (under the shelf, then the perch's right, then its left).
    func freeHangSpot(on treeID: String) -> HangSpot? {
        let used = Set(hangingBalls(on: treeID).map(\.hangSpot))
        return HangSpot.allCases.first { !used.contains($0) }
    }

    /// Hangs a loose ball on the tree's first free hook.
    @discardableResult
    func hangBall(_ ballID: String, on treeID: String) -> Bool {
        guard let b = items.firstIndex(where: { $0.id == ballID && $0.kind == .ball && $0.hangsFrom == nil }),
              let tree = item(id: treeID), tree.kind == .catTree, let spot = freeHangSpot(on: treeID) else { return false }
        items[b].hangsFrom = treeID
        items[b].hangSpot = spot
        items[b].tugs = 0
        items[b].screen = tree.screen
        items[b].position = tree.position
        saveItems()
        return true
    }

    /// Takes the ball down (or it came loose) and puts it at `position`.
    func unhangBall(_ ballID: String, at position: CGPoint) {
        guard let b = items.firstIndex(where: { $0.id == ballID }) else { return }
        items[b].hangsFrom = nil
        items[b].tugs = 0
        items[b].position = position
        saveItems()
    }

    /// A cat bats the hanging ball. Returns true when the string snapped: the ball is loose at `loose`.
    func batHangingBall(_ ballID: String, looseAt loose: CGPoint) -> Bool {
        guard let b = items.firstIndex(where: { $0.id == ballID }) else { return false }
        let snapped = items[b].tug(roll: Double.random(in: 0..<1))
        if snapped {
            items[b].position = loose
            saveItems()
        } else {
            life.setItems(items)
        }
        return snapped
    }

    /// A ball whose cat tree was put away falls where the tree stood.
    private func dropOrphanedBalls() {
        let trees = Set(items(of: .catTree).map(\.id))
        for i in items.indices where items[i].hangsFrom.map({ !trees.contains($0) }) == true {
            items[i].hangsFrom = nil
            items[i].tugs = 0
        }
    }

    /// Dragged or rolled somewhere; the view is already there, so no redraw.
    func moveItem(id: String, screen: Int, position: CGPoint) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].screen = screen
        items[i].position = position
        life.setItems(items)
    }

    /// Why this bowl cannot take this food (or water) now; nil when it can.
    func bowlFillProblem(_ bowlID: String, _ foodID: String) -> String? {
        guard let bowl = item(id: bowlID), let food = FoodCatalog.food(id: foodID) else { return "Chưa đặt bát" }
        if !food.isDrink, bagCount(foodID) == 0 { return "Túi hết \(food.name)" }
        var probe = bowl
        switch probe.fill(food) {
        case .filled: return nil
        case .full: return "Bát đầy rồi"
        case .otherFood:
            let other = bowl.bowl.flatMap { FoodCatalog.food(id: $0.foodID)?.name.lowercased() } ?? "món khác"
            return "Bát đang đựng \(other)"
        }
    }

    func fillBowl(_ bowlID: String, _ foodID: String) {
        guard bowlFillProblem(bowlID, foodID) == nil, let food = FoodCatalog.food(id: foodID),
              let i = items.firstIndex(where: { $0.id == bowlID }) else { return }
        if !food.isDrink {
            guard life.take(food) else { return }
            inventory = life.data.inventory
        }
        items[i].fill(food)
        saveItems()
        itemSay(bowlID, .filled(food: food.name, portions: items[i].portions))
    }

    /// The feeder's food (nil: off). What it holds of another food goes back into the bag; then it
    /// fills itself from the bag.
    func setFeederFood(_ id: String, _ foodID: String?) {
        guard let i = items.firstIndex(where: { $0.id == id }), items[i].kind == .feeder,
              items[i].feederFood != foodID else { return }
        if let held = items[i].bowl, held.foodID != foodID, let food = FoodCatalog.food(id: held.foodID) {
            for _ in 0..<held.portions { life.add(food) }
            items[i].bowl = nil
            inventory = life.data.inventory
        }
        items[i].feederFood = foodID
        if foodID == nil { saveItems(); itemSay(id, .feederOff); return }
        if !topUp(i, announce: false) { saveItems() }
        if let f = FoodCatalog.food(id: foodID ?? ""), items[i].portions > 0 {
            itemSay(id, .filled(food: f.name, portions: items[i].portions))
        }
    }

    /// An empty feeder takes its food from the bag (to the brim). True when it took some.
    @discardableResult
    private func topUp(_ i: Int, announce: Bool = true, after wait: TimeInterval = 0) -> Bool {
        guard items.indices.contains(i), items[i].feederWants > 0, let foodID = items[i].feederFood,
              let food = FoodCatalog.food(id: foodID) else { return false }
        let wanted = items[i].feederWants        // drops to 0 after the first portion
        var taken = 0
        while taken < wanted, life.take(food) {
            items[i].fill(food)
            taken += 1
        }
        guard taken > 0 else {
            itemSay(items[i].id, .bagEmpty(food: food.name), after: wait)
            return false
        }
        inventory = life.data.inventory
        saveItems()
        if announce {
            itemSay(items[i].id, .refilled(food: food.name, portions: taken, bagLeft: life.count(food.id)), after: wait)
        }
        return true
    }

    /// Food came into the bag: empty feeders waiting for it fill up again.
    private func topUpFeeders(waiting foodID: String) {
        for i in items.indices where items[i].feederFood == foodID && items[i].portions == 0 { topUp(i) }
    }

    /// `after`: wait so the bubble doesn't cover the eating cat's own.
    func itemSay(_ id: String, _ event: ItemChatter.Event, after delay: TimeInterval = 0) {
        let line = ItemChatter.line(event)
        guard !line.isEmpty else { return }
        guard delay > 0 else { onItemSay?(id, line); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.onItemSay?(id, line) }
    }

    /// A cat at the bowl takes one portion (eats or drinks): fullness and/or happiness go up. False when empty.
    func eatFromBowl(_ slot: Int, bowl bowlID: String?) -> Bool {
        guard cats.indices.contains(slot),
              let i = items.firstIndex(where: { $0.id == bowlID }) ?? items.firstIndex(where: { $0.hasFood }),
              let food = items[i].takePortion() else { return false }
        let now = Date()
        let bowlID = items[i].id
        let wait = ItemDirector.eatSeconds + 0.3
        if items[i].kind == .fountain {
            itemSay(bowlID, .fountainDrunk, after: wait)
        } else if items[i].portions > 0 {
            itemSay(bowlID, .eaten(left: items[i].portions, water: food.isDrink), after: wait)
        } else if !topUp(i, after: wait), items[i].kind != .feeder {      // a feeder says why itself
            itemSay(bowlID, .empty(water: food.isDrink), after: wait)
        }
        let catID = cats[slot].skin.id
        var needs = life.needs(for: catID, now: now)
        if food.isDrink {
            needs.apply(.drank, now: now)
            life.setNeeds(needs, for: catID)
            life.record(.drank, for: catID, now: now)
            brain(slot)?.ate(treat: false, now: now)
            say(slot, .drank, now: now)
        } else {
            _ = needs.feed(food, now: now)
            needs.apply(.ate(food), now: now)
            life.setNeeds(needs, for: catID)
            life.record(.ateFromBowl, for: catID, now: now)
            brain(slot)?.ate(treat: food.isTreat, now: now)
            say(slot, .ate(treat: food.isTreat), now: now)
        }
        saveItems()
        refresh()
        return true
    }

    func setHoldingWand(_ on: Bool) {
        let on = on && displayMode.isWalking
        guard on != holdingWand else { return }
        holdingWand = on
        onWandChange?(on)
    }

    /// A cat caught the feather: happier (once per `wandCooldown`), and it says so.
    func wandCaught(_ slot: Int) {
        let now = Date()
        userInteracted()
        if lastWandCatch[slot].map({ now.timeIntervalSince($0) >= Self.wandCooldown }) ?? true {
            lastWandCatch[slot] = now
            cheer(slot, .playedWand)
        } else {
            say(slot, .caughtFeather, now: now)
        }
    }

    private func saveItems() {
        life.setItems(items)
        onItemsChange?()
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

    func setQuizEnabled(_ on: Bool) {
        settings.quizEnabled = on
        quizEnabled = on
        if !on { cancelQuiz(now: Date()); refresh() }
    }

    func setQuizChance(_ value: Double) {
        settings.quizChance = value
        quizChance = value
    }

    func isResting(_ skin: PetSkin) -> Bool { restingCats.contains(skin.id) }

    /// Puts a cat to sleep where it is (it only wakes to react to the user) or lets it roam again.
    func setResting(_ skin: PetSkin, _ on: Bool) {
        var ids = restingCats
        if on { ids.insert(skin.id) } else { ids.remove(skin.id) }
        guard ids != restingCats else { return }
        restingCats = ids
        settings.restingCats = ids
        let now = Date()
        if on, let slot = cats.firstIndex(where: { $0.skin.id == skin.id }) {
            if quizDesk.slot == slot { cancelQuiz(now: now) }
            if feedingSlot == slot { feedingSlot = nil }
        }
        applyResting(now: now)
        refresh()
    }

    private func applyResting(now: Date) {
        for (cat, brain) in zip(cats, brains) { brain.setResting(restingCats.contains(cat.skin.id), now: now) }
    }

    // MARK: Spaced review

    /// A due word that leaves a sign is asked about this often (others: `quizChance`).
    static let reviewQuizChance = 0.8

    func setNewPerDay(_ value: Int) {
        settings.newPerDay = value
        newPerDay = value
    }

    func setRevealDelay(_ value: TimeInterval) {
        settings.revealDelay = value
        revealDelay = value
        refresh()
    }

    /// New / learning / learnt / due counts for a set.
    func reviewSummary(for set: VocabSet) -> ReviewBook.Summary {
        let book = set.fileName == selectedFileName ? review : progress.review(for: set.fileName)
        return book.summary(of: set.words.map(\.id), now: Date())
    }

    /// The dealer asks which word comes next: a due one if any; nil lets it take the next in its order.
    private func reviewPick(excluding excluded: Set<Int>) -> Int? {
        guard let d = dealer else { return nil }
        let known = d.hideKnown ? d.known : []
        var ids: [String] = []
        var index: [String: Int] = [:]
        for (i, w) in d.set.words.enumerated() where !excluded.contains(i) && !known.contains(w.id) {
            ids.append(w.id)
            index[w.id] = i
        }
        return review.pick(from: ids, now: Date()).flatMap { index[$0] }
    }

    /// A word went up on slot `i`'s sign: remember whether it was due, and count it as seen.
    private func noteDealt(_ i: Int, _ word: VocabWord?, now: Date) {
        guard dealt.indices.contains(i), dealt[i].id != word?.id else { return }
        guard let word else { dealt[i] = (nil, false); return }
        dealt[i] = (word.id, review.isDue(word.id, now: now))
        review.shown(word.id, newLimit: newPerDay, now: now)
        if let file = selectedFileName { progress.setReview(review, for: file) }
    }

    private func reviewed(_ word: VocabWord, correct: Bool, now: Date) {
        review.answered(word.id, correct: correct, now: now)
        if let file = selectedFileName { progress.setReview(review, for: file) }
    }

    func setChatterEnabled(_ on: Bool) {
        settings.chatter = on
        chatterEnabled = on
        refresh()
    }

    func setQuizSound(_ on: Bool) {
        settings.quizSound = on
        quizSound = on
    }

    func setQuizTimeout(_ value: TimeInterval) {
        settings.quizTimeout = value
        quizTimeout = value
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
        review = progress.review(for: file)
        setCelebrating(false, now: Date())
        cats.forEach { $0.wordChanged() }
        refresh()
    }

    func setPanelVisible(_ visible: Bool) {
        panelVisible = visible
        let now = Date()
        if !visible { cancelQuiz(now: now) }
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

    /// A line from a cat busy with an item (purring on the bed, scratching the post…).
    func talk(_ slot: Int, _ event: Chatter.Event) { say(slot, event) }

    /// The cat says the line for what just happened to it.
    private func say(_ slot: Int, _ event: Chatter.Event, now: Date = Date()) {
        guard chatters.indices.contains(slot) else { return }
        chatters[slot].say(event, now: now)
    }

    /// Busy or asleep cats keep quiet; so do all when chatter is off or the cats are hidden.
    private func canChat(_ slot: Int) -> Bool {
        guard chatterEnabled, panelVisible, quizDesk.slot != slot, let brain = brain(slot) else { return false }
        switch brain.state {
        case .sleepy, .quizzing, .talking, .poked: return false
        default: return true
        }
    }

    private func setCelebrating(_ on: Bool, now: Date) {
        brains.forEach { $0.setCelebrating(on, now: now) }
    }

    private func activate(_ set: VocabSet, now: Date) {
        cancelQuiz(now: now)
        selectedFileName = set.fileName
        progress.selectedSet = set.fileName
        let d = WordDealer(set: set, known: progress.known(for: set.fileName),
                           order: settings.order, hideKnown: settings.hideKnown,
                           interval: settings.interval, slotCount: cats.count,
                           startIndex: progress.position(for: set.fileName))
        review = progress.review(for: set.fileName)
        dealt = dealt.map { _ in (nil, false) }
        d.preferred = { [weak self] excluded in self?.reviewPick(excluding: excluded) }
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

    private func wordDidChange(_ slot: Int, now: Date) {
        guard cats.indices.contains(slot) else { return }
        cats[slot].wordChanged()
        brain(slot)?.wordChanged(now: now)
        setCelebrating(dealer?.isAllKnown ?? false, now: now)
        if slot == 0 { savePosition() }
        if settings.autoSpeak, quizDesk.slot != slot, let word = dealer?.word(slot) {
            speakingSlot = slot
            speaker.speak(word.speechText)
        }
    }

    /// Sometimes the word that just left the cat's sign comes back as a question. The new word
    /// waits in the dealer and shows once the quiz ends.
    private func startQuiz(_ slot: Int, about word: VocabWord, now: Date) -> Bool {
        guard quizEnabled, let d = dealer, brains.indices.contains(slot), brains[slot].state == .idle,
              quizDesk.maybeStart(slot: slot, word: word, in: d.set,
                                  chance: dealt.indices.contains(slot) && dealt[slot].wasDue
                                      ? max(quizChance, Self.reviewQuizChance) : quizChance,
                                  timeout: quizTimeout, now: now)
        else { return false }
        quizReward = nil
        quizTimeoutCounted = false
        if feedingSlot == slot { feedingSlot = nil }
        brains[slot].setQuizzing(true, now: now)
        cats[slot].wordChanged()
        if quizSound { NSSound(named: "Tink")?.play() }
        return true
    }

    private func tickQuiz(now: Date) {
        guard let slot = quizDesk.slot, let session = quizDesk.session else { return }
        session.tick(now: now)
        if session.phase == .timedOut, !quizTimeoutCounted {
            quizTimeoutCounted = true
            review.unanswered(session.quiz.word.id, now: now)   // not seen ≠ forgotten
            if let file = selectedFileName { progress.setReview(review, for: file) }
            say(slot, .timedOut, now: now)
            cheer(slot, .timedOut)
        }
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

    private func savePosition() {
        guard let d = dealer, let file = selectedFileName, let index = d.index(0) else { return }
        progress.setPosition(index, for: file)
    }

    private func updateActivity(_ slot: Int, now: Date) -> SpriteClip? {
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
            noteDealt(i, has ? d?.word(i) : nil, now: now)
            let age = has ? d?.wordAge(i, now: now) ?? 0 : 0
            cat.setMeaningShown(revealDelay <= 0 || age >= revealDelay || (has && d?.isKnown(i) == true))
            let needs = life.needs(for: cat.skin.id, now: now)
            let mood = needs.mood(at: now)
            cat.applyNeeds(mood: mood, fullness: Int(needs.fullness(at: now).rounded()),
                           happiness: Int(needs.happiness(at: now).rounded()), hungry: needs.isHungry(at: now))
            directors[i].mood = mood
            cat.setChatter(chatters[i].update(now: now, context: .init(mood: mood, hungry: needs.isHungry(at: now)),
                                              allowed: canChat(i)))
            let session = quizDesk.session(for: i)
            cat.applyQuiz(session?.quiz, phase: session?.phase,
                          remaining: Int((session?.remaining(now: now) ?? 0).rounded(.up)),
                          reward: session == nil ? nil : quizReward)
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

/// One cat's profile (Settings › Hồ sơ).
struct PetProfile {
    let skin: PetSkin
    /// On screen now.
    let isOut: Bool
    let fullness: Int
    let happiness: Int
    let mood: Mood
    let hungry: Bool
    let stats: PetStats
    let since: Date?
    let word: VocabWord?
    let state: PetState?
    /// Kept asleep (profile › Ngủ) instead of roaming free.
    let resting: Bool
}
