import SwiftUI
import KotobaCore

/// The question on a cat's sign: the word, four meanings, a countdown, then the result.
struct QuizCardView: View {
    let cat: PetSlotModel
    /// Buttons only where the window takes clicks (expanded card, corner panel).
    let interactive: Bool
    let onAnswer: (Int) -> Void

    var body: some View {
        if let quiz = cat.quiz {
            VStack(alignment: .leading, spacing: 4) {
                if cat.quizPhase == .asking {
                    HStack(spacing: 3) {
                        PixelIconView(name: "fx-question", fallback: "❓", scale: 1)
                        Text("Đố nè!").font(.system(size: 11, weight: .bold)).foregroundStyle(.orange)
                    }
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(quiz.word.word).font(.system(size: 22, weight: .bold)).lineLimit(2)
                    Spacer(minLength: 6)
                    statusView
                }
                if let reading = quiz.word.reading, reading != quiz.word.word {
                    Text(reading).font(.system(size: 11)).foregroundStyle(.white.opacity(0.85))
                }
                ForEach(Array(quiz.choices.enumerated()), id: \.offset) { i, choice in
                    row(i, choice, quiz: quiz)
                }
                if let reward = cat.quizReward {
                    HStack(spacing: 4) {
                        Text("Đúng rồi! +1").font(.system(size: 12, weight: .semibold))
                        PixelIconView(name: PixelIcon.food(reward), fallback: reward.emoji)
                        Text(reward.name).font(.system(size: 12, weight: .semibold))
                    }
                } else if cat.quizPhase == .timedOut {
                    Text("Hết giờ~").font(.system(size: 12, weight: .semibold))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Countdown while asking, then ✓ / ✗ / hourglass, as pixel icons.
    @ViewBuilder
    private var statusView: some View {
        switch cat.quizPhase {
        case .asking?:
            HStack(spacing: 2) {
                PixelIconView(name: "fx-clock", fallback: "⏱", scale: 1)
                Text("\(cat.quizRemaining)").font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.85))
            }
        case .correct?: PixelIconView(name: "fx-check", fallback: "✅")
        case .wrong?: PixelIconView(name: "fx-cross", fallback: "❌")
        case .timedOut?: PixelIconView(name: "fx-hourglass", fallback: "⌛")
        case nil: EmptyView()
        }
    }

    @ViewBuilder
    private func row(_ i: Int, _ text: String, quiz: Quiz) -> some View {
        let label = Text("\(i + 1). \(text)")
            .font(.system(size: 12, weight: .medium))
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(fill(i, quiz: quiz)))
            .contentShape(Rectangle())
        if interactive && cat.quizPhase == .asking {
            Button { onAnswer(i) } label: { label }.buttonStyle(.plain)
        } else {
            label
        }
    }

    private func fill(_ i: Int, quiz: Quiz) -> Color {
        switch cat.quizPhase {
        case .asking?, nil:
            return .white.opacity(0.14)
        case .correct?, .timedOut?:
            return i == quiz.correctIndex ? .green.opacity(0.6) : .white.opacity(0.06)
        case .wrong(let chosen)?:
            if i == quiz.correctIndex { return .green.opacity(0.6) }
            return i == chosen ? .red.opacity(0.6) : .white.opacity(0.06)
        }
    }
}

/// Orange border that pulses while a question waits for an answer. A fresh view each time it
/// appears, so the pulse always restarts.
struct PulsingBorder: View {
    let cornerRadius: CGFloat
    @State private var bright = false

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .strokeBorder(Color.orange, lineWidth: 2)
            .opacity(bright ? 1 : 0.3)
            .allowsHitTesting(false)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { bright = true }
            }
    }
}
