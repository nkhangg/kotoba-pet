import SwiftUI

/// A cat's speech bubble: light card with a dark outline (like the pixel icons) and a tail
/// pointing down-left at the cat's head.
struct SpeechBubble: View {
    let text: String

    private static let ink = Color(red: 18 / 255, green: 14 / 255, blue: 20 / 255)
    private static let paper = Color(red: 0.98, green: 0.96, blue: 0.92)

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold, design: .rounded))
            .foregroundStyle(Self.ink)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Self.paper))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Self.ink, lineWidth: 1.5))
            .overlay(alignment: .bottomLeading) {
                Tail().fill(Self.paper)
                    .overlay(Tail().stroke(Self.ink, lineWidth: 1.5))
                    .frame(width: 9, height: 7)
                    .offset(x: 8, y: 5.5)
            }
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
    }
}

/// The bubble's tail: open at the top (joins the bubble), point at the bottom-left.
private struct Tail: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 2, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        return p
    }
}
