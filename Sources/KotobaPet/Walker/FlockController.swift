import AppKit
import Observation
import QuartzCore
import SwiftUI
import KotobaCore

@Observable
final class WalkerState {
    /// Gait and heading while moving; nil while resting.
    var motion: PetMotion?
    var facing: Facing = .right
    var isExpanded = false
    /// Size of what is actually drawn (sign + cat, or card + cat), reported by WalkerView.
    var contentSize: CGSize = .zero
    /// Clip forced by an interaction script (meow, swipe, nap…); wins over idle activities.
    var scriptClip: SpriteClip?
    /// Extra space under the sign so signs of nearby cats stack instead of overlapping.
    var signLift: CGFloat = 0
    /// Sitting in the box: the box's front is drawn over the cat.
    var inBox = false
}

/// Transparent, click-through window covering the walking area of one screen. The walker moves
/// *inside* it with Core Animation: smooth 60 fps at ~0 % app CPU, whereas moving a window
/// costs CPU on every step (measured: 12 Hz ≈ 2 %, 60 Hz ≈ 5 %).
final class OverlayPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        let root = NSView()
        root.wantsLayer = true
        contentView = root
    }

    override var canBecomeKey: Bool { true }
}

/// Hosts `WalkerView` at a fixed size and lets the user drag it.
final class WalkerHostView<Content: View>: NSHostingView<Content> {
    var onDrag: ((CGPoint) -> Void)?
    var onDragEnd: (() -> Void)?
    private var dragStart: (mouse: CGPoint, origin: CGPoint)?
    private var dragging = false

    override func mouseDown(with event: NSEvent) {
        dragStart = (NSEvent.mouseLocation, frame.origin)
        dragging = false
        super.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart else { return super.mouseDragged(with: event) }
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - start.mouse.x, dy = mouse.y - start.mouse.y
        if !dragging && dx * dx + dy * dy < 9 { return super.mouseDragged(with: event) }
        dragging = true
        onDrag?(CGPoint(x: start.origin.x + dx, y: start.origin.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        if dragging { onDragEnd?() }
        dragging = false
        dragStart = nil
        super.mouseUp(with: event)
    }
}

/// One cat in the flock: its view, walk planner, motion and interaction script.
private final class PetActor {
    let slot: Int
    let state = WalkerState()
    let host: WalkerHostView<WalkerView>
    var planner: WalkPlanner!
    var collapsedSize: CGSize = .zero
    var holding = false
    var animatingTo: CGPoint?
    var legStartedAt: Date?
    var legTarget: CGPoint?

    // Interaction script
    var script: Script?
    var stepIndex = 0
    var stepStarted = Date.distantPast
    var goToIssued = false
    var goToDeadline = Date.distantPast
    var faceOverride: Facing?
    /// The current step has done its one-off action (take a portion, kick).
    var stepEntered = false
    /// Where `.goToItem` is heading.
    var itemSpot: (point: CGPoint, facing: Facing)?
    /// Called whenever the script ends or is cancelled.
    var onScriptEnd: (() -> Void)?
    /// Petting: the mouse moving back and forth over the cat.
    var strokes = StrokeDetector()
    /// Where `.chaseWand` last aimed.
    var wandTarget: CGPoint?
    /// Up the cat tree: the floor spot it came from (it is put back there if the script stops).
    var aloftFloor: CGPoint?
    /// Where the current tree move ends.
    var climbTo: CGPoint?
    /// `.batYarn`: swipes that have landed so far.
    var batsDone = 0
    /// Was angry last tick: when the anger ends it stalks off away from the mouse.
    var wasAngry = false
    /// Running off in a huff: hovering doesn't open its card meanwhile.
    var sulkingUntil = Date.distantPast

    // Screens
    /// Index of the screen (overlay) the cat is on.
    var screen = 0
    /// The door behind each of `planner.exits` (same order).
    var doors: [Door] = []
    /// Sliding half out through a door; handed to the next screen at `until`.
    var crossing: (door: Door, until: Date)?

    init(slot: Int, model: AppModel) {
        self.slot = slot
        host = WalkerHostView(rootView: WalkerView(model: model, cat: model.cats[slot], walker: state))
        host.wantsLayer = true
        // Fixed size, content pinned bottom-left: expanding never resizes the view, so there is
        // no frame where new content is drawn into the old size (that showed as a jump).
        host.frame = CGRect(origin: .zero, size: WalkerView.hostSize)
        host.layoutSubtreeIfNeeded()
        collapsedSize = host.fittingSize
    }

    /// Where the walker is drawn right now (mid-animation included), in overlay coordinates.
    var liveOrigin: CGPoint {
        guard let layer = host.layer, let shown = layer.presentation() else { return host.frame.origin }
        let dx = shown.position.x - layer.position.x, dy = shown.position.y - layer.position.y
        return CGPoint(x: host.frame.minX + dx, y: host.frame.minY + dy)
    }

    /// What the mouse can touch: the drawn content (the view itself is larger and mostly empty).
    var hitSize: CGSize { state.contentSize == .zero ? collapsedSize : state.contentSize }

    /// Height of the sign alone (content minus cat minus its own lift).
    var signHeight: CGFloat {
        max(0, hitSize.height - SpriteSheet.displaySize.height - state.signLift)
    }

    func stopAnimation(at point: CGPoint) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        host.layer?.removeAnimation(forKey: "walk")
        host.setFrameOrigin(point)
        CATransaction.commit()
        animatingTo = nil
    }

    func endScript() {
        script = nil
        state.scriptClip = nil
        faceOverride = nil
        goToIssued = false
        if state.inBox { state.inBox = false }
        itemSpot = nil
        wandTarget = nil
        stepEntered = false
        onScriptEnd?()
    }
}

/// Walking modes: one click-through overlay with a cat per shown slot. Each cat walks its own
/// WalkPlanner legs; a SocialDirector makes them greet, play, nap together, follow and swap words.
/// Hover is detected by polling the mouse, because the overlay ignores mouse events while walking.
final class FlockController {
    private static let pollFPS: Double = 15
    /// Social checks every 8th tick (~2 Hz).
    private static let socialEvery = 8
    /// Tall enough for the expanded card plus the cat.
    private static let stripHeight: CGFloat = WalkerView.hostSize.height
    /// How far a cat walks in after coming through a door.
    private static let enterDistance: ClosedRange<CGFloat> = 120...400
    /// Share of legs that head for the cursor when "Quấn chủ" is on: happy cats stick closer.
    private static func lureChance(for mood: Mood) -> Double {
        switch mood {
        case .happy: return 0.7
        case .normal: return 0.5
        case .sluggish: return 0.3
        }
    }
    /// Hungry cats walk slower.
    private static let sluggishSpeed: CGFloat = 0.6

