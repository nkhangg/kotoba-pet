import Foundation
import Testing
@testable import KotobaCore

@Test func freshStoreIsEmpty() {
    let store = ProgressStore(fileURL: makeTempDir().appendingPathComponent("sub/progress.json"))
    #expect(store.selectedSet == nil)
    #expect(store.known(for: "a.json").isEmpty)
    #expect(store.position(for: "a.json") == nil)
}

@Test func roundTripsThroughDisk() {
    let url = makeTempDir().appendingPathComponent("sub/progress.json")
    let a = ProgressStore(fileURL: url)
    a.selectedSet = "a.json"
    a.setKnown(["x|", "y|y"], for: "a.json")
    a.setPosition(7, for: "a.json")

    let b = ProgressStore(fileURL: url)
    #expect(b.selectedSet == "a.json")
    #expect(b.known(for: "a.json") == ["x|", "y|y"])
    #expect(b.position(for: "a.json") == 7)
}

@Test func resetClearsKnownButKeepsPosition() {
    let url = makeTempDir().appendingPathComponent("progress.json")
    let s = ProgressStore(fileURL: url)
    s.setKnown(["x|"], for: "a.json")
    s.setPosition(3, for: "a.json")
    s.reset(set: "a.json")
    let reloaded = ProgressStore(fileURL: url)
    #expect(reloaded.known(for: "a.json").isEmpty)
    #expect(reloaded.position(for: "a.json") == 3)
}

@Test func corruptFileIsBackedUpAndIgnored() throws {
    let dir = makeTempDir()
    let url = dir.appendingPathComponent("progress.json")
    try "garbage".write(to: url, atomically: true, encoding: .utf8)
    let now = Date(timeIntervalSince1970: 1234)
    let store = ProgressStore(fileURL: url, now: now)
    #expect(store.selectedSet == nil)
    #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent("progress.corrupt-1234.json").path))
    #expect(!FileManager.default.fileExists(atPath: url.path))
}

@Test func reviewIsSavedAndResetWithTheSet() throws {
    let url = makeTempDir().appendingPathComponent("progress.json")
    var book = ReviewBook()
    book.shown("a", now: Date(timeIntervalSince1970: 0))
    ProgressStore(fileURL: url).setReview(book, for: "n5.csv")
    let store = ProgressStore(fileURL: url)
    #expect(store.review(for: "n5.csv") == book)
    store.reset(set: "n5.csv")
    #expect(ProgressStore(fileURL: url).review(for: "n5.csv") == ReviewBook())
}

@Test func oldProgressFilesWithoutReviewStillLoad() throws {
    let url = makeTempDir().appendingPathComponent("progress.json")
    try #"{"sets":{"n5.csv":{"known":["a"],"position":3}},"selectedSet":"n5.csv"}"#
        .data(using: .utf8)!.write(to: url)
    let store = ProgressStore(fileURL: url)
    #expect(store.known(for: "n5.csv") == ["a"])
    #expect(store.review(for: "n5.csv") == ReviewBook())
}
