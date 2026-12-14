import Foundation
import Testing
@testable import KotobaCore

private func set(_ meanings: [String]) -> VocabSet {
    VocabSet(fileName: "q.json", name: "Q",
             words: meanings.enumerated().map { VocabWord(word: "w\($0.offset)", meaning: $0.element) })
}

@Test func deterministicPickBuildsExpectedChoices() {
    let s = makeSet(6) // meanings m0…m5
    let quiz = try! #require(QuizMaker.make(for: s.words[2], in: s, pick: { _ in 0 }))
    #expect(quiz.choices == ["m2", "m0", "m1", "m3"])
    #expect(quiz.correctIndex == 0)
    #expect(quiz.answer == "m2")
    #expect(quiz.word == s.words[2])
}

@Test func alwaysFourDistinctChoicesWithTheAnswerOnce() {
    let s = makeSet(12)
    for seed in 1...50 {
        var rng = SeededRNG(seed: UInt64(seed))
        let word = s.words[seed % 12]
        let quiz = try! #require(QuizMaker.make(for: word, in: s, pick: { Int.random(in: 0..<$0, using: &rng) }))
        #expect(quiz.choices.count == 4)
        #expect(Set(quiz.choices).count == 4)
        #expect(quiz.choices.filter { $0 == word.meaning }.count == 1)
        #expect(quiz.choices[quiz.correctIndex] == word.meaning)
    }
}

@Test func tooFewDifferentMeaningsGivesNoQuiz() {
    let s = set(["a", "a", "b", "c"])
    #expect(QuizMaker.make(for: s.words[0], in: s) == nil)
}

@Test func meaningsAreComparedTrimmed() {
    let s = set(["a", " a ", "b", "c", "d"])
    let quiz = try! #require(QuizMaker.make(for: s.words[0], in: s, pick: { _ in 0 }))
    #expect(quiz.choices == ["a", "b", "c", "d"])
}
