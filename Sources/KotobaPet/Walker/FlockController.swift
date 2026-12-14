import AppKit
import Observation
import QuartzCore
import SwiftUI
import KotobaCore

@Observable
final class WalkerState {
    /// Gait and heading while moving; nil while resting.
    var motion: CatMotion?
    var facing: Facing = .right
    var isExpanded = false
    /// Size of what is actually drawn (sign + cat, or card + cat), reported by WalkerView.
    var contentSize: CGSize = .zero
    /// Clip forced by an interaction script (meow, swipe, nap…); wins over idle activities.
    var scriptClip: CatClip?
    /// Extra space under the sign so signs of nearby cats stack instead of overlapping.
    var signLift: CGFloat = 0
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
private final class CatActor {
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
        max(0, hitSize.height - CatSheet.displaySize.height - state.signLift)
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

    private let model: AppModel
    private let mode: DisplayMode
    private let overlay = OverlayPanel()
    private let social = SocialDirector()
    private var actors: [CatActor] = []
    private var timer: Timer?
    private var tickCount = 0
    private var hidden = false
    private var expandedSlot: Int?
    private var screenObserver: NSObjectProtocol?

    init(model: AppModel, mode: DisplayMode) {
        self.model = model
        self.mode = mode
        social.enabled = model.settings.enabledInteractions
    }

    func start(on screen: NSScreen?, visible: Bool) {
        layoutOverlay(on: screen ?? NSScreen.main)
        let now = Date()
        let n = model.cats.count
        for slot in 0..<n {
            let actor = CatActor(slot: slot, model: model)
            overlay.contentView?.addSubview(actor.host)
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
                start = CGPoint(x: bounds.minX + bounds.width * (CGFloat(slot) + 0.5) / CGFloat(n), y: 0)
            }
            actor.planner = WalkPlanner(mode: mode, bounds: bounds, start: start, now: now)
            actor.planner.neighbours = { [weak self, unowned actor] in
                self?.actors.filter { $0 !== actor }.map { $0.planner.target ?? $0.planner.position } ?? []
            }
            actor.host.setFrameOrigin(actor.planner.position)
            actors.append(actor)
        }

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.screensChanged() }

