import Testing
@testable import KotobaCore

@Test func wordIdCombinesWordAndReading() {
    #expect(VocabWord(word: "勉強", reading: "べんきょう", meaning: "học").id == "勉強|べんきょう")
    #expect(VocabWord(word: "ここ", meaning: "chỗ này").id == "ここ|")
}

@Test func speechTextPrefersReading() {
    #expect(VocabWord(word: "勉強", reading: "べんきょう", meaning: "học").speechText == "べんきょう")
    #expect(VocabWord(word: "ここ", meaning: "chỗ này").speechText == "ここ")
}
