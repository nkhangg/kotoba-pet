import Foundation

public struct SetProgress: Codable, Equatable, Sendable {
    public var known: [String]
    public var position: Int?
    /// Spaced review of the set's words (absent in files from before it existed).
    public var review: ReviewBook?
    public init(known: [String] = [], position: Int? = nil, review: ReviewBook? = nil) {
        self.known = known
        self.position = position
        self.review = review
    }
}

public struct ProgressData: Codable, Equatable, Sendable {
    public var sets: [String: SetProgress]
    public var selectedSet: String?
    public init(sets: [String: SetProgress] = [:], selectedSet: String? = nil) {
        self.sets = sets
        self.selectedSet = selectedSet
    }
}

/// Known words + position per set, persisted as JSON. Every mutation saves immediately.
public final class ProgressStore {
    public let fileURL: URL
    public private(set) var data: ProgressData

    public init(fileURL: URL, now: Date = Date()) {
        self.fileURL = fileURL
        guard let raw = try? Data(contentsOf: fileURL) else {
            data = ProgressData()
            return
        }
        if let decoded = try? JSONDecoder().decode(ProgressData.self, from: raw) {
            data = decoded
        } else {
            let backup = fileURL.deletingLastPathComponent()
                .appendingPathComponent("progress.corrupt-\(Int(now.timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            data = ProgressData()
        }
    }

    public var selectedSet: String? {
        get { data.selectedSet }
        set { data.selectedSet = newValue; persist() }
    }

    public func known(for set: String) -> Set<String> { Set(data.sets[set]?.known ?? []) }

    public func setKnown(_ ids: Set<String>, for set: String) {
        data.sets[set, default: SetProgress()].known = ids.sorted()
        persist()
    }

    public func position(for set: String) -> Int? { data.sets[set]?.position }

    public func setPosition(_ position: Int?, for set: String) {
        data.sets[set, default: SetProgress()].position = position
        persist()
    }

    public func review(for set: String) -> ReviewBook { data.sets[set]?.review ?? ReviewBook() }

    public func setReview(_ review: ReviewBook, for set: String) {
        data.sets[set, default: SetProgress()].review = review
        persist()
    }

    public func reset(set: String) {
        data.sets[set]?.known = []
        data.sets[set]?.review = nil
        persist()
    }

    public func save() throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(data).write(to: fileURL, options: .atomic)
    }

    private func persist() { try? save() }
}
