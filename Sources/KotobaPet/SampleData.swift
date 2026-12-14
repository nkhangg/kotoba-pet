import Foundation

enum SampleData {
    /// On first launch (folder missing), create the folder with one sample set.
    static func installIfNeeded(at folder: URL) {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: folder.path) else { return }
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        try? json.write(to: folder.appendingPathComponent("sample-n5.json"), atomically: true, encoding: .utf8)
    }

    static let json = """
    {
      "name": "Mẫu N5",
      "words": [
        { "word": "学校", "reading": "がっこう", "meaning": "trường học" },
        { "word": "先生", "reading": "せんせい", "meaning": "giáo viên" },
        { "word": "友達", "reading": "ともだち", "meaning": "bạn bè" },
        { "word": "食べる", "reading": "たべる", "meaning": "ăn",
          "example": "朝ごはんを食べます。", "exampleMeaning": "Tôi ăn sáng." },
        { "word": "飲む", "reading": "のむ", "meaning": "uống" },
        { "word": "水", "reading": "みず", "meaning": "nước" },
        { "word": "時間", "reading": "じかん", "meaning": "thời gian" },
        { "word": "天気", "reading": "てんき", "meaning": "thời tiết",
          "example": "今日はいい天気ですね。", "exampleMeaning": "Hôm nay trời đẹp nhỉ." },
        { "word": "勉強", "reading": "べんきょう", "meaning": "học tập",
          "example": "毎日日本語を勉強します。", "exampleMeaning": "Mỗi ngày tôi học tiếng Nhật." },
        { "word": "約束", "reading": "やくそく", "meaning": "lời hứa, hẹn" }
      ]
    }
    """
}