    private let model: AppModel
    private let mode: DisplayMode
    private var screens: [NSScreen] = []
    private var overlays: [OverlayPanel] = []
    private var layout = ScreenLayout(frames: [])
    private let social = SocialDirector()
    private var actors: [PetActor] = []
    private var timer: Timer?
    private var tickCount = 0
    private var hidden = false
    private var followCursor = true
    private var expandedSlot: Int?
    private var items: ItemController?
    /// The cat teaser, while the user holds it.
    private var wand: WandController?
    private let wandDirector = WandDirector()
    /// Waving the teaser counts as playing: it keeps the cats awake (at most this often).
    private var wandWokeAt = Date.distantPast
    /// The screen whose overlay takes the mouse (hovered cat or item); nil: all click through.
    private var mouseScreen: Int?
    private var screenObserver: NSObjectProtocol?

    /// Screens were added, removed or rearranged: the owner rebuilds the flock.
    var onScreensChanged: (() -> Void)?

    init(model: AppModel, mode: DisplayMode) {
        self.model = model
        self.mode = mode
        social.enabled = model.settings.enabledInteractions
        followCursor = model.followCursor
    }

    func start(on screen: NSScreen?, visible: Bool) {
        guard let home = screen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        screens = model.crossScreens ? [home] + NSScreen.screens.filter { $0 != home } : [home]
        layout = ScreenLayout(frames: screens.map(\.frame))
        overlays = screens.map { s in
            let o = OverlayPanel()
            o.setFrame(overlayRect(on: s), display: false)
            return o
        }
        let items = ItemController(model: model, mode: mode, overlays: overlays)
        self.items = items
        model.onItemsChange = { [weak self] in self?.items?.rebuild() }
        model.onPlaceItem = { [weak self] kind in self?.items?.place(kind) }
        model.onWandChange = { [weak self] on in self?.setWand(on) }

        let now = Date()
        let n = model.cats.count
        for slot in 0..<n {
            let actor = PetActor(slot: slot, model: model)
            actor.onScriptEnd = { [weak self] in
                self?.items?.director.release(cat: slot)
                self?.wandDirector.release(cat: slot, now: Date())
            }
            actor.screen = slot % screens.count
            overlays[actor.screen].contentView?.addSubview(actor.host)
            actor.host.onDrag = { [weak self, weak actor] origin in
                guard let self, let actor else { return }
                self.dragged(actor, to: origin)
            }
            actor.host.onDragEnd = { [weak actor] in
                guard let actor else { return }
                actor.planner.relocate(to: actor.host.frame.origin, now: Date())
            }
            let bounds = walkBounds(for: actor)
            let start: CGPoint
            if mode == .wander {
                start = CGPoint(x: CGFloat.random(in: bounds.minX...bounds.maxX),
                                y: CGFloat.random(in: bounds.minY...bounds.maxY))
            } else {
                // Spread the cats that share this screen.
                let here = (0..<n).filter { $0 % screens.count == actor.screen }
                let k = CGFloat(here.firstIndex(of: slot) ?? 0)
                start = CGPoint(x: bounds.minX + bounds.width * (k + 0.5) / CGFloat(here.count), y: 0)
            }
            makePlanner(for: actor, start: start, now: now)
            actor.host.setFrameOrigin(actor.planner.position)
            actors.append(actor)
        }

        items.rebuild()
        items.onUserMovedItem = { [weak self] id in
            guard let self, let director = self.items?.director else { return }
            // The cat using it, and any cat running after it.
            for a in self.actors where director.users[id] == a.slot || director.target(of: a.slot) == id {
                self.cancelScript(a)
            }
        }

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.onScreensChanged?() }

        setVisible(visible)
        setWand(model.holdingWand)
        let t = Timer(timeInterval: 1 / Self.pollFPS, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        screenObserver = nil
        for o in overlays { o.orderOut(nil) }
        items?.stop()
        items = nil
        setWand(false)
        model.onItemsChange = nil
        model.onPlaceItem = nil
        model.onWandChange = nil
        for actor in actors { model.setWalker(actor.slot, moving: false, facing: .right) }
    }

