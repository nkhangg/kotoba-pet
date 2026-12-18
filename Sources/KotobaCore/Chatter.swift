import Foundation

/// One cat's speech bubble: now and then a line that fits how it feels, and a line right away
/// when something happens to it (eating, petting, answers…). Pure: time and randomness injected.
public final class Chatter {
    public struct Context: Equatable, Sendable {
        public var mood: Mood
        public var hungry: Bool
        public init(mood: Mood, hungry: Bool) { self.mood = mood; self.hungry = hungry }
    }

    public enum Event: Equatable, Sendable {
        case ate(treat: Bool), drank, refused, purring, wokeUp, climbed, scratched, swatting, yarnFell, loved, correct, wrong, timedOut, kickedBall, caughtFeather
        /// Got angry from being poked; also when it turns down petting or food while still cross.
        case angry, grumpy
    }

    /// Time between idle lines.
    public static let gap: ClosedRange<TimeInterval> = 40...110
    /// When a line was due but the cat was busy.
    public static let retry: ClosedRange<TimeInterval> = 5...15
    public static let showSeconds: TimeInterval = 3.5

    public static let normalLines = ["Meo~", "Mew mew", "Meo meo?", "Hôm nay học gì nè?", "Đi dạo chút~"]
    public static let happyLines = ["Meo meo~ ♪", "Vui quá à!", "Yêu chủ nhất!", "Hôm nay đẹp trời ghê", "Học tiếp đi nào!"]
    public static let sadLines = ["Buồn quá…", "Chán ghê…", "Chẳng muốn làm gì", "Ai chơi với tui đi…"]
    public static let hungryLines = ["Đói quá…", "Cho ăn đi mà~", "Bụng kêu rột rột", "Thèm cá khô ghê…"]

    public static func lines(for context: Context) -> [String] {
        let mood: [String]
        switch context.mood {
        case .happy: mood = happyLines
        case .normal: mood = normalLines
        case .sluggish: mood = sadLines
        }
        return context.hungry ? hungryLines + mood : mood
    }

    public static func eventLines(_ event: Event) -> [String] {
        switch event {
        case .ate(let treat): return treat ? ["Súp ngon tuyệt!", "Đỉnh quá trời!"] : ["Măm măm~", "Ngon quá!", "Cảm ơn nha!"]
        case .drank: return ["Ực ực~", "Mát ghê~", "Khát quá trời~"]
        case .purring: return ["Gừ gừ~", "Êm quá à~", "Zzz…", "Đệm ấm ghê~"]
        case .wokeUp: return ["Oáp~", "Ngủ đã ghê~", "Ưm… mấy giờ rồi?"]
        case .climbed: return ["Cao quá trời~", "Thấy hết luôn nè!", "Tui là vua~"]
        case .scratched: return ["Cào cào~", "Sướng móng ghê~", "Mài móng tí~"]
        case .swatting: return ["Lủng lẳng kìa~", "Đánh nè!", "Bắt được hông ta?"]
        case .yarnFell: return ["Ối, rớt rồi!", "Ủa, nó chạy đâu rồi?", "Đuổi theo nào!"]
        case .refused: return ["No rồi mà!", "Hết nổi rồi~"]
        case .loved: return ["Gừ gừ~", "Sướng ghê~", "Vuốt nữa đi~"]
        case .correct: return ["Giỏi quá!", "Đúng rồi nè!"]
        case .wrong: return ["Sai mất rồi…", "Huhu…"]
        case .timedOut: return ["Quên mất tiêu…", "Ơ kìa…"]
        case .kickedBall: return ["Bắt được rồi!", "Hihi~"]
        case .caughtFeather: return ["Bắt được rồi!", "Của tui!", "Nữa đi nữa đi!"]
        case .angry: return ["Hứ!!", "Đừng chọc nữa!", "Grừ…!", "Phiền quá đi!"]
        case .grumpy: return ["Đang giận đó!", "Hông chơi!", "Hứ, kệ tui"]
        }
    }

    /// What it is saying right now (nil: quiet).
    public private(set) var line: String?
    private var lineUntil = Date.distantPast
    private var nextAt: Date
    private var rng: any RandomNumberGenerator

    public init(now: Date, rng: any RandomNumberGenerator = SystemRandomNumberGenerator()) {
        self.rng = rng
        nextAt = now
        nextAt = now.addingTimeInterval(random(Self.gap))
    }

    /// Something happened: say it now.
    public func say(_ event: Event, now: Date) {
        show(pick(Self.eventLines(event)), now: now)
    }

    /// The line to show now. `allowed` is false while the cat is busy (quiz, sleeping…): it
    /// keeps quiet and an idle line waits a little.
    @discardableResult
    public func update(now: Date, context: Context, allowed: Bool) -> String? {
        if line != nil, now >= lineUntil { line = nil }
        if line == nil, now >= nextAt {
            if allowed {
                show(pick(Self.lines(for: context)), now: now)
            } else {
                nextAt = now.addingTimeInterval(random(Self.retry))
            }
        }
        return allowed ? line : nil
    }

    private func show(_ text: String, now: Date) {
        line = text
        lineUntil = now.addingTimeInterval(Self.showSeconds)
        nextAt = lineUntil.addingTimeInterval(random(Self.gap))
    }

    private func pick(_ lines: [String]) -> String { lines.randomElement(using: &rng) ?? "Meo~" }
    private func random(_ range: ClosedRange<TimeInterval>) -> TimeInterval { .random(in: range, using: &rng) }
}
