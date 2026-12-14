import AppKit
import SwiftUI
import KotobaCore

/// Pixel-art icons drawn by scripts/make-pixel-icons.py (bundled as `icon-<name>.png`).
/// Shown at 1.5 pt per pixel like the cats, with hard (nearest-neighbour) pixels.
enum PixelIcon {
    static let scale: CGFloat = 1.5
    private static var cache: [String: CGImage] = [:]

    static func image(_ name: String) -> CGImage? {
        if let image = cache[name] { return image }
        guard let url = Bundle.main.url(forResource: "icon-\(name)", withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        cache[name] = image
        return image
    }

    static func food(_ food: Food) -> String { "food-\(food.id)" }

    static func mood(_ mood: Mood) -> String { "mood-\(mood.rawValue)" }
}

/// One pixel icon; falls back to `fallback` text when the PNG is not bundled (e.g. `swift run`).
struct PixelIconView: View {
    let name: String
    var fallback: String = ""
    var scale: CGFloat = PixelIcon.scale

    var body: some View {
        if let image = PixelIcon.image(name) {
            Image(decorative: image, scale: 1)
                .interpolation(.none)
                .resizable()
                .frame(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        } else {
            Text(fallback)
        }
    }
}
