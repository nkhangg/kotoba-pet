import SwiftUI
import KotobaCore

struct VocabCardView: View {
    let word: VocabWord
    let showKnownBadge: Bool
    /// False for the first seconds: only the word, to try recalling the reading and meaning.
    var revealed = true

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(word.word).font(.system(size: 28, weight: .bold))
                if showKnownBadge {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                }
            }
            if !revealed {
                Text(WalkerView.recallPrompt).font(.system(size: 15)).foregroundStyle(.white.opacity(0.6))
            } else {
                if let reading = word.reading {
                    Text(reading).font(.system(size: 15)).foregroundStyle(.white.opacity(0.85))
                }
                Text(word.meaning).font(.system(size: 15, weight: .medium))
            }
            if let example = word.example {
                Text(example).font(.system(size: 12)).padding(.top, 3)
                if revealed, let meaning = word.exampleMeaning {
                    Text(meaning).font(.system(size: 11)).foregroundStyle(.white.opacity(0.85))
                }
            }
        }
        .lineLimit(3)
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.disabled)
    }
}