    func setVisible(_ visible: Bool) {
        hidden = !visible
        for o in overlays {
            if visible { o.orderFrontRegardless() } else { o.orderOut(nil) }
        }
    }

    func setInteractions(_ enabled: Set<Interaction>) { social.enabled = enabled }

    /// "Quấn chủ": about half of the legs head for the mouse cursor.
    func setFollowCursor(_ on: Bool) {
        followCursor = on
        for a in actors { a.planner.lureChance = on ? Self.lureChance(for: model.cats[a.slot].mood) : 0 }
    }

    // MARK: Loop

    private func tick() {
        let now = Date()
        tickCount += 1
        updateHover(now: now)
        for actor in actors { step(actor, now: now) }
        if tickCount % (Self.socialEvery / 2) == 0 { runWand(now: now) }
        if tickCount % Self.socialEvery == 0 {
            runItems(now: now)
            runSocial(now: now)
        }
        for group in groups() { stackSigns(group) }
    }

    /// Actors by screen.
    private func groups() -> [[PetActor]] {
        overlays.indices.map { i in actors.filter { $0.screen == i } }.filter { !$0.isEmpty }
    }

    /// Only one cat expands at a time: the one under the mouse (the current one wins ties).
    /// Feeds the mouse to the cat's petting detector while it is over the cat itself (not its card).
    private func stroke(_ a: PetActor, mouse: CGPoint, now: Date) {
        let o = overlays[a.screen].frame
        let local = CGPoint(x: mouse.x - o.minX, y: mouse.y - o.minY)
        guard CGRect(origin: a.liveOrigin, size: SpriteSheet.displaySize).contains(local) else {
            a.strokes.reset()
            return
        }
        if a.strokes.feed(x: local.x, now: now) { model.strokePet(a.slot) }
    }

    private func updateHover(now: Date) {
        let mouse = NSEvent.mouseLocation
        func contains(_ a: PetActor) -> Bool {
            let o = overlays[a.screen]
            let local = CGPoint(x: mouse.x - o.frame.minX, y: mouse.y - o.frame.minY)
            let cross = model.cats[a.slot].petState == .angry || now < a.sulkingUntil
            return o.isVisible && a.crossing == nil && !cross && CGRect(origin: a.liveOrigin, size: a.hitSize).contains(local)
        }
        var target: Int?
        if wand != nil {
            // Playing with the teaser: waving over cats must not open their cards.
        } else if let current = expandedSlot, contains(actors[current]) {
            target = current
        } else {
            // Topmost first: subviews are ordered back to front.
            for o in overlays where target == nil {
                let order = (o.contentView?.subviews ?? []).reversed()
                target = order.lazy.compactMap { view in self.actors.first { $0.host === view } }
                    .first(where: contains)?.slot
            }
        }
        // The overlay takes the mouse over a hovered cat, or else over an item (drag, click).
        let itemScreen = target == nil && wand == nil ? items?.hoveredScreen(at: mouse) : nil
        let wanted = target.map { actors[$0].screen } ?? itemScreen
        if wanted != mouseScreen {
            mouseScreen = wanted
            for (i, o) in overlays.enumerated() { o.ignoresMouseEvents = i != wanted }
        }
        if let slot = target ?? expandedSlot { stroke(actors[slot], mouse: mouse, now: now) }
        guard target != expandedSlot else { return }
        if let old = expandedSlot {
            let a = actors[old]
            a.state.isExpanded = false
            if model.feedingSlot == old { model.closeFeedMenu() }
            a.planner.relocate(to: a.host.frame.origin, now: now) // the card may have been clamped
        }
        expandedSlot = target
        if let slot = target {
            let a = actors[slot]
            a.state.isExpanded = true
            overlays[a.screen].contentView?.addSubview(a.host, positioned: .above, relativeTo: nil)
            if a.aloftFloor == nil { cancelScript(a) } // up the cat tree it stays put while hovered
            model.userInteracted()
        }
    }

    private func step(_ a: PetActor, now: Date) {
        if let crossing = a.crossing {
            if now >= crossing.until { handOff(a, through: crossing.door, now: now) }
            return
        }
        if !a.state.isExpanded, a.state.contentSize != .zero, a.state.contentSize != a.collapsedSize {
            a.collapsedSize = a.state.contentSize
            a.planner.updateBounds(walkBounds(for: a))
            a.planner.exits = exits(for: a)
        }

        let cat = model.cats[a.slot]
        if cat.quiz != nil, a.script != nil { cancelScript(a) } // a quiz stops any interaction
        if cat.petState == .sleepy, a.script != nil { cancelScript(a) } // put to sleep mid-play
        if cat.petState == .angry {
            if a.script != nil { cancelScript(a) }
            a.wasAngry = true
        } else if a.wasAngry {
            a.wasAngry = false
            if !hidden, cat.quiz == nil, a.crossing == nil, cat.petState != .sleepy {
                a.sulkingUntil = now.addingTimeInterval(Self.sulkSeconds)
                start(flee(a), on: a, now: now)
            }
        }
        a.planner.speedFactor = cat.mood == .sluggish ? Self.sluggishSpeed : 1
        a.planner.lureChance = followCursor ? Self.lureChance(for: cat.mood) : 0
        let scriptHolds = runScript(a, now: now)
        // A scripted cat is busy: no random idle activity may start (it would hold the walk).
        let scripted = a.script != nil
        let shouldHold = a.state.isExpanded || hidden || Self.petHolds(cat.petState)
            || (!scripted && model.activityHoldsWalk(a.slot)) || scriptHolds
        if shouldHold != a.holding {
            a.holding = shouldHold
            if shouldHold {
                let here = a.liveOrigin
                a.stopAnimation(at: here)
                a.planner.hold(now: now)
                a.planner.relocate(to: here, now: now)
            } else if !a.goToIssued {
                a.planner.release(now: now)
            }
        }

        let snap = a.planner.tick(now: now)
        if let exit = snap.exited, let i = a.planner.exits.firstIndex(of: exit) {
            startCrossing(a, through: a.doors[i], now: now)
            return
        }
        if snap.isMoving, let target = a.planner.target, target != a.animatingTo {
            animate(a, to: target, now: now)
        }
        if !snap.isMoving, a.state.motion != nil { a.state.motion = nil }
        let facing = a.faceOverride ?? snap.facing
        if a.state.facing != facing { a.state.facing = facing }
        model.setWalker(a.slot, moving: snap.isMoving || scripted, facing: snap.facing)
        if a.state.isExpanded { keepInside(a) }
    }

