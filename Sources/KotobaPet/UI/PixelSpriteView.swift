import SwiftUI
import KotobaCore

struct PixelSpriteView: View {
    let grid: [[Character]]

    var body: some View {
        Canvas { ctx, size in
            guard let width = grid.first?.count, width > 0 else { return }
            let px = size.width / CGFloat(width)
            for (y, row) in grid.enumerated() {
                for (x, ch) in row.enumerated() {
                    guard let hex = PetSprites.palette[ch] else { continue }
                    let rect = CGRect(x: CGFloat(x) * px, y: CGFloat(y) * px, width: px + 0.01, height: px + 0.01)
                    ctx.fill(Path(rect), with: .color(Color(hex: hex)))
                }
            }
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}
