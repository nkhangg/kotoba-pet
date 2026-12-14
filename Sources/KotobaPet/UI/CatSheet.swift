import AppKit
import KotobaCore

/// Slices frames out of the pack's sprite sheets (bundled in Contents/Resources), cached per frame.
enum CatSheet {
    /// Every frame is cropped to the area the cat uses in all clips (top-left origin, sheet pixels),
    /// so the feet stay on one baseline. Shown at 1.5 pt per pixel = 3 device pixels on Retina.
    static let crop = CGRect(x: 10, y: 10, width: 44, height: 40)
    static let scale: CGFloat = 1.5
    static let displaySize = CGSize(width: crop.width * scale, height: crop.height * scale)

    private struct Key: Hashable { let breed: CatBreed; let row: Int; let index: Int }
    private static var sheets: [CatBreed: CGImage] = [:]
    private static var frames: [Key: CGImage] = [:]

    static func frame(_ breed: CatBreed, clip: CatClip, index: Int) -> CGImage? {
        let key = Key(breed: breed, row: clip.row, index: index)
        if let image = frames[key] { return image }
        guard let sheet = sheet(breed) else { return nil }
        let size = CGFloat(CatAnimator.frameSize)
        let rect = crop.offsetBy(dx: CGFloat(index) * size, dy: CGFloat(clip.row) * size)
        let image = sheet.cropping(to: rect)
        frames[key] = image
        return image
    }

    private static func sheet(_ breed: CatBreed) -> CGImage? {
        if let image = sheets[breed] { return image }
        guard let url = Bundle.main.url(forResource: breed.resourceName, withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        sheets[breed] = image
        return image
    }
}
