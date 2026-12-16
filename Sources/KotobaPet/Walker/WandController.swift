import AppKit
import QuartzCore
import KotobaCore

/// Never takes the mouse: the teaser is only drawn.
private final class PassThroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// The cat teaser while the user holds it: a string from the mouse pointer down to a feather
/// that swings behind the mouse, drawn on the overlay of the screen the mouse is on. Runs at
/// 30 fps only while held.
final class WandController {
    /// Length of the string under the pointer.
    private static let stringLength: CGFloat = 44
    /// Not moved for this long: put away.
    static let idleTimeout: TimeInterval = 60

    /// Mouse left alone for `idleTimeout`.
    var onIdle: (() -> Void)?

    private let overlays: [OverlayPanel]
    private let horizontalOnly: Bool
    private let view = PassThroughView()
    private let string = CAShapeLayer()
    private let feather = CALayer()
    private var timer: Timer?
    private var position = CGPoint.zero          // feather top, global coordinates
    private var velocity = CGVector.zero
    private var lastMouse = CGPoint(x: -1, y: -1)
    private var movedAt = Date()
    private var screen = 0

    init(overlays: [OverlayPanel], horizontalOnly: Bool) {
        self.overlays = overlays
        self.horizontalOnly = horizontalOnly
        view.wantsLayer = true
        string.strokeColor = NSColor(white: 0.85, alpha: 0.9).cgColor
        string.fillColor = nil
        string.lineWidth = 1.5
        let image = PixelIcon.image("item-wand-feather")
        feather.contents = image
        feather.magnificationFilter = .nearest
        feather.bounds = CGRect(x: 0, y: 0, width: CGFloat(image?.width ?? 12) * PixelIcon.scale,
                                height: CGFloat(image?.height ?? 13) * PixelIcon.scale)
        feather.anchorPoint = CGPoint(x: 0.5, y: 1) // hangs from its ring
        view.layer?.addSublayer(string)
        view.layer?.addSublayer(feather)
    }

    /// Where the feather hangs now, for the cats.
    var wand: Wand? {
        guard timer != nil, overlays.indices.contains(screen) else { return nil }
        let o = overlays[screen].frame
        let tip = CGPoint(x: position.x - o.minX, y: position.y - o.minY - feather.bounds.height)
        return Wand(screen: screen, point: tip, movedAt: movedAt, horizontalOnly: horizontalOnly)
    }

    func start() {
        guard timer == nil else { return }
        let mouse = NSEvent.mouseLocation
        position = CGPoint(x: mouse.x, y: mouse.y - Self.stringLength)
        velocity = .zero
        lastMouse = mouse
        movedAt = Date()
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.step() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        step()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        view.removeFromSuperview()
    }

    private func step() {
        let now = Date()
        let mouse = NSEvent.mouseLocation
        if hypot(mouse.x - lastMouse.x, mouse.y - lastMouse.y) > 1.5 {
            lastMouse = mouse
            movedAt = now
        } else if now.timeIntervalSince(movedAt) > Self.idleTimeout {
            onIdle?()
            return
        }
        // A damped spring pulls the feather under the pointer: it lags and swings.
        let target = CGPoint(x: mouse.x, y: mouse.y - Self.stringLength)
        velocity.dx = velocity.dx * 0.8 + (target.x - position.x) * 0.22
        velocity.dy = velocity.dy * 0.8 + (target.y - position.y) * 0.22
        position.x += velocity.dx
        position.y += velocity.dy

        guard let i = overlayIndex(for: mouse), let content = overlays[i].contentView else { return }
        screen = i
        if view.superview !== content || content.subviews.last !== view {
            view.frame = content.bounds
            content.addSubview(view, positioned: .above, relativeTo: nil) // over the cats
        }
        let o = overlays[i].frame
        let hand = CGPoint(x: mouse.x - o.minX, y: mouse.y - o.minY)
        let ring = CGPoint(x: position.x - o.minX, y: position.y - o.minY)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let path = CGMutablePath()
        path.move(to: hand)
        // The string sags towards where the feather swings from.
        path.addQuadCurve(to: ring, control: CGPoint(x: (hand.x + ring.x) / 2 - velocity.dx * 1.5,
                                                    y: (hand.y + ring.y) / 2 - 6))
        string.path = path
        feather.position = ring
        feather.setAffineTransform(CGAffineTransform(rotationAngle: max(-0.6, min(0.6, -velocity.dx * 0.05))))
        CATransaction.commit()
    }

    /// The overlay of the screen the mouse is over (bottom-edge strips only cover the bottom).
    private func overlayIndex(for mouse: CGPoint) -> Int? {
        overlays.firstIndex { $0.screen?.frame.contains(mouse) ?? $0.frame.contains(mouse) }
            ?? overlays.firstIndex { mouse.x >= $0.frame.minX && mouse.x < $0.frame.maxX }
    }
}
