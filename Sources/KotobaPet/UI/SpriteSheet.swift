import AppKit
import KotobaCore

/// Slices frames out of the pack's sprite sheets (bundled in Contents/Resources), cached per frame.
enum SpriteSheet {
    /// Every frame is cropped to 56×48 sheet pixels — wide enough for running, stretched naps and
    /// jumps — ending at the clip's baseline, so the feet always touch the view's bottom edge.
    /// Shown at 1.5 pt per pixel = 3 device pixels on Retina.
    static let cropSize = CGSize(width: 56, height: 48)
    static let cropX: CGFloat = 4
    static let scale: CGFloat = 1.5
    static let displaySize = CGSize(width: cropSize.width * scale, height: cropSize.height * scale)

    /// Every bundled `cat-<id>.png` sheet, in catalog order.
    static let skins: [PetSkin] = PetSkin.catalog(fileNames:
        (try? FileManager.default.contentsOfDirectory(atPath: Bundle.main.resourcePath ?? "")) ?? [])

    private struct Key: Hashable { let skin: PetSkin; let row: Int; let index: Int }
    private static var sheets: [PetSkin: CGImage] = [:]
    private static var frames: [Key: CGImage] = [:]

    static func frame(_ skin: PetSkin, clip: SpriteClip, index: Int) -> CGImage? {
        let key = Key(skin: skin, row: clip.row, index: index)
        if let image = frames[key] { return image }
        guard let sheet = sheet(skin) else { return nil }
        let size = CGFloat(SpriteAnimator.frameSize)
        let rect = CGRect(x: CGFloat(index) * size + cropX,
                          y: CGFloat(clip.row) * size + CGFloat(clip.baseline) - cropSize.height,
                          width: cropSize.width, height: cropSize.height)
        let image = sheet.cropping(to: rect)
        frames[key] = image
        return image
    }

    private static func sheet(_ skin: PetSkin) -> CGImage? {
        if let image = sheets[skin] { return image }
        guard let url = Bundle.main.url(forResource: skin.resourceName, withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        sheets[skin] = image
        return image
    }
}
