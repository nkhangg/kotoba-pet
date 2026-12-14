import Foundation

/// The three cats in the sprite pack (all sheets share one layout).
public enum CatBreed: String, CaseIterable, Sendable {
    case orange, black, white
    public var resourceName: String { "cat-\(rawValue)" }
}

/// One animation row of a sprite sheet (64×64 frames, row 0 at the top).
public struct CatClip: Equatable, Sendable {
    public let row: Int
    public let frames: Int
    public let fps: Double
    /// Frames to rest on frame 0 after each cycle (looping clips only).
    public let pauseFrames: Int
    /// One-shot clips stop on their last frame.
    public let loops: Bool

    public init(row: Int, frames: Int, fps: Double, pauseFrames: Int = 0, loops: Bool = true) {
        self.row = row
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
    public static let walkRight = CatClip(row: 5, frames: 6, fps: 8)
    public static let walkLeft = CatClip(row: 4, frames: 6, fps: 8)
    /// Tail wag (sit, front), then sit still for ~3 s.
    public static let idle = CatClip(row: 19, frames: 5, fps: 6, pauseFrames: 18)
    public static let meow = CatClip(row: 14, frames: 3, fps: 6)
    public static let lickPaw = CatClip(row: 12, frames: 8, fps: 8)
    public static let pawSwipe = CatClip(row: 36, frames: 11, fps: 12, loops: false)
    public static let sleep = CatClip(row: 44, frames: 2, fps: 1)
    public static let hindLegs = CatClip(row: 65, frames: 4, fps: 6)

    public static func clip(for state: PetState, isWalking: Bool, facing: Facing) -> CatClip {
        switch state {
        case .idle, .excited:
            if isWalking { return facing == .left ? walkLeft : walkRight }
            return state == .idle ? idle : meow
        case .talking: return meow
        case .happy: return lickPaw
        case .poked: return pawSwipe
        case .sleepy: return sleep
        case .celebrate: return hindLegs
        }
    }

    public static func frameIndex(_ clip: CatClip, elapsed: TimeInterval) -> Int {
        let n = max(0, Int((elapsed * clip.fps).rounded(.down)))
        guard clip.loops else { return min(n, clip.frames - 1) }
        let i = n % (clip.frames + clip.pauseFrames)
        return i < clip.frames ? i : 0
    }
}
