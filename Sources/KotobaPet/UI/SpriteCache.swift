import AppKit
import KotobaCore

/// Each pet frame rasterised once into a 32×32 bitmap; layers scale it with nearest-neighbour.
enum SpriteCache {
    private static let images: [PetFrame: CGImage] =
        Dictionary(uniqueKeysWithValues: PetFrame.allCases.map { ($0, render(PetSprites.frames[$0]!)) })

    static func cgImage(for frame: PetFrame) -> CGImage { images[frame]! }

    private static func render(_ grid: [[Character]]) -> CGImage {
        let size = PetSprites.size
        var pixels = [UInt8](repeating: 0, count: size * size * 4) // RGBA, premultiplied
        for (y, row) in grid.enumerated() {
            for (x, ch) in row.enumerated() {
                guard let hex = PetSprites.palette[ch] else { continue }
                let i = (y * size + x) * 4
                pixels[i] = UInt8((hex >> 16) & 0xFF)
                pixels[i + 1] = UInt8((hex >> 8) & 0xFF)
                pixels[i + 2] = UInt8(hex & 0xFF)
                pixels[i + 3] = 255
            }
        }
        let ctx = CGContext(data: &pixels, width: size, height: size, bitsPerComponent: 8,
                            bytesPerRow: size * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }
}
