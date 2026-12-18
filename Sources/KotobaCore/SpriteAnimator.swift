import CoreGraphics
import Foundation

/// One animation row of a sprite sheet (64×64 frames, row 0 at the top).
public struct SpriteClip: Equatable, Sendable {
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
public enum SpriteAnimator {
    public static let frameSize = 64

    // Row 4 faces left and row 5 right (the pack's labelled sheet says the opposite).
    // Row 4 faces left and row 5 right (the pack's labelled sheet says the opposite for walking;
    // every other left/right row matches its label).
    public static let walkLeft = SpriteClip(row: 4, frames: 6, fps: 8)
    public static let walkRight = SpriteClip(row: 5, frames: 6, fps: 8)
    public static let walkDown = SpriteClip(row: 2, frames: 6, fps: 8, baseline: 55)
    public static let walkUp = SpriteClip(row: 3, frames: 6, fps: 8, baseline: 53)
    public static let runRight = SpriteClip(row: 10, frames: 5, fps: 12)
    public static let runLeft = SpriteClip(row: 11, frames: 5, fps: 12)
    public static let runDown = SpriteClip(row: 8, frames: 4, fps: 10, baseline: 56)
    public static let runUp = SpriteClip(row: 9, frames: 4, fps: 10, baseline: 54)
    /// Tail wag (sit, front), then sit still for ~3 s.
    public static let idle = SpriteClip(row: 19, frames: 5, fps: 6, pauseFrames: 18)
    public static let meow = SpriteClip(row: 14, frames: 3, fps: 6)
    public static let lickPaw = SpriteClip(row: 12, frames: 8, fps: 8)
    public static let pawSwipe = SpriteClip(row: 36, frames: 11, fps: 12, loops: false)
    public static let hindLegs = SpriteClip(row: 65, frames: 4, fps: 6)

    public static func sleep(_ facing: Facing) -> SpriteClip {
        SpriteClip(row: facing == .left ? 44 : 45, frames: 2, fps: 1)
    }

    // Side-facing clips shared by idle activities and interactions.
    /// Crouched, head low: stalking a toy (played in place).
    public static func stalk(_ f: Facing) -> SpriteClip { SpriteClip(row: f == .left ? 32 : 34, frames: 11, fps: 10) }
    public static func swipe(_ f: Facing) -> SpriteClip { SpriteClip(row: f == .left ? 39 : 41, frames: 11, fps: 12, loops: false) }
    public static func hiss(_ f: Facing) -> SpriteClip { SpriteClip(row: f == .left ? 60 : 61, frames: 2, fps: 4) }
    public static func jump(_ f: Facing) -> SpriteClip { SpriteClip(row: f == .left ? 63 : 64, frames: 5, fps: 10, loops: false) }
    public static func sitSide(_ f: Facing) -> SpriteClip { SpriteClip(row: f == .left ? 21 : 22, frames: 5, fps: 6, pauseFrames: 6) }
    public static func eat(_ f: Facing) -> SpriteClip { SpriteClip(row: f == .left ? 58 : 59, frames: 10, fps: 8) }
    /// Looks away: "no thanks".
    public static let refuse = SpriteClip(row: 20, frames: 5, fps: 8)
    public static func lie(_ f: Facing) -> SpriteClip { SpriteClip(row: f == .left ? 27 : 28, frames: 3, fps: 3, pauseFrames: 6) }

    /// Standing up against the cat tree's post, from behind: scratching it, or climbing it.
    public static let scratchPost = SpriteClip(row: 62, frames: 2, fps: 6)
    public static let climbPost = SpriteClip(row: 62, frames: 2, fps: 4)

    /// Swiping up at a ball hanging from the cat tree, over and over.
    public static func bat(_ f: Facing) -> SpriteClip { SpriteClip(row: f == .left ? 39 : 41, frames: 11, fps: 12) }

    /// Poses on a bed (see `BedPose`). The curled ball sits 4 px higher in its frame.
    public static func bed(_ pose: BedPose, _ f: Facing) -> SpriteClip {
        let left = f == .left
        switch pose {
        case .lieDown: return lie(f)
        case .loaf: return SpriteClip(row: 15, frames: 3, fps: 4, pauseFrames: 10)
        case .groom: return SpriteClip(row: 13, frames: 8, fps: 8, pauseFrames: 4)
        case .sleep: return sleep(f)
        case .curl: return SpriteClip(row: left ? 48 : 49, frames: 2, fps: 1, baseline: 44)
        case .tuck: return SpriteClip(row: left ? 46 : 47, frames: 2, fps: 1, baseline: 47)
        case .sprawl: return SpriteClip(row: left ? 54 : 55, frames: 2, fps: 1, baseline: 47)
        case .yawn: return SpriteClip(row: 43, frames: 7, fps: 6, loops: false)
        }
    }

    /// Priority: moving (unless the pet is busy) → pet state → idle activity → default sit.
    public static func clip(for state: PetState, motion: PetMotion?, facing: Facing,
                            activity: SpriteClip?) -> SpriteClip {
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
        case .loved: return loved(elapsed: 0)
        case .angry: return swipe(facing)
        }
    }

    /// Being petted: lies down, then rolls from side to side (sprawled, facing left / right).
    public static func loved(elapsed: TimeInterval) -> SpriteClip {
        if elapsed < lieDownSeconds { return lie(.right) }
        let side = Int((elapsed - lieDownSeconds) / rollSeconds) % 2
        return SpriteClip(row: side == 0 ? 52 : 53, frames: 2, fps: 3)
    }

    static let lieDownSeconds: TimeInterval = 0.6
    static let rollSeconds: TimeInterval = 0.8

    public static func clip(for motion: PetMotion) -> SpriteClip {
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

    public static func frameIndex(_ clip: SpriteClip, elapsed: TimeInterval) -> Int {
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

public struct PetMotion: Equatable, Sendable {
    public let gait: Gait
    public let heading: Heading
    public init(gait: Gait, heading: Heading) {
        self.gait = gait
        self.heading = heading
    }
}
