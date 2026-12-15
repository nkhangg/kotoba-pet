import AppKit
import SwiftUI
import KotobaCore

/// Walking-mode content: a small sign above the cat; the full card while hovered.
struct WalkerView: View {
    let model: AppModel
    let cat: PetSlotModel
    let walker: WalkerState

    /// The hosting view never resizes (see FlockController); content sits bottom-left in it.
    static let hostSize = CGSize(width: 270, height: 320)

    private static let titleFont = NSFont.systemFont(ofSize: 22, weight: .bold)
    private static let subtitleFont = NSFont.systemFont(ofSize: 11)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if cat.quiz != nil {
                // One size whether hovered or not: hovering only makes the choices clickable.
                quizSign.padding(.bottom, walker.signLift)
            } else if walker.isExpanded {
                expandedCard.padding(.bottom, 4)
            } else if !signTitle.isEmpty {
                sign
                    .id(cat.wordChangeID)
                    .transition(.opacity)
                    .padding(.bottom, walker.signLift)
            }
            PetView(state: cat.petState, since: cat.petStateSince, skin: cat.skin,
                    motion: walker.motion, facing: walker.facing, activity: walker.scriptClip ?? cat.activityClip,
                    hungry: cat.isHungry)
                .frame(width: SpriteSheet.displaySize.width, height: SpriteSheet.displaySize.height)
                .overlay(alignment: .bottom) {
                    if walker.inBox { PixelIconView(name: "item-box-front", scale: PixelIcon.scale(of: .box)) }
                }
                .overlay(alignment: .topLeading) {
                    if let line = cat.chatter, cat.quiz == nil {
                        SpeechBubble(text: line)
                            .offset(x: 60, y: 10)
                            .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
                    }
                }
                .animation(.spring(duration: 0.3), value: cat.chatter)
                .contentShape(Rectangle())
                .onTapGesture { model.pokePet(cat.slot) }
        }
        .animation(.easeInOut(duration: 0.3), value: cat.wordChangeID)
        .animation(.easeOut(duration: 0.2), value: walker.signLift)
        .fixedSize()
        .onGeometryChange(for: CGSize.self) { $0.size } action: { walker.contentSize = $0 }
        .frame(width: Self.hostSize.width, height: Self.hostSize.height, alignment: .bottomLeading)
        .environment(\.colorScheme, .dark)
    }

    private var sign: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(signTitle).font(.system(size: 22, weight: .bold)).lineLimit(2)
            ForEach(Array(subtitleLines.enumerated()), id: \.offset) { _, line in
                Text(line).font(.system(size: 11)).foregroundStyle(.white.opacity(0.85)).lineLimit(3)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .truncationMode(.tail)
        .frame(width: signWidth, alignment: .leading)
        .foregroundStyle(.white)
        .modifier(LegibleText())
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(Color.black.opacity(model.backgroundOpacity)))
    }

    /// The question card. Clicks only reach it while hovered (the overlay ignores the mouse otherwise).
    private var quizSign: some View {
        QuizCardView(cat: cat, interactive: walker.isExpanded) { model.answerQuiz(cat.slot, choice: $0) }
            .frame(width: Self.maxSignWidth, alignment: .leading)
            .foregroundStyle(.white)
            .modifier(LegibleText())
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.black.opacity(max(model.backgroundOpacity, 0.8))))
            .overlay { if cat.quizPhase == .asking { PulsingBorder(cornerRadius: 10) } }
    }

    private var expandedCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Spacer(minLength: 0)
                ControlBar(model: model, cat: cat)
            }
            Group {
                if model.feedingSlot == cat.slot {
                    FeedMenuView(model: model, cat: cat)
                } else if let word = cat.word, !model.isAllKnown {
                    VocabCardView(word: word, showKnownBadge: cat.isKnown)
                } else {
                    Text(signTitle).font(.system(size: 15, weight: .semibold))
                }
            }
            .foregroundStyle(.white)
            .modifier(LegibleText())
        }
        .padding(10)
        .frame(width: 260, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.black.opacity(max(model.backgroundOpacity, 0.6))))
    }

    private var signTitle: String {
        if case .poked(let phrase) = cat.petState { return phrase }
        if !model.hasSets { return "Chưa có từ nào~" }
        if model.isAllKnown { return "Hết từ rồi!" }
        return cat.word?.word ?? ""
    }

    private var signSubtitle: String? {
        if case .poked = cat.petState { return nil }
        guard model.hasSets, !model.isAllKnown, let word = cat.word else { return nil }
        if !cat.meaningShown { return Self.recallPrompt } // recall first; hovering shows it all
        return [word.reading, word.meaning].compactMap { $0 }.joined(separator: " · ")
    }

    static let recallPrompt = "nghĩa là gì nhỉ?"

    /// Widest the sign gets; longer text wraps onto more lines instead of being cut off.
    private static let maxSignWidth: CGFloat = 200

    private static func width(_ text: String, _ font: NSFont) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width
    }

    /// "reading · meaning" on one line when it fits; otherwise reading and meaning on their own lines.
    private var subtitleLines: [String] {
        guard let subtitle = signSubtitle, !subtitle.isEmpty else { return [] }
        if !cat.meaningShown || Self.width(subtitle, Self.subtitleFont) <= Self.maxSignWidth { return [subtitle] }
        guard let word = cat.word else { return [subtitle] }
        return [word.reading, word.meaning].compactMap { $0 }.filter { !$0.isEmpty }
    }

    private var signWidth: CGFloat {
        let widths = [Self.width(signTitle, Self.titleFont)] + subtitleLines.map { Self.width($0, Self.subtitleFont) }
        return min(Self.maxSignWidth, ceil(widths.max() ?? 0) + 2)
    }
}
