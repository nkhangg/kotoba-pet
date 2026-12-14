import CoreGraphics
import Foundation

/// One animation row of a sprite sheet (64×64 frames, row 0 at the top).
public struct CatClip: Equatable, Sendable {
    public let row: Int
    public let frames: Int
    public let fps: Double
    /// Frames to rest on frame 0 after each cycle (looping clips only).
    public let pauseFrames: Int
    /// One-shot clips stop on their last frame.
    public let loops: Bool
    /// Pixel row of the feet inside a 64×64 frame (48 for side and sitting poses; front/back
    /// walks stand lower because of the perspective). Rendering aligns it to the view's bottom.
    public let baseline: Int

    public init(row: Int, frames: Int, fps: Double, pauseFrames: Int = 0, loops: Bool = true,
                baseline: Int = 48) {
        self.row = row
        self.baseline = baseline
        self.frames = frames
        self.fps = fps
        self.pauseFrames = pauseFrames
        self.loops = loops
    }
}

/// Maps pet states onto sheet rows and picks the frame for a moment in time.
public enum CatAnimator {
    public static let frameSize = 64

    // Row 4 faces left and row 5 right (the pack's labelled sheet says the opposite).
    // Row 4 faces left and row 5 right (the pack's labelled sheet says the opposite for walking;
    // every other left/right row matches its label).
    public static let walkLeft = CatClip(row: 4, frames: 6, fps: 8)
    public static let walkRight = CatClip(row: 5, frames: 6, fps: 8)
    public static let walkDown = CatClip(row: 2, frames: 6, fps: 8, baseline: 55)
    public static let walkUp = CatClip(row: 3, frames: 6, fps: 8, baseline: 53)
    public static let runRight = CatClip(row: 10, frames: 5, fps: 12)
    public static let runLeft = CatClip(row: 11, frames: 5, fps: 12)
    public static let runDown = CatClip(row: 8, frames: 4, fps: 10, baseline: 56)
    public static let runUp = CatClip(row: 9, frames: 4, fps: 10, baseline: 54)
    /// Tail wag (sit, front), then sit still for ~3 s.
    public static let idle = CatClip(row: 19, frames: 5, fps: 6, pauseFrames: 18)
    public static let meow = CatClip(row: 14, frames: 3, fps: 6)
    public static let lickPaw = CatClip(row: 12, frames: 8, fps: 8)
    public static let pawSwipe = CatClip(row: 36, frames: 11, fps: 12, loops: false)
    public static let hindLegs = CatClip(row: 65, frames: 4, fps: 6)

    public static func sleep(_ facing: Facing) -> CatClip {
        CatClip(row: facing == .left ? 44 : 45, frames: 2, fps: 1)
    }

    // Side-facing clips shared by idle activities and interactions.
    public static func swipe(_ f: Facing) -> CatClip { CatClip(row: f == .left ? 39 : 41, frames: 11, fps: 12, loops: false) }
    public static func hiss(_ f: Facing) -> CatClip { CatClip(row: f == .left ? 60 : 61, frames: 2, fps: 4) }
    public static func jump(_ f: Facing) -> CatClip { CatClip(row: f == .left ? 63 : 64, frames: 5, fps: 10, loops: false) }
    public static func sitSide(_ f: Facing) -> CatClip { CatClip(row: f == .left ? 21 : 22, frames: 5, fps: 6, pauseFrames: 6) }
    public static func eat(_ f: Facing) -> CatClip { CatClip(row: f == .left ? 58 : 59, frames: 10, fps: 8) }
    /// Looks away: "no thanks".
    public static let refuse = CatClip(row: 20, frames: 5, fps: 8)
    public static func lie(_ f: Facing) -> CatClip { CatClip(row: f == .left ? 27 : 28, frames: 3, fps: 3, pauseFrames: 6) }

    /// Priority: moving (unless the pet is busy) → pet state → idle activity → default sit.
    public static func clip(for state: PetState, motion: CatMotion?, facing: Facing,
                            activity: CatClip?) -> CatClip {
        switch state {
        case .idle, .excited:
            if let motion { return clip(for: motion) }
            if state == .excited { return meow }
            return activity ?? idle
        case .talking: return meow
        case .happy: return lickPaw
        case .poked: return pawSwipe
        case .sleepy: return sleep(facing)
        case .celebrate: return hindLegs
        case .quizzing: return idle
        case .eating: return eat(facing)
        case .refusing: return refuse
        }
    }

    public static func clip(for motion: CatMotion) -> CatClip {
        switch (motion.gait, motion.heading) {
        case (.walk, .left): return walkLeft
        case (.walk, .right): return walkRight
        case (.walk, .up): return walkUp
        case (.walk, .down): return walkDown
        case (.run, .left): return runLeft
        case (.run, .right): return runRight
        case (.run, .up): return runUp
        case (.run, .down): return runDown
        }
    }

    public static func frameIndex(_ clip: CatClip, elapsed: TimeInterval) -> Int {
        let n = max(0, Int((elapsed * clip.fps).rounded(.down)))
        guard clip.loops else { return min(n, clip.frames - 1) }
        let i = n % (clip.frames + clip.pauseFrames)
        return i < clip.frames ? i : 0
    }
}

public enum Gait: Sendable { case walk, run }

public enum Heading: Sendable {
    case left, right, up, down

    /// Screen coordinates, y up. Mostly-vertical legs use the front/back walk rows.
    public init(dx: CGFloat, dy: CGFloat) {
        if abs(dy) > abs(dx) { self = dy > 0 ? .up : .down } else { self = dx < 0 ? .left : .right }
    }
}

public struct CatMotion: Equatable, Sendable {
    public let gait: Gait
    public let heading: Heading
    public init(gait: Gait, heading: Heading) {
        self.gait = gait
        self.heading = heading
    }
}
