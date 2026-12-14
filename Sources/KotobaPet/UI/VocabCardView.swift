import SwiftUI
import KotobaCore

struct VocabCardView: View {
    let word: VocabWord
    let showKnownBadge: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(word.word).font(.system(size: 30, weight: .bold))
                if showKnownBadge {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                }
            }
            if let reading = word.reading {
                Text(reading).font(.system(size: 15)).foregroundStyle(.secondary)
            }
            Text(word.meaning).font(.system(size: 15, weight: .medium))
            if let example = word.example {
                Text(example).font(.system(size: 12)).padding(.top, 4)
                if let meaning = word.exampleMeaning {
                    Text(meaning).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
        }
        .lineLimit(3)
        .fixedSize(horizontal: false, vertical: true)
        .textSelection(.disabled)
    }
}
