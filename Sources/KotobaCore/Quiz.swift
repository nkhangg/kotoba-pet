import Foundation

/// A word and four Vietnamese meanings to choose from.
public struct Quiz: Equatable, Sendable {
    public let word: VocabWord
    public let choices: [String]
    public let correctIndex: Int
    public var answer: String { choices[correctIndex] }
}

public enum QuizMaker {
    public static let choiceCount = 4

    /// Wrong choices are other meanings from the same set, never equal to the answer (compared
    /// trimmed). Nil when the set has fewer than four different meanings.
    /// `pick(n)` returns a number in 0..<n.
    public static func make(for word: VocabWord, in set: VocabSet,
                            pick: (Int) -> Int = { Int.random(in: 0..<$0) }) -> Quiz? {
        let correct = word.meaning.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !correct.isEmpty else { return nil }
        var seen: Set<String> = [correct]
        var pool: [String] = []
        for other in set.words {
            let meaning = other.meaning.trimmingCharacters(in: .whitespacesAndNewlines)
            if !meaning.isEmpty, seen.insert(meaning).inserted { pool.append(meaning) }
        }
        guard pool.count >= choiceCount - 1 else { return nil }
        var choices: [String] = []
        for _ in 0..<(choiceCount - 1) { choices.append(pool.remove(at: pick(pool.count))) }
        let correctIndex = pick(choiceCount)
        choices.insert(correct, at: correctIndex)
        return Quiz(word: word, choices: choices, correctIndex: correctIndex)
    }
}
