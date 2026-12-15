import AppKit
import QuartzCore
import KotobaCore

/// One placed item on an overlay: a pixel picture the user can drag, click and right-click.
final class ItemNodeView: NSView {
    var onDrag: ((CGPoint) -> Void)?
    var onDragEnd: (() -> Void)?
    var onClick: (() -> Void)?
    var onRightClick: (() -> Void)?
    private var dragStart: (mouse: CGPoint, origin: CGPoint)?
    private var dragging = false

    init(image: CGImage?, scale: CGFloat) {
        let size = CGSize(width: CGFloat(image?.width ?? 16) * scale,
                          height: CGFloat(image?.height ?? 16) * scale)
        super.init(frame: CGRect(origin: .zero, size: size))
        wantsLayer = true
        // The picture lives on a sublayer so it can spin about its centre (AppKit owns the view layer's transform).
        art.frame = CGRect(origin: .zero, size: size)
        art.contents = image
        art.magnificationFilter = .nearest
        art.contentsGravity = .resize
        art.actions = ["transform": NSNull(), "contents": NSNull()]
        layer?.addSublayer(art)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    private let art = CALayer()
    private var angle: CGFloat = 0

    func setImage(_ image: CGImage?) { art.contents = image }

    /// Turns the picture as if it rolled `distance` points (positive: to the right, so clockwise).
    func roll(_ distance: CGFloat) {
        let radius = max(1, bounds.width / 2)
        angle = (angle - distance / radius).truncatingRemainder(dividingBy: 2 * .pi)
        art.setAffineTransform(CGAffineTransform(rotationAngle: angle))
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        dragStart = (NSEvent.mouseLocation, frame.origin)
        dragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart else { return }
        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - start.mouse.x, dy = mouse.y - start.mouse.y
        if !dragging && dx * dx + dy * dy < 9 { return }
        dragging = true
        onDrag?(CGPoint(x: start.origin.x + dx, y: start.origin.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        if dragging { onDragEnd?() } else { onClick?() }
        dragging = false
        dragStart = nil
    }

    override func rightMouseDown(with event: NSEvent) { onRightClick?() }
}

/// The items of the walking modes: their views on the flock's overlays, dragging and clicking,
/// the rolling ball, and where a cat should stand to use each one.
final class ItemController {
    let director = ItemDirector()
    /// The user dragged or put away an item: scripts using it are cancelled.
    var onUserMovedItem: ((ItemKind) -> Void)?

    /// Half the visible body of a sitting cat: how far from an item's edge its centre stands.
    private static let bodyHalf: CGFloat = 18

    private let model: AppModel
    private let mode: DisplayMode
    private let overlays: [OverlayPanel]
    private var nodes: [ItemKind: ItemNodeView] = [:]
    private var ball: BallPhysics?
    private var ballTimer: Timer?
    private var lastBallStep = Date()

    init(model: AppModel, mode: DisplayMode, overlays: [OverlayPanel]) {
        self.model = model
        self.mode = mode
        self.overlays = overlays
    }

    // MARK: Views

    /// Redraws every item from the model (cheap: at most four views).
    func rebuild() {
        for (kind, node) in nodes where !model.isPlaced(kind) {
            node.removeFromSuperview()
            nodes[kind] = nil
            if kind == .ball { stopBall(); ball = nil }
        }
        for item in model.items {
            var item = item
            if !overlays.indices.contains(item.screen) {       // its screen is gone
                item.screen = 0
                item.position = defaultSpot(for: item.kind)
                model.moveItem(item.kind, screen: 0, position: item.position)
            }
            let node = nodes[item.kind] ?? makeNode(item.kind)
            node.setImage(PixelIcon.image(PixelIcon.item(item.kind, in: item)))
            let overlay = overlays[item.screen]
            if node.superview !== overlay.contentView {
                node.removeFromSuperview()
                overlay.contentView?.addSubview(node, positioned: .below, relativeTo: nil) // under the cats
            }
            if item.kind != .ball || !isBallRolling {
                node.setFrameOrigin(clamped(item.position, kind: item.kind, screen: item.screen))
            }
            if item.kind == .ball, !isBallRolling { ball = BallPhysics(position: node.frame.origin) }
        }
    }

    func stop() {
        stopBall()
        nodes.values.forEach { $0.removeFromSuperview() }
        nodes = [:]
    }

    private func makeNode(_ kind: ItemKind) -> ItemNodeView {
        let node = ItemNodeView(image: PixelIcon.image(PixelIcon.item(kind)), scale: PixelIcon.scale(of: kind))
        node.onDrag = { [weak self, weak node] origin in
            guard let self, let node, let screen = self.screen(of: kind) else { return }
            let to = self.clamped(origin, kind: kind, screen: screen)
            if kind == .ball { node.roll(to.x - node.frame.minX) }
            node.setFrameOrigin(to)
            if kind == .ball {
                self.stopBall()
                self.ball = BallPhysics(position: node.frame.origin)
            }
        }
        node.onDragEnd = { [weak self, weak node] in
            guard let self, let node, let screen = self.screen(of: kind) else { return }
            self.model.moveItem(kind, screen: screen, position: node.frame.origin)
            self.onUserMovedItem?(kind)
        }
        node.onClick = { [weak self] in
            guard let self else { return }
            if kind == .ball { self.throwBall() } else { self.showMenu(kind) }
        }
        node.onRightClick = { [weak self] in self?.showMenu(kind) }
        nodes[kind] = node
        return node
    }

    private func showMenu(_ kind: ItemKind) {
        guard let node = nodes[kind] else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        if kind == .bowl {
            for food in FoodCatalog.all {
                let problem = model.bowlFillProblem(food.id)
                let title = "Đổ \(food.name) (còn \(model.bagCount(food.id)))" + (problem.map { " — \($0)" } ?? "")
                let item = ActionItem(title) { [weak self] in self?.model.fillBowl(food.id) }
                item.isEnabled = problem == nil
                if let image = PixelIcon.image(PixelIcon.food(food)) {
                    item.image = NSImage(cgImage: image, size: NSSize(width: 16, height: 16))
                }
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }
        menu.addItem(ActionItem("Cất \(kind.name.lowercased())") { [weak self] in
            self?.onUserMovedItem?(kind)
            self?.model.removeItem(kind)
        })
        menu.popUp(positioning: nil, at: CGPoint(x: node.bounds.midX, y: node.bounds.maxY), in: node)
    }

    // MARK: Geometry

    private func size(of kind: ItemKind) -> CGSize {
        nodes[kind]?.frame.size ?? CGSize(width: 30, height: 15)
    }

    private func screen(of kind: ItemKind) -> Int? {
        guard let node = nodes[kind] else { return nil }
        return overlays.firstIndex { $0.contentView === node.superview }
    }

    private func area(_ kind: ItemKind, screen: Int) -> CGRect {
        let o = overlays[screen].frame.size, s = size(of: kind)
        return CGRect(x: 0, y: 0, width: max(0, o.width - s.width),
                      height: mode == .wander ? max(0, o.height - s.height) : 0)
    }

    private func clamped(_ p: CGPoint, kind: ItemKind, screen: Int) -> CGPoint {
        let a = area(kind, screen: screen)
        return CGPoint(x: min(max(p.x, a.minX), a.maxX), y: mode == .wander ? min(max(p.y, a.minY), a.maxY) : 0)
    }

    /// Bottom of the home screen, spread out so items don't land on each other.
    private func defaultSpot(for kind: ItemKind) -> CGPoint {
        let width = overlays.first?.frame.width ?? 800
        let slot = CGFloat(ItemKind.allCases.firstIndex(of: kind) ?? 0)
        return CGPoint(x: width * 0.3 + slot * 120, y: 0)
    }

    func place(_ kind: ItemKind) {
        model.addItem(Item(kind: kind, screen: 0, position: defaultSpot(for: kind)))
    }

    /// Screen index of the item under the mouse (global coordinates), if any.
    func hoveredScreen(at mouse: CGPoint) -> Int? {
        for node in nodes.values {
            guard let i = overlays.firstIndex(where: { $0.contentView === node.superview }) else { continue }
            let o = overlays[i].frame
            if node.frame.offsetBy(dx: o.minX, dy: o.minY).contains(mouse) { return i }
        }
        return nil
    }

    /// The model's items, with the ball where it is right now.
    func liveItems() -> [Item] {
        model.items.map { item in
            guard item.kind == .ball, let b = ball else { return item }
            var live = item
            live.position = b.position
            return live
        }
    }

    /// Where a cat (view origin; the sprite, `catWidth` wide, sits at its left edge) stands to use the item,
    /// and which way it faces.
    func approach(_ kind: ItemKind, catOrigin: CGPoint, catWidth: CGFloat) -> (point: CGPoint, facing: Facing)? {
        guard let node = nodes[kind] else { return nil }
        let r = node.frame
        let center = catOrigin.x + catWidth / 2
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x - catWidth / 2, y: y) }
        switch kind {
        case .bowl, .ball:
            let fromLeft = center < r.midX
            return (at(fromLeft ? r.minX - Self.bodyHalf : r.maxX + Self.bodyHalf, r.minY), fromLeft ? .right : .left)
        case .bed:
            return (at(r.midX, r.minY + 2), center < r.midX ? .right : .left)
        case .box:
            return (at(r.midX, r.minY), .right)
        }
    }

    // MARK: Ball

    var isBallRolling: Bool { ball?.isRolling ?? false }

    func kickBall(facing: Facing) {
        let dy: CGFloat = mode == .wander ? CGFloat.random(in: -0.6...0.6) : 0
        ball?.kick(direction: CGVector(dx: facing == .right ? 1 : -1, dy: dy), speed: CGFloat.random(in: 150...280))
        startBall()
    }

    private func throwBall() {
        let angle = mode == .wander ? CGFloat.random(in: 0..<(2 * .pi)) : (Bool.random() ? 0 : .pi)
        ball?.kick(direction: CGVector(dx: cos(angle), dy: sin(angle)), speed: 320)
        director.ballThrown()
        startBall()
    }

    /// 60 fps only while the ball rolls (≤ ~1.5 s).
    private func startBall() {
        guard ballTimer == nil, isBallRolling else { return }
        lastBallStep = Date()
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.stepBall() }
        RunLoop.main.add(t, forMode: .common)
        ballTimer = t
    }

    private func stopBall() {
        ballTimer?.invalidate()
        ballTimer = nil
    }

    private func stepBall() {
        guard var b = ball, let node = nodes[.ball], let screen = screen(of: .ball) else { return stopBall() }
        let now = Date()
        b.step(dt: min(0.1, now.timeIntervalSince(lastBallStep)), bounds: area(.ball, screen: screen),
               horizontalOnly: mode != .wander)
        lastBallStep = now
        ball = b
        let dx = b.position.x - node.frame.minX, dy = b.position.y - node.frame.minY
        let travelled = (dx * dx + dy * dy).squareRoot()
        node.roll(dx < 0 || (dx == 0 && dy < 0) ? -travelled : travelled)
        node.setFrameOrigin(b.position)
        if !b.isRolling {
            stopBall()
            model.moveItem(.ball, screen: screen, position: b.position)
        }
    }
}