    private static func petHolds(_ state: PetState) -> Bool {
        switch state {
        case .sleepy, .celebrate, .talking, .happy, .poked, .quizzing, .eating, .refusing, .loved, .angry: return true
        case .idle, .excited: return false
        }
    }

    // MARK: Crossing screens

    private func makePlanner(for a: PetActor, start: CGPoint, now: Date) {
        let p = WalkPlanner(mode: mode, bounds: walkBounds(for: a), start: start, now: now)
        p.neighbours = { [weak self, unowned a] in
            self?.actors.filter { $0 !== a && $0.screen == a.screen }
                .map { $0.planner.target ?? $0.planner.position } ?? []
        }
        a.planner = p
        p.exits = exits(for: a)
        p.lure = { [weak self, unowned a] in self?.lure(for: a) }
        p.lureChance = followCursor ? Self.lureChance(for: model.cats[a.slot].mood) : 0
    }

    /// The cursor (latest position) as seen from this cat: a point on its screen, or the door
    /// toward the neighbouring screen the cursor is on.
    private func lure(for a: PetActor) -> Lure? {
        let mouse = NSEvent.mouseLocation
        guard let j = screens.firstIndex(where: { $0.frame.contains(mouse) }) else { return nil }
        if j == a.screen {
            let o = overlays[j].frame
            // Origin that would put the cat's middle under the cursor.
            return .point(CGPoint(x: mouse.x - o.minX - SpriteSheet.displaySize.width / 2,
                                  y: mouse.y - o.minY - SpriteSheet.displaySize.height / 2))
        }
        guard let i = a.doors.firstIndex(where: { $0.to == j }) else { return nil }
        return .door(a.planner.exits[i])
    }

    /// Doors of the actor's screen as planner exits (origin coordinates); fills `a.doors`.
    private func exits(for a: PetActor) -> [Exit] {
        guard overlays.count > 1 else { a.doors = []; return [] }
        let o = overlays[a.screen].frame
        let b = walkBounds(for: a)
        var doors: [Door] = []
        var exits: [Exit] = []
        for door in layout.doors(from: a.screen) {
            switch (mode, door.edge) {
            case (.bottomEdge, .left), (.bottomEdge, .right):
                doors.append(door)
                exits.append(Exit(edge: door.edge, span: 0...0))
            case (.wander, .left), (.wander, .right):
                let lo = max(b.minY, door.span.lowerBound - o.minY)
                let hi = min(b.maxY, door.span.upperBound - o.minY - a.collapsedSize.height)
                if lo <= hi { doors.append(door); exits.append(Exit(edge: door.edge, span: lo...hi)) }
            case (.wander, .top), (.wander, .bottom):
                let lo = max(b.minX, door.span.lowerBound - o.minX)
                let hi = min(b.maxX, door.span.upperBound - o.minX - a.collapsedSize.width)
                if lo <= hi { doors.append(door); exits.append(Exit(edge: door.edge, span: lo...hi)) }
            default:
                break
            }
        }
        a.doors = doors
        return exits
    }

    /// Where the cat stands half through an edge of an overlay of this size.
    private func halfOut(_ edge: KotobaCore.Edge, _ p: CGPoint, in size: CGSize) -> CGPoint {
        let w = SpriteSheet.displaySize.width, h = SpriteSheet.displaySize.height
        switch edge {
        case .right: return CGPoint(x: size.width - w / 2, y: p.y)
        case .left: return CGPoint(x: -w / 2, y: p.y)
        case .top: return CGPoint(x: p.x, y: size.height - h / 2)
        case .bottom: return CGPoint(x: p.x, y: -h / 2)
        }
    }

    /// Slide half out through the door; `handOff` moves the cat on when the slide ends.
    private func startCrossing(_ a: PetActor, through door: Door, now: Date) {
        let from = a.liveOrigin
        let to = halfOut(door.edge, from, in: overlays[a.screen].frame.size)
        animate(a, to: to, now: now)
        let seconds = Double(hypot(to.x - from.x, to.y - from.y) / a.planner.currentSpeed)
        a.crossing = (door, now.addingTimeInterval(seconds))
    }

