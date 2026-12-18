import Foundation

public struct LoadError: Error, Equatable, Sendable {
    public let fileName: String
    public let reason: String
    public init(fileName: String, reason: String) {
        self.fileName = fileName
        self.reason = reason
    }
}

public struct LoadResult: Equatable, Sendable {
    public var sets: [VocabSet]
    public var errors: [LoadError]
    public init(sets: [VocabSet] = [], errors: [LoadError] = []) {
        self.sets = sets
        self.errors = errors
    }
}

public enum VocabLoader {
    public static func load(folder: URL) -> LoadResult {
        var result = LoadResult()
        for url in jsonFiles(in: folder) {
            let name = url.lastPathComponent
            guard let data = try? Data(contentsOf: url) else {
                result.errors.append(LoadError(fileName: name, reason: "không đọc được file"))
                continue
            }
            switch parse(data: data, fileName: name) {
            case .success(let set): result.sets.append(set)
            case .failure(let error): result.errors.append(error)
            }
        }
        return result
    }

    public static func parse(data: Data, fileName: String) -> Result<VocabSet, LoadError> {
        let raw: RawSet
        do {
            raw = try JSONDecoder().decode(RawSet.self, from: data)
        } catch {
            return .failure(LoadError(fileName: fileName, reason: describe(error)))
        }
        // A word listed twice (same text and reading) is one word: keep the first, so two cats
        // never hold the same word and its review progress is counted once.
        var seen = Set<String>()
        let words = raw.words.compactMap(\.value).compactMap(makeWord).filter { seen.insert($0.id).inserted }
        guard !words.isEmpty else {
            return .failure(LoadError(fileName: fileName, reason: "không có từ hợp lệ"))
        }
        let baseName = (fileName as NSString).deletingPathExtension
        return .success(VocabSet(fileName: fileName, name: clean(raw.name) ?? baseName, words: words))
    }

    /// Cheap change detector: names, sizes and modification dates of the JSON files.
    public static func fingerprint(folder: URL) -> String {
        jsonFiles(in: folder).map { url in
            let v = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let size = v?.fileSize ?? -1
            let mtime = v?.contentModificationDate?.timeIntervalSince1970 ?? 0
            return "\(url.lastPathComponent):\(size):\(mtime)"
        }.joined(separator: "|")
    }

    static func jsonFiles(in folder: URL) -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles])) ?? []
        return urls
            .filter { $0.pathExtension.lowercased() == "json" }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    static func describe(_ error: Error) -> String {
        guard let error = error as? DecodingError else { return error.localizedDescription }
        switch error {
        case .dataCorrupted(let ctx):
            if let underlying = ctx.underlyingError as NSError?,
               let detail = underlying.userInfo[NSDebugDescriptionErrorKey] as? String {
                return "JSON không hợp lệ (\(detail))"
            }
            return "JSON không hợp lệ"
        case .keyNotFound(let key, _):
            return "thiếu trường '\(key.stringValue)'"
        case .typeMismatch(_, let ctx), .valueNotFound(_, let ctx):
            let path = ctx.codingPath.map(\.stringValue).joined(separator: ".")
            return "sai kiểu dữ liệu" + (path.isEmpty ? "" : " tại '\(path)'")
        @unknown default:
            return "lỗi không xác định"
        }
    }

    private static func makeWord(_ raw: RawWord) -> VocabWord? {
        guard let word = clean(raw.word), let meaning = clean(raw.meaning) else { return nil }
        return VocabWord(word: word, reading: clean(raw.reading), meaning: meaning,
                         example: clean(raw.example), exampleMeaning: clean(raw.exampleMeaning))
    }

    private static func clean(_ s: String?) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }
}

// MARK: - Lenient decoding

private struct RawSet: Decodable {
    let name: String?
    let words: [Lossy<RawWord>]

    enum CodingKeys: String, CodingKey { case name, words }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try? c.decode(String.self, forKey: .name)
        words = try c.decode([Lossy<RawWord>].self, forKey: .words)
    }
}

private struct RawWord: Decodable {
    let word, reading, meaning, example, exampleMeaning: String?

    enum CodingKeys: String, CodingKey { case word, reading, meaning, example, exampleMeaning }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        word = try? c.decode(String.self, forKey: .word)
        reading = try? c.decode(String.self, forKey: .reading)
        meaning = try? c.decode(String.self, forKey: .meaning)
        example = try? c.decode(String.self, forKey: .example)
        exampleMeaning = try? c.decode(String.self, forKey: .exampleMeaning)
    }
}

/// Decodes to nil instead of failing the whole array.
private struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}
