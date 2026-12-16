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
/// the rolling balls, and where a cat should stand to use each item. Several of a kind may be out;
/// views and balls are keyed by item id.
final class ItemController {
    let director = ItemDirector()
    /// The user dragged or put away an item (by id): scripts using it are cancelled.
    var onUserMovedItem: ((String) -> Void)?

    /// Half the visible body of a sitting cat: how far from an item's edge its centre stands.
    private static let bodyHalf: CGFloat = 18

    private let model: AppModel
    private let mode: DisplayMode
    private let overlays: [OverlayPanel]
    private var nodes: [String: ItemNodeView] = [:]
    private var balls: [String: BallPhysics] = [:]
    private var ballTimer: Timer?
    private var lastBallStep = Date()

    init(model: AppModel, mode: DisplayMode, overlays: [OverlayPanel]) {
        self.model = model
        self.mode = mode
        self.overlays = overlays
    }

    // MARK: Views

    /// Redraws every item from the model.
    func rebuild() {
        let ids = Set(model.items.map(\.id))
        for (id, node) in nodes where !ids.contains(id) {
            node.removeFromSuperview()
            nodes[id] = nil
            balls[id] = nil
        }
        for item in model.items {
            var item = item
            if !overlays.indices.contains(item.screen) {       // its screen is gone
                item.screen = 0
                item.position = defaultSpot(for: item.kind)
                model.moveItem(id: item.id, screen: 0, position: item.position)
            }
            let node = nodes[item.id] ?? makeNode(item)
            node.setImage(PixelIcon.image(PixelIcon.item(item.kind, in: item)))
            let overlay = overlays[item.screen]
            if node.superview !== overlay.contentView {
                node.removeFromSuperview()
                overlay.contentView?.addSubview(node, positioned: .below, relativeTo: nil) // under the cats
            }
            let rolling = rollingBalls.contains(item.id)
            if !rolling { node.setFrameOrigin(clamped(item.position, kind: item.kind, screen: item.screen)) }
            if item.kind == .ball, !rolling { balls[item.id] = BallPhysics(position: node.frame.origin) }
        }
        if rollingBalls.isEmpty { stopBalls() }
    }

    func stop() {
        stopBalls()
        nodes.values.forEach { $0.removeFromSuperview() }
        nodes = [:]
        balls = [:]
    }

    private func makeNode(_ item: Item) -> ItemNodeView {
        let id = item.id, kind = item.kind
        let node = ItemNodeView(image: PixelIcon.image(PixelIcon.item(kind)), scale: PixelIcon.scale(of: kind))
        node.onDrag = { [weak self, weak node] origin in
            guard let self, let node, let screen = self.screen(of: id) else { return }
            let to = self.clamped(origin, kind: kind, screen: screen)
            if kind == .ball { node.roll(to.x - node.frame.minX) }
            node.setFrameOrigin(to)
            if kind == .ball { self.balls[id] = BallPhysics(position: node.frame.origin) }
        }
        node.onDragEnd = { [weak self, weak node] in
            guard let self, let node, let screen = self.screen(of: id) else { return }
            self.model.moveItem(id: id, screen: screen, position: node.frame.origin)
            self.onUserMovedItem?(id)
        }
        node.onClick = { [weak self] in
            guard let self else { return }
            if kind == .ball { self.throwBall(id) } else { self.showMenu(id) }
        }
        node.onRightClick = { [weak self] in self?.showMenu(id) }
        nodes[id] = node
        return node
    }

    private func showMenu(_ id: String) {
        guard let node = nodes[id], let item = model.item(id: id) else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        if item.kind == .bowl {
            for food in [FoodCatalog.water] + FoodCatalog.all {
                let problem = model.bowlFillProblem(id, food.id)
                let title = (food.isDrink ? "Đổ \(food.name.lowercased())" : "Đổ \(food.name) (còn \(model.bagCount(food.id)))")
                    + (problem.map { " — \($0)" } ?? "")
                let entry = ActionItem(title) { [weak self] in self?.model.fillBowl(id, food.id) }
                entry.isEnabled = problem == nil
                if let image = PixelIcon.image(PixelIcon.food(food)) {
                    entry.image = NSImage(cgImage: image, size: NSSize(width: 16, height: 16))
                }
                menu.addItem(entry)
                if food.isDrink { menu.addItem(.separator()) }
            }
            menu.addItem(.separator())
        }
        menu.addItem(ActionItem("Cất \(item.kind.name.lowercased()) này") { [weak self] in
            self?.onUserMovedItem?(id)
            self?.model.removeItem(id: id)
        })
        menu.popUp(positioning: nil, at: CGPoint(x: node.bounds.midX, y: node.bounds.maxY), in: node)
    }

