import AppKit
import QuartzCore
import SwiftUI
import KotobaCore

/// The animated cat. Frames are driven by Core Animation layers on an AppKit timer, so
/// per-frame updates never trigger a SwiftUI layout pass (which costs ~4% CPU otherwise).
struct PetView: NSViewRepresentable {
    let state: PetState
    let since: Date
    var isWalking = false
    var facing: Facing = .right

    func makeNSView(context: Context) -> PetLayerView { PetLayerView() }

    func updateNSView(_ view: PetLayerView, context: Context) {
        view.update(state: state, since: since, isWalking: isWalking, facing: facing)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: PetLayerView, context: Context) -> CGSize? {
        CGSize(width: 64, height: 64)
    }
}

final class PetLayerView: NSView {
    private let sprite = CALayer()
    private let particleLayers: [CATextLayer] = (0..<2).map { _ in CATextLayer() }
    private var timer: Timer?
    private var state: PetState = .idle
    private var since = Date()
    private var isWalking = false
    private var facing: Facing = .right
    private var fps: Double = 0

    override init(frame: NSRect) {
        super.init(frame: NSRect(x: 0, y: 0, width: 64, height: 64))
        wantsLayer = true
        layer?.masksToBounds = false
        sprite.frame = CGRect(x: 0, y: 0, width: 64, height: 64)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0) // breathe/hop from the feet
        sprite.position = CGPoint(x: 32, y: 0)
        sprite.magnificationFilter = .nearest
        sprite.contentsGravity = .resize
        layer?.addSublayer(sprite)
        for p in particleLayers {
            p.fontSize = 12
            p.alignmentMode = .center
            p.contentsScale = NSScreen.main?.backingScaleFactor ?? 2
            p.frame = CGRect(x: 0, y: 0, width: 24, height: 18)
            p.foregroundColor = NSColor.secondaryLabelColor.cgColor
            layer?.addSublayer(p)
        }
        render()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { timer?.invalidate(); timer = nil; fps = 0 } else { scheduleTimer() }
    }

    func update(state: PetState, since: Date, isWalking: Bool = false, facing: Facing = .right) {
        self.state = state
        self.since = since
        self.isWalking = isWalking
        self.facing = facing
        scheduleTimer()
        render()
    }

    private func scheduleTimer() {
        guard window != nil else { return }
        // Walking cycles at 8 fps (12 Hz redraw keeps it even); calm states 5 fps
        // (pixel-art style); hops and talking need 24 fps.
        let calm = state == .idle || state == .sleepy
        let wanted: Double = isWalking ? 12 : (calm ? 5 : 24)
        guard wanted != fps else { return }
        fps = wanted
        timer?.invalidate()
        let t = Timer(timeInterval: 1 / wanted, repeats: true) { [weak self] _ in self?.render() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func render() {
        let now = Date()
        let t = now.timeIntervalSinceReferenceDate
        let elapsed = now.timeIntervalSince(since)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sprite.contents = SpriteCache.cgImage(for: PetAnimator.frame(for: state, t: t, isWalking: isWalking))
        let scaleY = PetAnimator.breathScale(for: state, t: t)
        // Animator offsets are "negative = up" in SwiftUI terms; layers have y up.
        let hop = -PetAnimator.hopOffset(for: state, elapsed: elapsed, t: t)
        sprite.transform = CATransform3DConcat(CATransform3DMakeScale(facing == .left ? -1 : 1, scaleY, 1),
                                               CATransform3DMakeTranslation(0, hop, 0))
        renderParticles(t: t)
        CATransaction.commit()
    }

    private func renderParticles(t: Double) {
        let specs: [(String, Double, Double, CGFloat)] // text, phase, period, x offset from centre
        switch state {
        case .talking: specs = [("♪", 0, 1.0, 22)]
        case .happy: specs = [("✨", 0, 1.2, -20), ("❤️", 0.5, 1.2, 22)]
        case .sleepy: specs = [("z", 0, 2.0, 20), ("Z", 1.0, 2.0, 26)]
        case .celebrate: specs = [("🎉", 0, 1.5, 24)]
        default: specs = []
        }
        for (i, layer) in particleLayers.enumerated() {
            guard i < specs.count else { layer.isHidden = true; continue }
            let (text, phase, period, x) = specs[i]
            let p = (t + phase).truncatingRemainder(dividingBy: period) / period
            layer.isHidden = false
            layer.string = text
            layer.position = CGPoint(x: 32 + x, y: 50 + 22 * p)
            layer.opacity = Float(1 - p)
        }
    }
}
