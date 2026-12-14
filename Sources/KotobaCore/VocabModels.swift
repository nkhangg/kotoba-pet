import Foundation

public struct VocabWord: Equatable, Hashable, Sendable {
    public let word: String
    public let reading: String?
    public let meaning: String
    public let example: String?
    public let exampleMeaning: String?

    public init(word: String, reading: String? = nil, meaning: String,
                example: String? = nil, exampleMeaning: String? = nil) {
        self.word = word
        self.reading = reading
        self.meaning = meaning
        self.example = example
        self.exampleMeaning = exampleMeaning
    }

    /// Stable identity used for progress tracking.
    public var id: String { word + "|" + (reading ?? "") }

    /// Text handed to the speech synthesizer.
    public var speechText: String { reading ?? word }
}

public struct VocabSet: Equatable, Sendable {
    /// File name including extension, e.g. "n3-bai1.json". Key for progress.
    public let fileName: String
    public let name: String
    public let words: [VocabWord]

    public init(fileName: String, name: String, words: [VocabWord]) {
        self.fileName = fileName
        self.name = name
        self.words = words
    }
}