    // MARK: Geometry

    private func size(of kind: ItemKind) -> CGSize {
        guard let image = PixelIcon.image(PixelIcon.item(kind)) else { return CGSize(width: 30, height: 15) }
        let scale = PixelIcon.scale(of: kind)
        return CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
    }

    private func screen(of id: String) -> Int? {
        guard let node = nodes[id] else { return nil }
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

    /// Bottom of the home screen, one column per kind; more of a kind step to the right.
    private func defaultSpot(for kind: ItemKind, index: Int = 0) -> CGPoint {
        let width = overlays.first?.frame.width ?? 800
        let slot = CGFloat(ItemKind.allCases.firstIndex(of: kind) ?? 0)
        let x = width * 0.3 + slot * 120 + CGFloat(index) * 45
        return CGPoint(x: x.truncatingRemainder(dividingBy: max(1, width - 60)), y: 0)
    }

    func place(_ kind: ItemKind) {
        let index = model.items(of: kind).count
        model.addItem(Item(kind: kind, screen: 0, position: defaultSpot(for: kind, index: index)))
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

    /// The model's items, with the balls where they are right now.
    func liveItems() -> [Item] {
        model.items.map { item in
            guard item.kind == .ball, let b = balls[item.id] else { return item }
            var live = item
            live.position = b.position
            return live
        }
    }

    /// Where a cat (view origin; the sprite, `catWidth` wide, sits at its left edge) stands to use the
    /// item `id` (or the first of `kind` if that one is gone), and which way it faces.
    func approach(_ id: String?, kind: ItemKind, catOrigin: CGPoint,
                  catWidth: CGFloat) -> (point: CGPoint, facing: Facing)? {
        let node = id.flatMap { nodes[$0] }
            ?? model.items(of: kind).lazy.compactMap { self.nodes[$0.id] }.first
        guard let node else { return nil }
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

    // MARK: Balls

    var rollingBalls: Set<String> { Set(balls.filter { $0.value.isRolling }.keys) }

    /// Kicks the ball `id` (or the first ball if that one is gone).
    func kickBall(_ id: String?, facing: Facing) {
        guard let id = id.flatMap({ balls[$0] != nil ? $0 : nil }) ?? model.items(of: .ball).first?.id else { return }
        let dy: CGFloat = mode == .wander ? CGFloat.random(in: -0.6...0.6) : 0
        balls[id]?.kick(direction: CGVector(dx: facing == .right ? 1 : -1, dy: dy), speed: CGFloat.random(in: 150...280))
        startBalls()
    }

    private func throwBall(_ id: String) {
        let angle = mode == .wander ? CGFloat.random(in: 0..<(2 * .pi)) : (Bool.random() ? 0 : .pi)
        balls[id]?.kick(direction: CGVector(dx: cos(angle), dy: sin(angle)), speed: 320)
        director.ballThrown(id)
        startBalls()
    }

    /// 60 fps only while a ball rolls (≤ ~1.5 s each).
    private func startBalls() {
        guard ballTimer == nil, !rollingBalls.isEmpty else { return }
        lastBallStep = Date()
        let t = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in self?.stepBalls() }
        RunLoop.main.add(t, forMode: .common)
        ballTimer = t
    }

    private func stopBalls() {
        ballTimer?.invalidate()
        ballTimer = nil
    }

    private func stepBalls() {
        let now = Date()
        let dt = min(0.1, now.timeIntervalSince(lastBallStep))
        lastBallStep = now
        for (id, var b) in balls where b.isRolling {
            guard let node = nodes[id], let screen = screen(of: id) else { balls[id] = nil; continue }
            b.step(dt: dt, bounds: area(.ball, screen: screen), horizontalOnly: mode != .wander)
            balls[id] = b
            let dx = b.position.x - node.frame.minX, dy = b.position.y - node.frame.minY
            let travelled = (dx * dx + dy * dy).squareRoot()
            node.roll(dx < 0 || (dx == 0 && dy < 0) ? -travelled : travelled)
            node.setFrameOrigin(b.position)
            if !b.isRolling { model.moveItem(id: id, screen: screen, position: b.position) }
        }
        if rollingBalls.isEmpty { stopBalls() }
    }
}