    /// Moves the cat into the neighbouring screen, half in, and walks it inward.
    private func handOff(_ a: PetActor, through door: Door, now: Date) {
        let fromOverlay = overlays[a.screen].frame
        let here = a.liveOrigin
        let global = CGPoint(x: fromOverlay.minX + here.x, y: fromOverlay.minY + here.y)
        let gait = a.planner.gait
        a.crossing = nil
        a.screen = door.to
        let target = overlays[door.to]
        let local = CGPoint(x: global.x - target.frame.minX, y: mode == .bottomEdge ? 0 : global.y - target.frame.minY)
        let entryEdge = door.edge.opposite
        let entry = halfOut(entryEdge, local, in: target.frame.size)

        a.host.removeFromSuperview()
        target.contentView?.addSubview(a.host)
        a.stopAnimation(at: entry)
        let bounds = walkBounds(for: a)
        let inside = CGPoint(x: min(max(entry.x, bounds.minX), bounds.maxX), y: min(max(entry.y, bounds.minY), bounds.maxY))
        makePlanner(for: a, start: inside, now: now)
        let d = CGFloat.random(in: Self.enterDistance)
        var goal = inside
        switch entryEdge {
        case .left: goal.x += d
        case .right: goal.x -= d
        case .bottom: goal.y += d
        case .top: goal.y -= d
        }
        a.planner.goTo(goal, gait: gait, now: now)
        a.holding = false
    }

    // MARK: Scripts

    /// Advances the actor's script; returns true while it should stand still.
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

