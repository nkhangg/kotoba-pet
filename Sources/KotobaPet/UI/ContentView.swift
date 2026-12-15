import SwiftUI
import KotobaCore

struct ContentView: View {
    let model: AppModel
    @State private var hovering = false
    @State private var strokes = StrokeDetector()

    /// Corner mode shows one cat: slot 0.
    private var cat: PetSlotModel { model.cats[0] }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            PetView(state: cat.petState, since: cat.petStateSince, skin: cat.skin,
                    activity: cat.activityClip, hungry: cat.isHungry)
                .frame(width: SpriteSheet.displaySize.width, height: SpriteSheet.displaySize.height)
                .contentShape(Rectangle())
                .onTapGesture { model.pokePet(cat.slot) }
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let p):
                        if strokes.feed(x: p.x, now: Date()) { model.strokePet(cat.slot) }
                    case .ended:
                        strokes.reset()
                    }
                }
            card
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .padding(.vertical, 10)
        .frame(width: 320)
        .background(background)
        .overlay { if cat.quizPhase == .asking { PulsingBorder(cornerRadius: 14) } }
        .overlay(alignment: .topTrailing) {
            if hovering && cat.quiz == nil {
                ControlBar(model: model, cat: cat)
                    .padding(6)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .topLeading) { bubble }
        .background(HoverReader { inside in
            withAnimation(.easeInOut(duration: 0.15)) { hovering = inside }
            if inside { model.userInteracted() }
            if !inside { model.closeFeedMenu() }
        })
        .environment(\.colorScheme, .dark) // light text on the tinted glass
        .animation(.easeInOut(duration: 0.3), value: cat.wordChangeID)
        .animation(.spring(duration: 0.25), value: cat.petState)
    }

    /// Tinted glass: see-through when idle, darker on hover so the controls are easy to hit.
    private var background: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.black.opacity(hovering ? max(model.backgroundOpacity, 0.6) : model.backgroundOpacity))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08))
            )
    }

    @ViewBuilder
    private var card: some View {
        Group {
            if cat.quiz != nil {
                QuizCardView(cat: cat, interactive: true) { model.answerQuiz(cat.slot, choice: $0) }
            } else if model.feedingSlot == cat.slot {
                FeedMenuView(model: model, cat: cat)
            } else if !model.hasSets {
                Text("Chưa có từ nào~\nThả file JSON vào thư mục nhé!")
                    .font(.system(size: 14))
                    .onTapGesture { model.openFolder() }
            } else if model.isAllKnown {
                Text("Hết từ rồi! Chọn bộ khác nhé")
                    .font(.system(size: 15, weight: .semibold))
            } else if let word = cat.word {
                VocabCardView(word: word, showKnownBadge: cat.isKnown, revealed: cat.meaningShown)
                    .id(cat.wordChangeID)
                    .transition(.opacity)
            }
        }
        .foregroundStyle(.white)
        .modifier(LegibleText())
    }

    @ViewBuilder
    private var bubble: some View {
        if case .poked(let phrase) = cat.petState {
            Text(phrase)
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.black.opacity(0.75), in: Capsule())
                .offset(x: 62, y: -4)
                .transition(.scale.combined(with: .opacity))
        } else if let line = cat.chatter, cat.quiz == nil {
            SpeechBubble(text: line)
                .offset(x: 62, y: -14)
                .transition(.scale(scale: 0.6, anchor: .bottomLeading).combined(with: .opacity))
        }
    }
}

/// Compact controls that float over the top-right corner while hovering.
struct ControlBar: View {
    let model: AppModel
    let cat: PetSlotModel

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: 8) {
                Button { model.prev(cat.slot) } label: { Image(systemName: "chevron.left") }
                Button { model.next(cat.slot) } label: { Image(systemName: "chevron.right") }
                Button { model.speak(cat.slot) } label: { Image(systemName: "speaker.wave.2.fill") }
                    .disabled(!model.speechAvailable)
                    .help(model.speechAvailable
                          ? "Phát âm"
                          : "Cài giọng tiếng Nhật trong System Settings › Accessibility › Spoken Content")
                Button { model.toggleKnown(cat.slot) } label: {
                    Image(systemName: cat.isKnown ? "checkmark.circle.fill" : "checkmark.circle")
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .buttonStyle(.borderless)
            .disabled(cat.word == nil && !model.isAllKnown)
            Text("\(cat.positionText)  ⏱\(cat.remainingText)")
                .font(.system(size: 10).monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .help(model.setName)
    }
}

/// Tight outline + soft halo so white text stays readable on any wallpaper.
struct LegibleText: ViewModifier {
    func body(content: Content) -> some View {
        content
            .shadow(color: .black.opacity(0.9), radius: 0.8, x: 0, y: 0.5)
            .shadow(color: .black.opacity(0.5), radius: 3, x: 0, y: 1)
    }
}
