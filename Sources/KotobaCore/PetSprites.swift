import Foundation

public enum PetFrame: CaseIterable, Sendable {
    case idle, blink, talk, tailFlick
    /// Side view, facing right, carrying the sign pole (see scripts/gen_walk_sprites.py).
    case walk1, walk2, walk3, walk4
}

public enum PetSprites {
    public static let size = 32

    /// k outline · c cream · s shade · p pink · r/R scarf · e eye · w highlight · b pole
    public static let palette: [Character: UInt32] = [
        "k": 0x3B2A20, "c": 0xF6E7C8, "s": 0xE2CBA4, "p": 0xF2A7B4,
        "r": 0xD94A4A, "R": 0xA83232, "e": 0x1E1E1E, "w": 0xFFFFFF,
        "b": 0x8B5A2B,
    ]

    public static let frames: [PetFrame: [[Character]]] =
        Dictionary(uniqueKeysWithValues: PetFrame.allCases.map { ($0, build($0)) })

    /// Left 16 columns; mirrored to make the full 32-wide sprite.
    private static let leftHalf: [String] = [
        "................", // 0
        "................", // 1
        "................", // 2
        "......kk........", // 3  ear tip
        ".....kpck.......", // 4
        ".....kppck......", // 5
        ".....kpppckkkkkk", // 6  head top
        "....kcpccccccccc", // 7
        "....kccccccccccc", // 8
        "...kcccccccccccc", // 9
        "...kcccccccccccc", // 10
        "...kccccewcccccc", // 11 eye
        "...kcccceecccccc", // 12
        "...kcccceecccccc", // 13
        "...kcppcccccckck", // 14 cheek + mouth
        "...kcppccccccccc", // 15
        "....kccccccccccc", // 16
        ".....krrrrrrrrrr", // 17 scarf
        ".....kRRRRRRRRRR", // 18
        ".....kcccccccccc", // 19 body
        "....kccccccccccc", // 20
        "....kscccccccccc", // 21
        "....kscccccccccc", // 22
        "....kscccccccccc", // 23
        "....kscccccccccc", // 24
        "....kscccccccccc", // 25
        "....kscccccccccc", // 26
        "....kkcccckccccc", // 27 paws
        ".....kkkkkkkkkkk", // 28
        "................", // 29
        "................", // 30
        "................", // 31
    ]

    private struct Patch {
        let x: Int
        let y: Int
        let rows: [String]
    }

    private static let scarfTail = Patch(x: 9, y: 19, rows: ["rR", "rR", "RR"])
    private static let tailRest = Patch(x: 28, y: 18, rows: [
        "..kk", ".kck", "kcsk", "kcsk", "kcsk", "kcsk", "kcsk", "kcsk", "kssk", ".kk.",
    ])
    private static let tailFlick = Patch(x: 28, y: 16, rows: [
        ".kk.", "kcck", "kcsk", "kcsk", "kcsk", "kcsk", "kcsk", "kcsk", "kcsk", "kcsk", "kssk", ".kk.",
    ])
    private static let eyeClosedLeft = Patch(x: 8, y: 11, rows: ["cc", "kk", "cc"])
    private static let eyeClosedRight = Patch(x: 22, y: 11, rows: ["cc", "kk", "cc"])
    private static let mouthOpen = Patch(x: 14, y: 14, rows: ["kkkk", "kppk", ".kk."])

    private static func build(_ frame: PetFrame) -> [[Character]] {
        if let rows = WalkSprites.rows[frame] { return rows.map(Array.init) }
        var grid = leftHalf.map { row -> [Character] in
            let left = Array(row)
            return left + left.reversed()
        }
        var patches = [scarfTail]
        switch frame {
        case .idle: patches.append(tailRest)
        case .blink: patches += [tailRest, eyeClosedLeft, eyeClosedRight]
        case .talk: patches += [tailRest, mouthOpen]
        case .tailFlick: patches.append(tailFlick)
        case .walk1, .walk2, .walk3, .walk4: break // handled above
        }
        for patch in patches { apply(patch, to: &grid) }
        return grid
    }

    private static func apply(_ patch: Patch, to grid: inout [[Character]]) {
        for (dy, row) in patch.rows.enumerated() {
            for (dx, ch) in row.enumerated() where ch != "." {
                let x = patch.x + dx, y = patch.y + dy
                guard y < grid.count, x < grid[y].count else { continue }
                grid[y][x] = ch
            }
        }
    }
}
