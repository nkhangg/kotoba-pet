import AppKit
import QuartzCore
import SwiftUI
import KotobaCore

/// The animated cat. Frames are driven by Core Animation layers on an AppKit timer, so
/// per-frame updates never trigger a SwiftUI layout pass (which costs ~4% CPU otherwise).
struct PetView: NSViewRepresentable {
    let state: PetState
    let since: Date
    let skin: PetSkin
    var motion: PetMotion?
    var facing: Facing = .right
    var activity: SpriteClip?
    var hungry = false

    func makeNSView(context: Context) -> PetLayerView { PetLayerView() }

    func updateNSView(_ view: PetLayerView, context: Context) {
        view.update(state: state, since: since, skin: skin, motion: motion, facing: facing, activity: activity,
                    hungry: hungry)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: PetLayerView, context: Context) -> CGSize? {
        SpriteSheet.displaySize
    }
}

final class PetLayerView: NSView {
    private let sprite = CALayer()
    private let particleLayers: [CATextLayer] = (0..<2).map { _ in CATextLayer() }
    private var timer: Timer?
    private var state: PetState = .idle
    private var since = Date()
    private var motion: PetMotion?
    private var facing: Facing = .right
    private var skin = PetSkin(id: "orange")
    private var clip = SpriteAnimator.idle
    private var clipStart = Date()
    private var fps: Double = 0
    private var hungry = false
    private var width: CGFloat { SpriteSheet.displaySize.width }

    override init(frame: NSRect) {
        super.init(frame: NSRect(origin: .zero, size: SpriteSheet.displaySize))
        wantsLayer = true
        layer?.masksToBounds = false
        sprite.frame = CGRect(origin: .zero, size: SpriteSheet.displaySize)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 0) // hop from the feet
        sprite.position = CGPoint(x: SpriteSheet.displaySize.width / 2, y: 0)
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

    func update(state: PetState, since: Date, skin: PetSkin, motion: PetMotion?, facing: Facing,
                activity: SpriteClip?, hungry: Bool) {
        self.hungry = hungry
        self.state = state
        self.since = since
        self.skin = skin
        self.motion = motion
        self.facing = facing
        let newClip = SpriteAnimator.clip(for: state, motion: motion, facing: facing, activity: activity)
        if newClip != clip {
            clip = newClip
            clipStart = Date()
        }
        scheduleTimer()
        render()
    }

    private func scheduleTimer() {
        guard window != nil else { return }
        // Redraw at the clip's own frame rate; the excited hop needs 24 fps while it lasts.
        let wanted: Double = state == .excited || state == .quizzing ? 24 : clip.fps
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
        let index = SpriteAnimator.frameIndex(clip, elapsed: now.timeIntervalSince(clipStart))
        sprite.contents = SpriteSheet.frame(skin, clip: clip, index: index)
        // Animator offsets are "negative = up" in SwiftUI terms; layers have y up.
        let hop = motion != nil ? 0 : -PetAnimator.hopOffset(for: state, elapsed: elapsed, t: t)
        sprite.transform = CATransform3DMakeTranslation(0, hop, 0)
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
        case .eating(let treat): specs = treat ? [("❤️", 0, 1.0, -20), ("✨", 0.5, 1.0, 22)] : [("😋", 0, 1.0, 22)]
        case .refusing: specs = [("💢", 0, 1.2, 22)]
        case .quizzing: specs = [("❓", 0, 1.4, 22)]
        default: specs = hungry ? [("🍚", 0, 3.0, 24)] : []
        }
        for (i, layer) in particleLayers.enumerated() {
            guard i < specs.count else { layer.isHidden = true; continue }
            let (text, phase, period, x) = specs[i]
            let p = (t + phase).truncatingRemainder(dividingBy: period) / period
            layer.isHidden = false
            layer.string = text
            layer.position = CGPoint(x: width / 2 + x, y: 46 + 22 * p)
            layer.opacity = Float(1 - p)
        }
    }
}