        setVisible(visible)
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
        overlay.orderOut(nil)
        for actor in actors { model.setWalker(actor.slot, moving: false, facing: .right) }
    }

    func setVisible(_ visible: Bool) {
        hidden = !visible
        if visible { overlay.orderFrontRegardless() } else { overlay.orderOut(nil) }
    }

    func setInteractions(_ enabled: Set<Interaction>) { social.enabled = enabled }

    // MARK: Loop

    private func tick() {
        let now = Date()
        tickCount += 1
        updateHover(now: now)
        for actor in actors { step(actor, now: now) }
        if tickCount % Self.socialEvery == 0 { runSocial(now: now) }
        stackSigns()
    }

    /// Only one cat expands at a time: the one under the mouse (the current one wins ties).
    private func updateHover(now: Date) {
        let mouse = NSEvent.mouseLocation
        let local = CGPoint(x: mouse.x - overlay.frame.minX, y: mouse.y - overlay.frame.minY)
        func contains(_ a: CatActor) -> Bool {
            overlay.isVisible && CGRect(origin: a.liveOrigin, size: a.hitSize).contains(local)
        }
        var target: Int?
        if let current = expandedSlot, contains(actors[current]) {
            target = current
        } else {
            // Topmost first: subviews are ordered back to front.
            let order = (overlay.contentView?.subviews ?? []).reversed()
            target = order.lazy.compactMap { view in self.actors.first { $0.host === view } }
                .first(where: contains)?.slot
        }
        guard target != expandedSlot else { return }
        if let old = expandedSlot {
            let a = actors[old]
            a.state.isExpanded = false
            a.planner.relocate(to: a.host.frame.origin, now: now) // the card may have been clamped
        }
        expandedSlot = target
        overlay.ignoresMouseEvents = target == nil
        if let slot = target {
            let a = actors[slot]
            a.state.isExpanded = true
            overlay.contentView?.addSubview(a.host, positioned: .above, relativeTo: nil)
            cancelScript(a)
            model.userInteracted()
        }
    }

    private func step(_ a: CatActor, now: Date) {
        if !a.state.isExpanded, a.state.contentSize != .zero, a.state.contentSize != a.collapsedSize {
            a.collapsedSize = a.state.contentSize
            a.planner.updateBounds(walkBounds(for: a))
        }

        let scriptHolds = runScript(a, now: now)
        // A scripted cat is busy: no random idle activity may start (it would hold the walk).
        let scripted = a.script != nil
        let cat = model.cats[a.slot]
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
        case .sleepy, .celebrate, .talking, .happy, .poked: return true
        case .idle, .excited: return false
        }
    }

    // MARK: Scripts

    /// Advances the actor's script; returns true while it should stand still.
    private func runScript(_ a: CatActor, now: Date) -> Bool {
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
                if !a.goToIssued {
                    a.faceOverride = nil
                    a.state.scriptClip = nil
                    a.stopAnimation(at: a.liveOrigin)
                    a.planner.relocate(to: a.host.frame.origin, now: now)
                    a.planner.goTo(p, gait: gait, now: now)
                    a.goToIssued = true
                    let speed = gait == .run ? WalkPlanner.runSpeed : WalkPlanner.speed
                    a.goToDeadline = now.addingTimeInterval(Double(hypot(p.x - a.planner.position.x,
                                                                         p.y - a.planner.position.y) / speed) + 2)
                    return false
                }
                if !a.planner.isResting && now < a.goToDeadline { return false }
                a.goToIssued = false
            }
            a.stepIndex += 1
            a.stepStarted = now
        }
        a.endScript()
        return false
    }

    private func start(_ script: Script, on a: CatActor, now: Date) {
        a.script = script
        a.stepIndex = 0
        a.stepStarted = now
        a.goToIssued = false
        a.faceOverride = nil
        if !a.holding {
            a.holding = true
            let here = a.liveOrigin
            a.stopAnimation(at: here)
            a.planner.hold(now: now)
            a.planner.relocate(to: here, now: now)
        }
    }

    /// Hovering a cat stops its interaction; its partner goes back to its own life.
    private func cancelScript(_ a: CatActor) {
        let partner = a.script?.partner
        a.endScript()
        if let p = partner, actors.indices.contains(p), actors[p].script?.partner == a.slot {
            actors[p].endScript()
        }
    }

    private func runSocial(now: Date) {
        guard actors.count > 1 else { return }
        let cats: [SocialCat] = actors.map { a in
            let cat = model.cats[a.slot]
            let info = model.activityInfo(a.slot)
            return SocialCat(id: a.slot, position: a.liveOrigin, facing: a.state.facing,
                             isMoving: a.state.motion != nil, gait: a.planner.gait,
                             legTarget: a.legTarget, legStartedAt: a.legStartedAt,
                             isFree: !a.state.isExpanded && !hidden && a.script == nil && cat.petState == .idle,
                             activity: info.name, activityStartedAt: info.start, activityEndsAt: info.end,
                             wordAge: model.wordAge(a.slot))
        }
        let scripts = social.update(cats: cats, mode: mode, bounds: socialBounds(), now: now)
        for (slot, script) in scripts.sorted(by: { $0.key < $1.key }) where actors.indices.contains(slot) {
            start(script, on: actors[slot], now: now)
        }
    }

    // MARK: Signs

    /// Signs of cats standing close together stack upward instead of overlapping.
    private func stackSigns() {
        let sorted = actors.sorted { $0.liveOrigin.x < $1.liveOrigin.x }
        var placed: [(minX: CGFloat, maxX: CGFloat, top: CGFloat)] = []
        for a in sorted {
            var lift: CGFloat = 0
            if !a.state.isExpanded {
                let x = a.liveOrigin.x, width = a.collapsedSize.width
                for p in placed where p.minX < x + width && x < p.maxX {
                    lift = max(lift, p.top + 4)
                }
                placed.append((x, x + width, lift + a.signHeight))
            }
            if abs(a.state.signLift - lift) > 0.5 { a.state.signLift = lift }
        }
    }

    // MARK: Motion

    /// Jumps the view's model frame to the target and lets Core Animation slide the layer there.
    private func animate(_ a: CatActor, to target: CGPoint, now: Date) {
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
        a.state.motion = CatMotion(gait: a.planner.gait,
                                   heading: mode == .wander ? Heading(dx: target.x - from.x, dy: target.y - from.y)
                                                            : (target.x < from.x ? .left : .right))
    }

    /// The expanded card grows up and right from the cat; keep it inside the overlay.
    private func keepInside(_ a: CatActor) {
        let origin = clamped(a, a.host.frame.origin)
        if origin != a.host.frame.origin { a.host.setFrameOrigin(origin) }
    }

    private func clamped(_ a: CatActor, _ p: CGPoint) -> CGPoint {
        let area = overlay.frame.size, size = a.hitSize
        return CGPoint(x: min(max(0, p.x), max(0, area.width - size.width)),
                       y: min(max(0, p.y), max(0, area.height - size.height)))
    }

    // MARK: Geometry

    private func layoutOverlay(on screen: NSScreen?) {
        guard let visible = screen?.visibleFrame else { return }
        let rect = mode == .wander
            ? visible
            : NSRect(x: visible.minX, y: visible.minY, width: visible.width,
                     height: min(Self.stripHeight, visible.height))
        overlay.setFrame(rect, display: false)
    }

    /// Allowed origins (overlay coordinates) for this cat's collapsed size.
    private func walkBounds(for a: CatActor) -> CGRect {
        let area = overlay.frame.size
        return CGRect(x: 0, y: 0,
                      width: max(0, area.width - a.collapsedSize.width),
                      height: mode == .wander ? max(0, area.height - a.collapsedSize.height) : 0)
    }

    /// Common area for interaction targets: fits the widest cat.
    private func socialBounds() -> CGRect {
        actors.map { walkBounds(for: $0) }.reduce(nil as CGRect?) { acc, b in
            guard let acc else { return b }
            return CGRect(x: 0, y: 0, width: min(acc.width, b.width), height: min(acc.height, b.height))
        } ?? .zero
    }

    private func screensChanged() {
        layoutOverlay(on: overlay.screen ?? NSScreen.main)
        let now = Date()
        for a in actors {
            a.stopAnimation(at: a.liveOrigin)
            a.planner.updateBounds(walkBounds(for: a))
            a.planner.relocate(to: clamped(a, a.host.frame.origin), now: now)
            a.host.setFrameOrigin(a.planner.position)
        }
    }

    // MARK: Drag (only possible while hovered, when the overlay takes mouse events)

    private func dragged(_ a: CatActor, to origin: CGPoint) {
        var p = clamped(a, origin)
        if mode == .bottomEdge { p.y = a.host.frame.minY }
        a.host.setFrameOrigin(p)
    }
}
