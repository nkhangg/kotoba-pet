import Foundation
import Testing
@testable import KotobaCore

private func parse(_ json: String, file: String = "a.json") -> Result<VocabSet, LoadError> {
    VocabLoader.parse(data: Data(json.utf8), fileName: file)
}

@Test func parsesValidSet() throws {
    let r = parse("""
    {"name":"N3","words":[
      {"word":"勉強","reading":"べんきょう","meaning":"học tập",
       "example":"毎日勉強します。","exampleMeaning":"Học mỗi ngày."},
      {"word":"約束","meaning":"lời hứa"}]}
    """)
    let set = try r.get()
    #expect(set.name == "N3")
    #expect(set.fileName == "a.json")
    #expect(set.words.count == 2)
    #expect(set.words[0].example == "毎日勉強します。")
    #expect(set.words[1].reading == nil)
}

@Test func missingNameFallsBackToFileName() throws {
    let set = try parse(#"{"words":[{"word":"水","meaning":"nước"}]}"#, file: "n5-bai1.json").get()
    #expect(set.name == "n5-bai1")
}

@Test func skipsInvalidWordsAndBlanksOptionalFields() throws {
    let set = try parse("""
    {"words":[
      {"word":"水","meaning":"nước","reading":"  ","example":""},
      {"word":"","meaning":"x"},
      {"meaning":"no word"},
      {"word":"no meaning"},
      {"word":123,"meaning":"wrong type"},
      "not an object"]}
    """).get()
    #expect(set.words == [VocabWord(word: "水", meaning: "nước")])
}

@Test func malformedJSONReportsError() {
    guard case .failure(let e) = parse("{ not json") else { Issue.record("expected failure"); return }
    #expect(e.fileName == "a.json")
    #expect(e.reason.hasPrefix("JSON không hợp lệ"))
}

@Test func missingWordsKeyReportsError() {
    guard case .failure(let e) = parse(#"{"name":"x"}"#) else { Issue.record("expected failure"); return }
    #expect(e.reason == "thiếu trường 'words'")
}

@Test func noValidWordsReportsError() {
    guard case .failure(let e) = parse(#"{"words":[{"word":"x"}]}"#) else { Issue.record("expected failure"); return }
    #expect(e.reason == "không có từ hợp lệ")
}

@Test func loadsFolderSortedAndCollectsErrors() throws {
    let dir = makeTempDir()
    try #"{"words":[{"word":"b","meaning":"b"}]}"#.write(to: dir.appendingPathComponent("b.json"), atomically: true, encoding: .utf8)
    try #"{"words":[{"word":"a","meaning":"a"}]}"#.write(to: dir.appendingPathComponent("a.json"), atomically: true, encoding: .utf8)
    try "{oops".write(to: dir.appendingPathComponent("broken.json"), atomically: true, encoding: .utf8)
    try "ignore me".write(to: dir.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)

    let result = VocabLoader.load(folder: dir)
    #expect(result.sets.map(\.fileName) == ["a.json", "b.json"])
    #expect(result.errors.map(\.fileName) == ["broken.json"])
}

@Test func missingFolderLoadsNothing() {
    let result = VocabLoader.load(folder: URL(fileURLWithPath: "/nonexistent-\(UUID().uuidString)"))
    #expect(result.sets.isEmpty && result.errors.isEmpty)
}

@Test func fingerprintChangesWhenFileChanges() throws {
    let dir = makeTempDir()
    let file = dir.appendingPathComponent("a.json")
    try "{}".write(to: file, atomically: true, encoding: .utf8)
    let before = VocabLoader.fingerprint(folder: dir)
    #expect(before == VocabLoader.fingerprint(folder: dir))
    try "{\"words\":[]}".write(to: file, atomically: true, encoding: .utf8)
    #expect(before != VocabLoader.fingerprint(folder: dir))
}

@Test func aWordListedTwiceIsKeptOnce() throws {
    let set = try parse("""
    {"words":[{"word":"〜でいらっしゃいます","meaning":"là"},{"word":"水","meaning":"nước"},
              {"word":"〜でいらっしゃいます","meaning":"là (bài 50)"}]}
    """).get()
    #expect(set.words.map(\.word) == ["〜でいらっしゃいます", "水"])
    #expect(set.words[0].meaning == "là")
}
