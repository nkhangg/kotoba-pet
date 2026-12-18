import AppKit
import QuartzCore
import SwiftUI
import KotobaCore

/// A bowl's or feeder's speech bubble; never takes the mouse.
private final class ItemBubbleView: NSHostingView<SpeechBubble> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// A ball hanging on a string under the cat tree's shelf. The string and ball swing together about
/// the top of the string; never takes the mouse.
private final class YarnHangerView: NSView {
    static let ballScale: CGFloat = PixelIcon.scale * 1.5
    let stringLength: CGFloat
    private let pendulum = CALayer()

    init(stringLength: CGFloat) {
        self.stringLength = stringLength
        let ball = PixelIcon.image(PixelIcon.item(.ball))
        let side = CGFloat(ball?.width ?? 10) * Self.ballScale
        let height = stringLength + side
        // Wide enough that the swing never leaves the view.
        super.init(frame: CGRect(x: 0, y: 0, width: height * 2, height: height))
        wantsLayer = true
        pendulum.anchorPoint = CGPoint(x: 0.5, y: 1)
        pendulum.bounds = CGRect(x: 0, y: 0, width: side, height: height)
        pendulum.position = CGPoint(x: bounds.midX, y: bounds.maxY)
        let string = CALayer()
        string.backgroundColor = NSColor(red: 0.54, green: 0.44, blue: 0.38, alpha: 1).cgColor
        string.frame = CGRect(x: side / 2 - 0.75, y: side - 2, width: 1.5, height: stringLength + 2)
        let art = CALayer()
        art.contents = ball
        art.magnificationFilter = .nearest
        art.contentsGravity = .resize
        art.frame = CGRect(x: 0, y: 0, width: side, height: side)
        pendulum.addSublayer(string)
        pendulum.addSublayer(art)
        layer?.addSublayer(pendulum)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Where the top of the string goes.
    func hang(at anchor: CGPoint) { setFrameOrigin(CGPoint(x: anchor.x - bounds.midX, y: anchor.y - bounds.height)) }

    /// Centre of the ball, in the superview's coordinates.
    var ballCenter: CGPoint { CGPoint(x: frame.midX, y: frame.minY + ballSide / 2) }
    var ballSide: CGFloat { bounds.height - stringLength }

    /// Swings away from a paw coming from the left (`toRight`) or the right, and settles.
    func swing(toRight: Bool) {
        let a: CGFloat = toRight ? -0.55 : 0.55
        let k = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        k.values = [0, a, -a * 0.6, a * 0.35, -a * 0.15, 0]
        k.keyTimes = [0, 0.18, 0.42, 0.64, 0.84, 1]
        k.duration = 1.4
        k.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: 5)
        pendulum.add(k, forKey: "swing")
    }
}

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
    private var bubbles: [String: (view: ItemBubbleView, until: Date)] = [:]
    /// Balls hanging from cat trees, by ball id.
    private var hangers: [String: YarnHangerView] = [:]
    /// When each bowl / feeder last spoke (for reminders).
    private var lastSaid: [String: Date] = [:]

    init(model: AppModel, mode: DisplayMode, overlays: [OverlayPanel]) {
        self.model = model
        self.mode = mode
        self.overlays = overlays
        model.onItemSay = { [weak self] id, line in self?.say(id, line) }
    }

    // MARK: Bubbles

    /// Shows `line` over the item for `ItemChatter.bubbleSeconds`.
    func say(_ id: String, _ line: String, now: Date = Date()) {
        guard let node = nodes[id], let overlay = node.superview else { return }
        bubbles[id]?.view.removeFromSuperview()
        let view = ItemBubbleView(rootView: SpeechBubble(text: line))
        view.setFrameSize(view.fittingSize)
        overlay.addSubview(view, positioned: .above, relativeTo: nil)
        bubbles[id] = (view, now.addingTimeInterval(ItemChatter.bubbleSeconds))
        lastSaid[id] = now
        placeBubble(id)
    }

    private func placeBubble(_ id: String) {
        guard let b = bubbles[id], let node = nodes[id], let overlay = node.superview else { return }
        let size = b.view.frame.size
        let x = min(max(0, node.frame.midX - 12), max(0, overlay.bounds.width - size.width))
        let y = min(node.frame.maxY + 6, max(0, overlay.bounds.height - size.height))
        b.view.setFrameOrigin(CGPoint(x: x, y: y))
    }

    /// Called ~2 Hz: drops old bubbles; empty bowls and feeders remind now and then.
    func tickBubbles(now: Date) {
        for (id, b) in bubbles where now >= b.until {
            b.view.removeFromSuperview()
            bubbles[id] = nil
        }
        for item in model.items where item.kind.holdsFood && item.portions == 0 && bubbles[item.id] == nil {
            // (a fountain never runs dry, so it never reminds)
            guard now.timeIntervalSince(lastSaid[item.id] ?? .distantPast) >= ItemChatter.remindEvery else { continue }
            if lastSaid[item.id] == nil { lastSaid[item.id] = now; continue }   // not right at launch
            let event: ItemChatter.Event
            if item.kind == .feeder {
                if let f = item.feederFood.flatMap(FoodCatalog.food(id:)) { event = .bagEmpty(food: f.name) } else { event = .feederOff }
            } else {
                event = .empty(water: false)
            }
            say(item.id, ItemChatter.line(event), now: now)
        }
    }

    // MARK: Views

    /// Redraws every item from the model.
    func rebuild() {
        let ids = Set(model.items.map(\.id))
        for (id, node) in nodes where !ids.contains(id) {
            node.removeFromSuperview()
            nodes[id] = nil
            balls[id] = nil
            bubbles[id]?.view.removeFromSuperview()
            bubbles[id] = nil
        }
        for item in model.items {
            var item = item
            if !overlays.indices.contains(item.screen) {       // its screen is gone
                item.screen = 0
                item.position = defaultSpot(for: item.kind)
                model.moveItem(id: item.id, screen: 0, position: item.position)
            }
            let node = nodes[item.id] ?? makeNode(item)
            // The pom-pom makes way for a ball hung under the shelf.
            let bare = item.kind == .catTree && model.hangingBalls(on: item.id).contains { $0.hangSpot == .underShelf }
            node.setImage(PixelIcon.image(bare ? "item-catTree-bare" : PixelIcon.item(item.kind, in: item)))
            node.isHidden = item.hangsFrom != nil
            let overlay = overlays[item.screen]
            if node.superview !== overlay.contentView {
                node.removeFromSuperview()
                overlay.contentView?.addSubview(node, positioned: .below, relativeTo: nil) // under the cats
            }
            let rolling = rollingBalls.contains(item.id)
            if !rolling { node.setFrameOrigin(clamped(item.position, kind: item.kind, screen: item.screen)) }
            if let b = bubbles[item.id], b.view.superview !== node.superview {
                b.view.removeFromSuperview()
                node.superview?.addSubview(b.view, positioned: .above, relativeTo: nil)
            }
            placeBubble(item.id)
            if item.kind == .ball, !rolling { balls[item.id] = item.hangsFrom == nil ? BallPhysics(position: node.frame.origin) : nil }
        }
        if rollingBalls.isEmpty { stopBalls() }
        rebuildHangers()
    }

    private func rebuildHangers() {
        let hanging = model.items.filter { $0.hangsFrom != nil }
        let wanted = Dictionary(uniqueKeysWithValues: hanging.map { ($0.id, $0) })
        for (ball, view) in hangers {
            guard let item = wanted[ball], let tree = item.hangsFrom, nodes[tree] != nil,
                  view.stringLength == Self.hook(item.hangSpot).string else {
                view.removeFromSuperview()
                hangers[ball] = nil
                continue
            }
        }
        for ball in hanging {
            guard let tree = ball.hangsFrom, let node = nodes[tree], let overlay = node.superview else { continue }
            let view = hangers[ball.id] ?? YarnHangerView(stringLength: Self.hook(ball.hangSpot).string)
            hangers[ball.id] = view
            if view.superview !== overlay { view.removeFromSuperview() }
            overlay.addSubview(view, positioned: .above, relativeTo: node) // over its tree, under the cats
        }
        placeHangers()
    }

    /// Where each hook is on the cat tree icon (60 px tall; x, y in its pixels from the top-left) and
    /// how long its string is in points: under the shelf's left end; under the perch, right of the
    /// post (a long string, down to where cats on the floor reach); left of it (short: above the shelf).
    private static func hook(_ spot: HangSpot) -> (x: CGFloat, y: CGFloat, string: CGFloat) {
        switch spot {
        case .underShelf: return (7.5, 34, 20)
        case .perchRight: return (25.5, 8, 62)
        case .perchLeft: return (5.5, 8, 12)
        }
    }

    /// Puts the hanging balls of every tree (or just `tree`'s) under their hooks.
    private func placeHangers(of tree: String? = nil) {
        let s = PixelIcon.scale(of: .catTree)
        for (id, view) in hangers {
            guard let ball = model.item(id: id), let t = ball.hangsFrom, tree == nil || t == tree,
                  let node = nodes[t] else { continue }
            let h = Self.hook(ball.hangSpot), r = node.frame
            view.hang(at: CGPoint(x: r.minX + h.x * s, y: r.maxY - h.y * s))
        }
    }

    /// The hanging ball's tree and view.
    private func hanger(ofBall id: String) -> (tree: String, view: YarnHangerView)? {
        guard let tree = model.item(id: id)?.hangsFrom, let view = hangers[id] else { return nil }
        return (tree, view)
    }

    /// The tree's node for a tree id, or for the id of a ball hanging from it.
    private func treeNode(_ id: String?) -> ItemNodeView? {
        guard let id else { return nil }
        if let tree = model.item(id: id)?.hangsFrom { return nodes[tree] }
        return nodes[id]
    }

    /// A paw hits the ball hanging from a cat tree: it swings, or the string snaps and it flies off
    /// (the nearest cats run after it). Returns true when it came loose.
    func batYarn(_ id: String, facing: Facing) -> Bool {
        guard let (tree, view) = hanger(ofBall: id), let node = nodes[tree],
              let screen = screen(of: tree) else { return false }
        let ballSize = size(of: .ball)
        let c = view.ballCenter
        let raw = CGPoint(x: c.x - ballSize.width / 2, y: mode == .wander ? c.y - ballSize.height / 2 : node.frame.minY)
        guard model.batHangingBall(id, looseAt: clamped(raw, kind: .ball, screen: screen)) else {
            view.swing(toRight: facing == .right)
            return false
        }
        // The model saved: rebuild has shown the ball loose where it hung.
        let dy: CGFloat = mode == .wander ? CGFloat.random(in: -0.5...0.5) : 0
        balls[id]?.kick(direction: CGVector(dx: facing == .right ? 1 : -1, dy: dy), speed: CGFloat.random(in: 300...380))
        director.ballThrown(id)
        startBalls()
        return true
    }

    func stop() {
        stopBalls()
        hangers.values.forEach { $0.removeFromSuperview() }
        hangers = [:]
        nodes.values.forEach { $0.removeFromSuperview() }
        bubbles.values.forEach { $0.view.removeFromSuperview() }
        nodes = [:]
        balls = [:]
        bubbles = [:]
    }

    private func makeNode(_ item: Item) -> ItemNodeView {
        let id = item.id, kind = item.kind
        let node = ItemNodeView(image: PixelIcon.image(PixelIcon.item(kind)), scale: PixelIcon.scale(of: kind))
        node.onDrag = { [weak self, weak node] origin in
            guard let self, let node, let screen = self.screen(of: id) else { return }
            let to = self.clamped(origin, kind: kind, screen: screen)
            if kind == .ball { node.roll(to.x - node.frame.minX) }
            node.setFrameOrigin(to)
            self.placeBubble(id)
            if kind == .ball { self.balls[id] = BallPhysics(position: node.frame.origin) }
            if kind == .catTree { self.placeHangers(of: id) }
        }
        node.onDragEnd = { [weak self, weak node] in
            guard let self, let node, let screen = self.screen(of: id) else { return }
            self.model.moveItem(id: id, screen: screen, position: node.frame.origin)
            self.onUserMovedItem?(id)
            // A ball dropped onto a cat tree with nothing hanging from it gets tied on.
            if kind == .ball, let tree = self.freeTree(touching: node.frame, screen: screen) {
                self.onUserMovedItem?(tree)
                self.model.hangBall(id, on: tree)
            }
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
        if item.kind == .feeder {
            let header = NSMenuItem(title: "Tự đổ món:", action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)
            for food in FoodCatalog.all {
                let chosen = item.feederFood == food.id
                let entry = ActionItem("\(food.name) (túi còn \(model.bagCount(food.id)))") { [weak self] in
                    self?.model.setFeederFood(id, food.id)
                }
                entry.state = chosen ? .on : .off
                entry.isEnabled = chosen || model.bagCount(food.id) > 0
                if let image = PixelIcon.image(PixelIcon.food(food)) {
                    entry.image = NSImage(cgImage: image, size: NSSize(width: 16, height: 16))
                }
                menu.addItem(entry)
            }
            if item.feederFood != nil {
                menu.addItem(ActionItem("Tắt máy (trả đồ ăn còn lại vào túi)") { [weak self] in
                    self?.model.setFeederFood(id, nil)
                })
            }
            menu.addItem(.separator())
        }
        if item.kind == .catTree {
            let hanging = model.hangingBalls(on: id).sorted {
                HangSpot.allCases.firstIndex(of: $0.hangSpot)! < HangSpot.allCases.firstIndex(of: $1.hangSpot)!
            }
            for (k, ball) in hanging.enumerated() {
                menu.addItem(ActionItem("Gỡ cuộn len \(ball.hangSpot.name)") { [weak self] in
                    guard let self, let node = self.nodes[id], let screen = self.screen(of: id) else { return }
                    self.onUserMovedItem?(id)
                    self.onUserMovedItem?(ball.id)
                    let step = self.size(of: .ball).width + 4
                    let beside = CGPoint(x: node.frame.minX - step * CGFloat(k + 1), y: node.frame.minY)
                    self.model.unhangBall(ball.id, at: self.clamped(beside, kind: .ball, screen: screen))
                })
            }
            if model.freeHangSpot(on: id) != nil {
                let entry = ActionItem("Gắn cuộn len (\(hanging.count)/\(HangSpot.allCases.count))") { [weak self] in
                    guard let self, let ball = self.nearestLooseBall(to: id) else { return }
                    self.onUserMovedItem?(id)
                    self.onUserMovedItem?(ball)
                    self.model.hangBall(ball, on: id)
                }
                entry.isEnabled = nearestLooseBall(to: id) != nil
                if !entry.isEnabled { entry.title += " — chưa có cuộn len nào đang nằm ngoài" }
                menu.addItem(entry)
            }
            menu.addItem(.separator())
        }
        menu.addItem(ActionItem("Cất \(item.kind.name.lowercased()) này") { [weak self] in
            self?.onUserMovedItem?(id)
            self?.model.removeItem(id: id)
        })
        menu.popUp(positioning: nil, at: CGPoint(x: node.bounds.midX, y: node.bounds.maxY), in: node)
    }

    /// A cat tree on `screen` touching `frame` with a free hook.
    private func freeTree(touching frame: CGRect, screen: Int) -> String? {
        model.items(of: .catTree).first { tree in
            tree.screen == screen && model.freeHangSpot(on: tree.id) != nil
                && (nodes[tree.id]?.frame.intersects(frame) ?? false)
        }?.id
    }

    /// The loose ball nearest the tree, on its screen.
    private func nearestLooseBall(to tree: String) -> String? {
        guard let t = nodes[tree], let screen = screen(of: tree) else { return nil }
        return model.items(of: .ball).filter { $0.hangsFrom == nil && $0.screen == screen && !rollingBalls.contains($0.id) }
            .min { abs($0.position.x - t.frame.midX) < abs($1.position.x - t.frame.midX) }?.id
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
        for node in nodes.values where !node.isHidden {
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
        let node = (kind == .catTree ? treeNode(id) : id.flatMap { nodes[$0] })
            ?? model.items(of: kind).lazy.compactMap { self.nodes[$0.id] }.first
        guard let node else { return nil }
        let center = catOrigin.x + catWidth / 2
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x - catWidth / 2, y: y) }
        // A hanging ball: stand on the floor beside it, under it, facing it.
        if kind == .ball, let id, let (tree, view) = hanger(ofBall: id), let t = nodes[tree] {
            let x = view.ballCenter.x, fromLeft = center < x
            let gap = Self.bodyHalf + view.ballSide / 2 - 4
            return (at(fromLeft ? x - gap : x + gap, t.frame.minY + 1), fromLeft ? .right : .left)
        }
        let r = node.frame
        switch kind {
        case .bowl, .ball, .feeder, .fountain:
            let fromLeft = center < r.midX
            return (at(fromLeft ? r.minX - Self.bodyHalf : r.maxX + Self.bodyHalf, r.minY), fromLeft ? .right : .left)
        case .bed:
            return (at(r.midX, r.minY + 2), center < r.midX ? .right : .left)
        case .box:
            return (at(r.midX, r.minY), .right)
        case .catTree:
            return (at(r.minX + Self.treePostX * PixelIcon.scale(of: .catTree), r.minY + 1), .right)
        }
    }

    /// Cat tree icon rows (see make-pixel-icons.py, 60 px tall): the post's centre column and the
    /// tops of the shelf and the perch.
    private static let treePostX: CGFloat = 16, treeHeight: CGFloat = 60
    private static let treeShelfTop: CGFloat = 30, treePerchTop: CGFloat = 3

    /// Where a cat stands (its origin) on the cat tree: on the floor at the post, on the shelf, on top.
    func treeSpots(_ id: String?, catWidth: CGFloat) -> (floor: CGPoint, shelf: CGPoint, top: CGPoint)? {
        guard let node = treeNode(id) else { return nil }
        let r = node.frame, s = PixelIcon.scale(of: .catTree)
        let x = r.minX + Self.treePostX * s - catWidth / 2
        // Feet sink a pixel into the board so the cat sits on it rather than floats.
        func level(_ top: CGFloat) -> CGFloat { r.minY + (Self.treeHeight - top - 1.5) * s }
        return (CGPoint(x: x, y: r.minY + 1), CGPoint(x: x, y: level(Self.treeShelfTop)),
                CGPoint(x: x, y: level(Self.treePerchTop)))
    }

    // MARK: Balls

    var rollingBalls: Set<String> { Set(balls.filter { $0.value.isRolling }.keys) }

    /// Kicks the ball `id` (or the first ball if that one is gone).
    func kickBall(_ id: String?, facing: Facing) {
        guard let id = id.flatMap({ balls[$0] != nil ? $0 : nil })
                ?? model.items(of: .ball).first(where: { $0.hangsFrom == nil })?.id else { return }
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
