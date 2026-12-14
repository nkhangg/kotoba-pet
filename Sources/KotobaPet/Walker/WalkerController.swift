import AppKit
import Observation
import KotobaCore

@Observable
final class WalkerState {
    var isMoving = false
    var facing: Facing = .right
    var isExpanded = false
}

/// Moves the floating panel according to a WalkPlanner (walking modes only).
/// Hover is detected by polling the mouse, because the panel ignores mouse events while walking.
final class WalkerController {
    let state = WalkerState()

    /// Each window move costs ~0.15 % CPU, so the panel moves at 12 Hz — in step with the
    /// 8 fps walk cycle; ~3 pt per step reads as pixel-art motion. (30 Hz measured ~4.5 %.)
    private static let movingFPS: Double = 12

    private let panel: FloatingPanel
    private let model: AppModel
    private let mode: DisplayMode
    private var planner: WalkPlanner!
    private var timer: Timer?
    private var fps: Double = 0
    private var hidden = false
    private var holding = false
    private var collapsedSize: CGSize = .zero
    private var movingPanel = false
    private var screenObserver: NSObjectProtocol?

    init(panel: FloatingPanel, model: AppModel, mode: DisplayMode) {
        self.panel = panel
        self.model = model
        self.mode = mode
    }

    func start() {
        collapsedSize = panel.frame.size
        planner = WalkPlanner(mode: mode, bounds: currentBounds(), start: panel.frame.origin, now: Date())
        movePanel(to: planner.position)
        panel.ignoresMouseEvents = true
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            self.planner.updateBounds(self.currentBounds())
        }
        schedule(fps: 5)
        tick()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        panel.ignoresMouseEvents = false
    }

    func setHidden(_ value: Bool) { hidden = value }

    /// Panel moved. Our own moves are ignored; user drags relocate the planner.
    func panelDidMove() {
        guard !movingPanel, planner != nil else { return }
        planner.relocate(to: panel.frame.origin, now: Date())
    }

    private func tick() {
        let now = Date()
        let mouseInside = panel.isVisible && panel.frame.contains(NSEvent.mouseLocation)
        if mouseInside != state.isExpanded {
            state.isExpanded = mouseInside
            panel.ignoresMouseEvents = !mouseInside
            if mouseInside { model.userInteracted() }
        }

        let shouldHold = mouseInside || hidden || Self.petHolds(model.petState)
        if shouldHold != holding {
            holding = shouldHold
            if shouldHold { planner.hold(now: now) } else { planner.release(now: now) }
        }

        if !state.isExpanded, panel.frame.size != collapsedSize {
            collapsedSize = panel.frame.size
            planner.updateBounds(currentBounds())
        }

        let snap = planner.tick(now: now)
        if state.isExpanded {
            keepOnScreen()
        } else {
            // Whole points only: avoids sub-pixel window moves (and redundant ones).
            let target = CGPoint(x: snap.position.x.rounded(), y: snap.position.y.rounded())
            if panel.frame.origin != target { movePanel(to: target) }
        }
        if state.isMoving != snap.isMoving { state.isMoving = snap.isMoving }
        if state.facing != snap.facing { state.facing = snap.facing }
        schedule(fps: snap.isMoving ? Self.movingFPS : 5)
    }

    private static func petHolds(_ state: PetState) -> Bool {
        switch state {
        case .sleepy, .celebrate, .talking, .happy, .poked: return true
        case .idle, .excited: return false
        }
    }

    private func currentScreen() -> NSScreen? {
        let centre = CGPoint(x: panel.frame.midX, y: panel.frame.midY)
        return NSScreen.screens.first { $0.frame.contains(centre) } ?? NSScreen.main
    }

    private func currentBounds() -> CGRect {
        guard let visible = currentScreen()?.visibleFrame else { return .zero }
        return CGRect(x: visible.minX, y: visible.minY,
                      width: max(0, visible.width - collapsedSize.width),
                      height: max(0, visible.height - collapsedSize.height))
    }

    /// The expanded card grows up/right from the cat; pull it back if it leaves the screen.
    private func keepOnScreen() {
        guard let visible = currentScreen()?.visibleFrame else { return }
        var origin = panel.frame.origin
        origin.x = min(origin.x, visible.maxX - panel.frame.width)
        origin.y = min(origin.y, visible.maxY - panel.frame.height)
        if origin != panel.frame.origin { movePanel(to: origin) }
    }

    private func movePanel(to origin: CGPoint) {
        movingPanel = true
        panel.setFrameOrigin(origin)
        movingPanel = false
    }

    private func schedule(fps wanted: Double) {
        guard wanted != fps else { return }
        fps = wanted
        timer?.invalidate()
        let t = Timer(timeInterval: 1 / wanted, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }
}
