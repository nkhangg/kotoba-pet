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

/// Walking modes: owns the overlay and slides the walker view along WalkPlanner legs.
/// Hover is detected by polling the mouse, because the overlay ignores mouse events while walking.
final class WalkerController {
    let state = WalkerState()

    private static let pollFPS: Double = 15
    /// Tall enough for the expanded card plus the cat.
    private static let stripHeight: CGFloat = WalkerView.hostSize.height

    private let model: AppModel
    private let mode: DisplayMode
    private let overlay = OverlayPanel()
    private var host: WalkerHostView<WalkerView>!
    private var planner: WalkPlanner!
    private var timer: Timer?
    private var hidden = false
    private var holding = false
    private var animatingTo: CGPoint?
    private var collapsedSize: CGSize = .zero
    private var screenObserver: NSObjectProtocol?

    init(model: AppModel, mode: DisplayMode) {
        self.model = model
        self.mode = mode
    }

    func start(on screen: NSScreen?, visible: Bool) {
        host = WalkerHostView(rootView: WalkerView(model: model, cat: model.cats[0], walker: state))
        host.wantsLayer = true
        // Fixed size, content pinned bottom-left: expanding never resizes the view, so there is
        // no frame where new content is drawn into the old size (that showed as a jump).
        host.frame = CGRect(origin: .zero, size: WalkerView.hostSize)
        overlay.contentView?.addSubview(host)
        host.layoutSubtreeIfNeeded()
        collapsedSize = host.fittingSize
        host.onDrag = { [weak self] origin in self?.dragged(to: origin) }
        host.onDragEnd = { [weak self] in self?.dragEnded() }

        layoutOverlay(on: screen ?? NSScreen.main)
        let bounds = walkBounds()
        let start = mode == .wander ? CGPoint(x: bounds.midX, y: bounds.midY) : CGPoint(x: bounds.maxX, y: 0)
        planner = WalkPlanner(mode: mode, bounds: bounds, start: start, now: Date())
        host.setFrameOrigin(planner.position)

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
        model.setWalker(0, moving: false, facing: .right) // corner mode: sit facing the card
    }

    func setVisible(_ visible: Bool) {
        hidden = !visible
        if visible { overlay.orderFrontRegardless() } else { overlay.orderOut(nil) }
    }

    // MARK: Loop

    private func tick() {
        let now = Date()
        let mouse = NSEvent.mouseLocation
        let local = CGPoint(x: mouse.x - overlay.frame.minX, y: mouse.y - overlay.frame.minY)
        if !state.isExpanded, state.contentSize != .zero, state.contentSize != collapsedSize {
            collapsedSize = state.contentSize
            planner.updateBounds(walkBounds())
        }
        let inside = overlay.isVisible && CGRect(origin: liveOrigin, size: hitSize).contains(local)

        let shouldHold = inside || hidden || Self.petHolds(model.cats[0].petState) || model.activityHoldsWalk(0)
        if shouldHold != holding {
            holding = shouldHold
            if shouldHold {
                let here = liveOrigin
                stopAnimation(at: here)
                planner.hold(now: now)
                planner.relocate(to: here, now: now)
            } else {
                planner.release(now: now)
            }
        }

        if inside != state.isExpanded {
            state.isExpanded = inside
            overlay.ignoresMouseEvents = !inside
            if inside {
                model.userInteracted()
            } else {
                planner.relocate(to: host.frame.origin, now: now) // the card may have been clamped
            }
        }

        let snap = planner.tick(now: now)
        if snap.isMoving, let target = planner.target, target != animatingTo {
            animate(to: target)
        }
        if !snap.isMoving, state.motion != nil { state.motion = nil }
        if state.facing != snap.facing { state.facing = snap.facing }
        model.setWalker(0, moving: snap.isMoving, facing: snap.facing)
        if state.isExpanded { keepInside() }
    }

    private static func petHolds(_ state: PetState) -> Bool {
        switch state {
        case .sleepy, .celebrate, .talking, .happy, .poked: return true
        case .idle, .excited: return false
        }
    }

    // MARK: Motion

    /// Where the walker is drawn right now (mid-animation included), in overlay coordinates.
    private var liveOrigin: CGPoint {
        guard let layer = host.layer, let shown = layer.presentation() else { return host.frame.origin }
        let dx = shown.position.x - layer.position.x, dy = shown.position.y - layer.position.y
        return CGPoint(x: host.frame.minX + dx, y: host.frame.minY + dy)
    }

    /// Jumps the view's model frame to the target and lets Core Animation slide the layer there.
    private func animate(to target: CGPoint) {
        guard let layer = host.layer else { return }
        let from = liveOrigin
        let distance = hypot(target.x - from.x, target.y - from.y)
        let fromPosition = layer.presentation()?.position ?? layer.position
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        host.setFrameOrigin(target)
        let slide = CABasicAnimation(keyPath: "position")
        slide.fromValue = NSValue(point: fromPosition)
        slide.toValue = NSValue(point: layer.position)
        slide.duration = Double(distance / planner.currentSpeed)
        slide.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.add(slide, forKey: "walk")
        CATransaction.commit()
        animatingTo = target
        state.motion = CatMotion(gait: planner.gait,
                                 heading: mode == .wander ? Heading(dx: target.x - from.x, dy: target.y - from.y)
                                                          : (target.x < from.x ? .left : .right))
    }

    private func stopAnimation(at point: CGPoint) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        host.layer?.removeAnimation(forKey: "walk")
        host.setFrameOrigin(point)
        CATransaction.commit()
        animatingTo = nil
    }

    /// What the mouse can touch: the drawn content (the view itself is larger and mostly empty).
    private var hitSize: CGSize {
        state.contentSize == .zero ? collapsedSize : state.contentSize
    }

    /// The expanded card grows up and right from the cat; keep it inside the overlay.
    private func keepInside() {
        let origin = clamped(host.frame.origin)
        if origin != host.frame.origin { host.setFrameOrigin(origin) }
    }

    private func clamped(_ p: CGPoint) -> CGPoint {
        let area = overlay.frame.size, size = hitSize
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

    /// Allowed walker origins (overlay coordinates) for the collapsed size.
    private func walkBounds() -> CGRect {
        let area = overlay.frame.size
        return CGRect(x: 0, y: 0,
                      width: max(0, area.width - collapsedSize.width),
                      height: mode == .wander ? max(0, area.height - collapsedSize.height) : 0)
    }

    private func screensChanged() {
        layoutOverlay(on: overlay.screen ?? NSScreen.main)
        stopAnimation(at: liveOrigin)
        planner.updateBounds(walkBounds())
        planner.relocate(to: clamped(host.frame.origin), now: Date())
        host.setFrameOrigin(planner.position)
    }

    // MARK: Drag (only possible while hovered, when the overlay takes mouse events)

    private func dragged(to origin: CGPoint) {
        var p = clamped(origin)
        if mode == .bottomEdge { p.y = host.frame.minY }
        host.setFrameOrigin(p)
    }

    private func dragEnded() {
        planner.relocate(to: host.frame.origin, now: Date())
    }
}