    private func runScript(_ a: PetActor, now: Date) -> Bool {
        guard let script = a.script else { return false }
        while a.stepIndex < script.steps.count {
            let elapsed = now.timeIntervalSince(a.stepStarted)
            switch script.steps[a.stepIndex] {
            case .face(let f):
                a.faceOverride = f
            case .swapWords(let other):
                model.swapWords(a.slot, other)
            case .wait(let s):
                if elapsed < s { return true }
            case .play(let clip, let s):
                if elapsed < s {
                    if a.state.scriptClip != clip { a.state.scriptClip = clip }
                    return true
                }
                a.state.scriptClip = nil
            case .goTo(let p, let gait):
                if walk(a, to: p, gait: gait, now: now) { return false }
            case .goToItem(let kind, let gait):
                if !a.goToIssued {
                    guard let spot = items?.approach(items?.director.target(of: a.slot), kind: kind,
                                                    catOrigin: a.liveOrigin, catWidth: SpriteSheet.displaySize.width)
                    else { break } // item gone
                    a.itemSpot = spot
                }
                if let spot = a.itemSpot, walk(a, to: spot.point, gait: gait, now: now) { return false }
                a.faceOverride = a.itemSpot?.facing
                a.itemSpot = nil
            case .eatFromBowl:
                if !a.stepEntered {
                    a.stepEntered = true
                    if !model.eatFromBowl(a.slot, bowl: items?.director.target(of: a.slot)) { break } // bowl emptied meanwhile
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
                    items?.kickBall(items?.director.target(of: a.slot), facing: f)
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
            case .chaseWand(let gait):
                guard let w = wand?.wand, elapsed < WandDirector.chaseSeconds else {
                    end(a) // put away, or it got away
                    return false
                }
                let at = feet(a)
                if WandDirector.canReach(from: at, feather: w.point, horizontalOnly: w.horizontalOnly) {
                    if a.goToIssued || a.state.motion != nil {
                        a.stopAnimation(at: a.liveOrigin)
                        a.planner.relocate(to: a.host.frame.origin, now: now)
                        a.goToIssued = false
                    }
                    a.faceOverride = w.point.x < at.x ? .left : .right
                    break
                }
                let aim = CGPoint(x: w.point.x - SpriteSheet.displaySize.width / 2, y: max(0, w.point.y - 70))
                // The feather moves: re-aim when it has gone a fair way from the last target.
                if a.goToIssued, let last = a.wandTarget, hypot(aim.x - last.x, aim.y - last.y) > 30 {
                    a.goToIssued = false
                }
                if !a.goToIssued { a.wandTarget = aim }
                _ = walk(a, to: a.wandTarget ?? aim, gait: gait, now: now)
                return false
            case .pounceWand:
                let f = a.faceOverride ?? a.state.facing
                if elapsed < WandDirector.pounceAt { show(a, SpriteAnimator.jump(f)); return true }
                if !a.stepEntered {
                    a.stepEntered = true
                    if let w = wand?.wand,
                       WandDirector.canReach(from: feet(a), feather: w.point, horizontalOnly: w.horizontalOnly) {
                        model.wandCaught(a.slot)
                    }
                }
                if elapsed < WandDirector.pounceSeconds { show(a, SpriteAnimator.swipe(f)); return true }
                a.state.scriptClip = nil
            case .scratchPost(let s):
                if !a.stepEntered {
                    a.stepEntered = true
                    if Bool.random() { model.talk(a.slot, .scratched) }
                }
                if elapsed < s { show(a, SpriteAnimator.scratchPost); return true }
                a.state.scriptClip = nil
            case .climb(let move):
                guard let spots = items?.treeSpots(items?.director.target(of: a.slot),
                                                   catWidth: SpriteSheet.displaySize.width) else {
                    end(a) // the tree was put away: back on the floor
                    return false
                }
                if !a.stepEntered {
                    a.stepEntered = true
                    if a.aloftFloor == nil { a.aloftFloor = spots.floor }
                    if move != .upToShelf { a.faceOverride = Bool.random() ? .left : .right }
                    a.climbTo = target(of: move, spots, facing: a.faceOverride ?? .right, for: a)
                    lift(a, to: a.climbTo!, duration: move.seconds, easeOut: move != .upToShelf)
                }
                if elapsed < move.seconds {
                    show(a, move == .upToShelf ? SpriteAnimator.climbPost
                                               : SpriteAnimator.jump(a.faceOverride ?? a.state.facing))
                    return true
                }
                let landed = a.climbTo ?? spots.floor
                a.stopAnimation(at: landed)
                a.state.scriptClip = nil
                switch move {
                case .upToShelf: break
                case .upToTop: model.cheer(a.slot, .climbed)
                case .down:
                    a.aloftFloor = nil
                    a.planner.relocate(to: landed, now: now)
                }
            case .batYarn(let bats):
                guard let id = items?.director.target(of: a.slot), model.item(id: id)?.hangsFrom != nil else {
                    a.state.scriptClip = nil // came loose, or taken down
                    break
                }
                let f = a.faceOverride ?? a.state.facing
                if !a.stepEntered {
                    a.stepEntered = true
                    a.batsDone = 0
                    if Bool.random() { model.talk(a.slot, .swatting) }
                }
                let i = Int(elapsed / ItemDirector.batSeconds)
                if i < bats {
                    show(a, SpriteAnimator.bat(f))
                    let into = elapsed - Double(i) * ItemDirector.batSeconds
                    if a.batsDone == i, into >= ItemDirector.batHitAt * ItemDirector.batSeconds {
                        a.batsDone = i + 1
                        if items?.batYarn(id, facing: f) == true {
                            a.state.scriptClip = nil
                            model.cheer(a.slot, .kickedBall)
                            model.talk(a.slot, .yarnFell)
                            break
                        }
                    }
                    return true
                }
                a.state.scriptClip = nil
                model.cheer(a.slot, .kickedBall)
            case .onBed(let step):
                let f = a.faceOverride ?? a.state.facing
                if !a.stepEntered {
                    a.stepEntered = true
                    // Purrs on settling into its first sleep now and then; says so when it wakes.
                    let before = a.stepIndex > 0 ? a.script.flatMap { Self.bedPose($0.steps[a.stepIndex - 1]) } : nil
                    let firstSleep = BedPose.sleeping.contains(step.pose) && !BedPose.sleeping.contains(before ?? .lieDown)
                    if firstSleep, Bool.random() { model.talk(a.slot, .purring) }
                    if step.pose == .yawn { model.talk(a.slot, .wokeUp) }
                }
                if elapsed < step.seconds { show(a, SpriteAnimator.bed(step.pose, f)); return true }
                a.state.scriptClip = nil
                if step.pose == .yawn { model.cheer(a.slot, .rested) }
            }
            a.stepIndex += 1
            a.stepStarted = now
            a.stepEntered = false
        }
        end(a)
        return false
    }

    /// Where a tree move ends; jumping down lands a little to the side it faces.
    private func target(of move: TreeMove, _ spots: (floor: CGPoint, shelf: CGPoint, top: CGPoint),
                        facing: Facing, for a: PetActor) -> CGPoint {
        switch move {
        case .upToShelf: return spots.shelf
        case .upToTop: return spots.top
        case .down:
            return clamped(a, CGPoint(x: spots.floor.x + (facing == .left ? -40 : 40), y: spots.floor.y))
        }
    }

    /// Moves the cat (not walking: climbing or jumping) over `duration`.
    private func lift(_ a: PetActor, to target: CGPoint, duration: TimeInterval, easeOut: Bool) {
        guard let layer = a.host.layer else { a.stopAnimation(at: target); return }
        let fromPosition = layer.presentation()?.position ?? layer.position
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.removeAnimation(forKey: "walk")
        a.host.setFrameOrigin(target)
        let slide = CABasicAnimation(keyPath: "position")
        slide.fromValue = NSValue(point: fromPosition)
        slide.toValue = NSValue(point: layer.position)
        slide.duration = duration
        slide.timingFunction = CAMediaTimingFunction(name: easeOut ? .easeOut : .linear)
        layer.add(slide, forKey: "walk")
        CATransaction.commit()
        a.animatingTo = nil
    }

    private static func bedPose(_ step: ScriptStep) -> BedPose? {
        if case .onBed(let b) = step { return b.pose }
        return nil
    }

    private func start(_ script: Script, on a: PetActor, now: Date) {
        a.script = script
        a.stepIndex = 0
        a.stepStarted = now
        a.goToIssued = false
        a.faceOverride = nil
        a.stepEntered = false
        a.itemSpot = nil
        if !a.holding {
            a.holding = true
            let here = a.liveOrigin
            a.stopAnimation(at: here)
            a.planner.hold(now: now)
            a.planner.relocate(to: here, now: now)
        }
    }

    /// Hovering a cat stops its interaction; its partner goes back to its own life.
    private func cancelScript(_ a: PetActor) {
        let partner = a.script?.partner
        end(a)
        if let p = partner, actors.indices.contains(p), actors[p].script?.partner == a.slot {
            end(actors[p])
        }
    }

    /// A script's walk released the planner (goTo un-holds it) while `holding` stayed true; clearing
    /// `holding` makes the next step hold it again if the cat should stand still (asleep, asked,
    /// angry…), instead of letting it slide on along the script's leg.
    private func end(_ a: PetActor) {
        if let floor = a.aloftFloor { // stopped up the cat tree: hop back down
            a.aloftFloor = nil
            a.stopAnimation(at: floor)
            a.planner.relocate(to: floor, now: Date())
        }
        a.endScript()
        a.holding = false
    }

    /// Picks up / puts away the teaser. Putting it away stops every chase.
    private func setWand(_ on: Bool) {
        if on, wand == nil, !overlays.isEmpty {
            let w = WandController(overlays: overlays, horizontalOnly: mode != .wander)
            w.onIdle = { [weak self] in self?.model.setHoldingWand(false) }
            wand = w
            w.start()
        } else if !on, let w = wand {
            w.stop()
            wand = nil
            for a in actors where a.script?.steps.contains(where: Self.isWandStep) == true { cancelScript(a) }
        }
    }

    private static func isWandStep(_ step: ScriptStep) -> Bool {
        switch step {
        case .chaseWand, .pounceWand: return true
        default: return false
        }
    }

    /// The cat's feet (centre of the sprite, bottom), overlay coordinates.
    private func feet(_ a: PetActor) -> CGPoint {
        CGPoint(x: a.liveOrigin.x + SpriteSheet.displaySize.width / 2, y: a.liveOrigin.y)
    }

    /// Sends lively cats after the teaser's feather (~4 Hz).
    private func runWand(now: Date) {
        guard let w = wand?.wand, !hidden else { return }
        if now.timeIntervalSince(w.movedAt) < 1, now.timeIntervalSince(wandWokeAt) > 5 {
            wandWokeAt = now
            model.userInteracted()
        }
        let cats: [ItemPet] = actors.map { a in
            let cat = model.cats[a.slot]
            let free = a.script == nil && cat.petState == .idle && cat.quiz == nil
                && a.crossing == nil && a.planner.exiting == nil
            return ItemPet(id: a.slot, screen: a.screen, position: feet(a), isFree: free,
                           isMoving: a.state.motion != nil, fullness: Double(cat.fullness), mood: cat.mood,
                           activity: nil, activityStartedAt: nil)
        }
        for (slot, script) in wandDirector.update(cats: cats, wand: w, now: now).sorted(by: { $0.key < $1.key })
        where actors.indices.contains(slot) {
            start(script, on: actors[slot], now: now)
        }
    }

    /// Sends free cats to items (before social: items come first).
    private func runItems(now: Date) {
        guard let items, !hidden else { return }
        items.tickBubbles(now: now)
        let cats: [ItemPet] = actors.map { a in
            let cat = model.cats[a.slot]
            let info = model.activityInfo(a.slot)
            let available = !a.state.isExpanded && a.script == nil && cat.quiz == nil
                && a.crossing == nil && a.planner.exiting == nil
            let dozing = available && cat.petState == .sleepy && !model.isResting(cat.skin)
            return ItemPet(id: a.slot, screen: a.screen, position: a.liveOrigin,
                           isFree: available && cat.petState == .idle,
                           isMoving: a.state.motion != nil, fullness: Double(cat.fullness), mood: cat.mood,
                           activity: info.name, activityStartedAt: info.start, isDozing: dozing)
        }
        let scripts = items.director.update(cats: cats, items: items.liveItems(),
                                            rollingBalls: items.rollingBalls, now: now)
        for (slot, script) in scripts.sorted(by: { $0.key < $1.key }) where actors.indices.contains(slot) {
            if model.cats[slot].petState == .sleepy { model.wake(slot) } // hungry: up for the bowl
            start(script, on: actors[slot], now: now)
        }
    }

    /// Interactions happen between cats on the same screen.
    private func runSocial(now: Date) {
        for group in groups() where group.count > 1 {
            let cats: [SocialPet] = group.map { a in
                let cat = model.cats[a.slot]
                let info = model.activityInfo(a.slot)
                let free = !a.state.isExpanded && !hidden && a.script == nil && cat.petState == .idle
                    && cat.quiz == nil && a.crossing == nil && a.planner.exiting == nil && cat.mood != .sluggish
                return SocialPet(id: a.slot, position: a.liveOrigin, facing: a.state.facing,
                                 isMoving: a.state.motion != nil, gait: a.planner.gait,
                                 legTarget: a.legTarget, legStartedAt: a.legStartedAt,
                                 isFree: free,
                                 activity: info.name, activityStartedAt: info.start, activityEndsAt: info.end,
                                 wordAge: model.wordAge(a.slot))
            }
            let scripts = social.update(cats: cats, mode: mode, bounds: socialBounds(group), now: now)
            for (slot, script) in scripts.sorted(by: { $0.key < $1.key }) where actors.indices.contains(slot) {
                start(script, on: actors[slot], now: now)
            }
        }
    }

    // MARK: Signs

    /// Signs of cats standing close together stack upward instead of overlapping.
    private func stackSigns(_ group: [PetActor]) {
        let shown = group.filter { !$0.state.isExpanded }
        let lifts = SignStacker.lifts(shown.map {
            SignStacker.Item(id: $0.slot, origin: $0.liveOrigin, width: $0.collapsedSize.width,
                             signHeight: $0.signHeight, pinned: model.cats[$0.slot].quiz != nil)
        }, catHeight: SpriteSheet.displaySize.height, maxHeight: WalkerView.hostSize.height)
        for a in group {
            let lift = lifts[a.slot] ?? 0
            if abs(a.state.signLift - lift) > 0.5 { a.state.signLift = lift }
        }
        // A quiz card stays readable on top of other signs (a hovered cat still comes first).
        if expandedSlot.map({ slot in !group.contains { $0.slot == slot } }) ?? true,
           let asking = group.first(where: { model.cats[$0.slot].quiz != nil }),
           let content = asking.host.superview, content.subviews.last !== asking.host {
            content.addSubview(asking.host, positioned: .above, relativeTo: nil)
        }
    }

    // MARK: Motion

    /// Jumps the view's model frame to the target and lets Core Animation slide the layer there.
    private func animate(_ a: PetActor, to target: CGPoint, now: Date) {
        guard let layer = a.host.layer else { return }
        let from = a.liveOrigin
        let distance = hypot(target.x - from.x, target.y - from.y)
        let fromPosition = layer.presentation()?.position ?? layer.position
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        a.host.setFrameOrigin(target)
        let slide = CABasicAnimation(keyPath: "position")
        slide.fromValue = NSValue(point: fromPosition)
        slide.toValue = NSValue(point: layer.position)
        slide.duration = Double(distance / a.planner.currentSpeed)
        slide.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.add(slide, forKey: "walk")
        CATransaction.commit()
        a.animatingTo = target
        if !a.goToIssued {
            a.legStartedAt = now
            a.legTarget = target
        }
        a.state.motion = PetMotion(gait: a.planner.gait,
                                   heading: mode == .wander ? Heading(dx: target.x - from.x, dy: target.y - from.y)
                                                            : (target.x < from.x ? .left : .right))
    }

    /// The expanded card grows up and right from the cat; keep it inside its overlay.
    private func keepInside(_ a: PetActor) {
        let origin = clamped(a, a.host.frame.origin)
        if origin != a.host.frame.origin { a.host.setFrameOrigin(origin) }
    }

    private func clamped(_ a: PetActor, _ p: CGPoint) -> CGPoint {
        let area = overlays[a.screen].frame.size, size = a.hitSize
        return CGPoint(x: min(max(0, p.x), max(0, area.width - size.width)),
                       y: min(max(0, p.y), max(0, area.height - size.height)))
    }

    // MARK: Geometry

    private func overlayRect(on screen: NSScreen) -> NSRect {
        let visible = screen.visibleFrame
        return mode == .wander
            ? visible
            : NSRect(x: visible.minX, y: visible.minY, width: visible.width,
                     height: min(Self.stripHeight, visible.height))
    }

    /// Allowed origins (overlay coordinates) for this cat's collapsed size on its screen.
    /// How long an angry cat ignores the mouse (its card stays shut) while it runs off.
    private static let sulkSeconds: TimeInterval = 4

    /// Angry cat: run 200–300 pt away from the mouse (sideways; also up/down when wandering).
    private func flee(_ a: PetActor) -> Script {
        let o = overlays[a.screen].frame
        let mouse = NSEvent.mouseLocation
        let me = CGPoint(x: a.liveOrigin.x + SpriteSheet.displaySize.width / 2, y: a.liveOrigin.y)
        let dx = me.x - (mouse.x - o.minX), dy = me.y - (mouse.y - o.minY)
        let len = max(1, (dx * dx + dy * dy).squareRoot())
        let dist = CGFloat.random(in: 200...300)
        let b = walkBounds(for: a)
        var to = CGPoint(x: a.liveOrigin.x + (dx >= 0 ? 1 : -1) * dist, y: a.liveOrigin.y)
        if mode == .wander { to = CGPoint(x: a.liveOrigin.x + dx / len * dist, y: a.liveOrigin.y + dy / len * dist) }
        if to.x < b.minX || to.x > b.maxX {   // a wall that way: run the other way
            to.x = a.liveOrigin.x - (to.x - a.liveOrigin.x)
        }
        to = CGPoint(x: min(max(to.x, b.minX), b.maxX), y: min(max(to.y, b.minY), b.maxY))
        return Script(kind: nil, partner: nil, steps: [.goTo(to, .run), .face(to.x >= a.liveOrigin.x ? .left : .right)])
    }

    private func walkBounds(for a: PetActor) -> CGRect {
        let area = overlays[a.screen].frame.size
        return CGRect(x: 0, y: 0,
                      width: max(0, area.width - a.collapsedSize.width),
                      height: mode == .wander ? max(0, area.height - a.collapsedSize.height) : 0)
    }

    /// Common area for interaction targets: fits the widest cat of the group.
    private func socialBounds(_ group: [PetActor]) -> CGRect {
        group.map { walkBounds(for: $0) }.reduce(nil as CGRect?) { acc, b in
            guard let acc else { return b }
            return CGRect(x: 0, y: 0, width: min(acc.width, b.width), height: min(acc.height, b.height))
        } ?? .zero
    }

    // MARK: Drag (only possible while hovered, when the overlay takes mouse events)

    private func dragged(_ a: PetActor, to origin: CGPoint) {
        var p = clamped(a, origin)
        if mode == .bottomEdge { p.y = a.host.frame.minY }
        a.host.setFrameOrigin(p)
    }
}
