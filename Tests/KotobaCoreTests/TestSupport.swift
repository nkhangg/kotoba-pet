import Foundation
@testable import KotobaCore

/// Deterministic RNG (SplitMix64) for shuffle tests.
struct SeededRNG: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

func makeSet(_ n: Int, fileName: String = "t.json") -> VocabSet {
    VocabSet(fileName: fileName, name: "T",
             words: (0..<n).map { VocabWord(word: "w\($0)", meaning: "m\($0)") })
}

func makeTempDir() -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("kotoba-tests-\(UUID().uuidString)")
    try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}
