import SwiftUI
import KotobaCore

struct PetView: View {
    let state: PetState
    let since: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0 / 12.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let elapsed = context.date.timeIntervalSince(since)
            ZStack {
                PixelSpriteView(grid: PetSprites.frames[PetAnimator.frame(for: state, t: t)]!)
                    .frame(width: 64, height: 64)
                    .scaleEffect(x: 1, y: PetAnimator.breathScale(for: state, t: t), anchor: .bottom)
                    .offset(y: PetAnimator.hopOffset(for: state, elapsed: elapsed, t: t))
                particles(t: t)
            }
            .frame(width: 64, height: 64)
        }
    }

    @ViewBuilder
    private func particles(t: Double) -> some View {
        switch state {
        case .talking:
            Particle(text: "♪", t: t, period: 1.0, x: 22)
        case .happy:
            Particle(text: "✨", t: t, period: 1.2, x: -20)
            Particle(text: "❤️", t: t + 0.5, period: 1.2, x: 22)
        case .sleepy:
            Particle(text: "z", t: t, period: 2.0, x: 20)
            Particle(text: "Z", t: t + 1.0, period: 2.0, x: 26)
        case .celebrate:
            Particle(text: "🎉", t: t, period: 1.5, x: 24)
        default:
            EmptyView()
        }
    }
}

private struct Particle: View {
    let text: String
    let t: Double
    let period: Double
    let x: CGFloat

    var body: some View {
        let p = t.truncatingRemainder(dividingBy: period) / period
        Text(text)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.secondary)
            .offset(x: x, y: -14 - 22 * p)
            .opacity(1 - p)
    }
}
