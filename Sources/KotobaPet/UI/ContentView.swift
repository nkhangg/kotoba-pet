import SwiftUI
import KotobaCore

struct ContentView: View {
    let model: AppModel
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            PetView(state: model.petState, since: model.petStateSince, breed: model.catBreed,
                    activity: model.activityClip)
                .frame(width: CatSheet.displaySize.width, height: CatSheet.displaySize.height)
                .contentShape(Rectangle())
                .onTapGesture { model.pokePet() }
            card
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 8)
        .padding(.trailing, 14)
        .padding(.vertical, 10)
        .frame(width: 320)
        .background(background)
        .overlay(alignment: .topTrailing) {
            if hovering {
                ControlBar(model: model)
                    .padding(6)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .topLeading) { bubble }
        .background(HoverReader { inside in
            withAnimation(.easeInOut(duration: 0.15)) { hovering = inside }
            if inside { model.userInteracted() }
        })
        .environment(\.colorScheme, .dark) // light text on the tinted glass
        .animation(.easeInOut(duration: 0.3), value: model.wordChangeID)
        .animation(.spring(duration: 0.25), value: model.petState)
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
            if !model.hasSets {
                Text("Chưa có từ nào~\nThả file JSON vào thư mục nhé!")
                    .font(.system(size: 14))
                    .onTapGesture { model.openFolder() }
            } else if model.isAllKnown {
                Text("Hết từ rồi! Chọn bộ khác nhé")
                    .font(.system(size: 15, weight: .semibold))
            } else if let word = model.current {
                VocabCardView(word: word, showKnownBadge: model.currentIsKnown)
                    .id(model.wordChangeID)
                    .transition(.opacity)
            }
        }
        .foregroundStyle(.white)
        .modifier(LegibleText())
    }

    @ViewBuilder
    private var bubble: some View {
        if case .poked(let phrase) = model.petState {
            Text(phrase)
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.black.opacity(0.75), in: Capsule())
                .offset(x: 62, y: -4)
                .transition(.scale.combined(with: .opacity))
        }
    }
}

/// Compact controls that float over the top-right corner while hovering.
struct ControlBar: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: 8) {
                Button(action: model.prev) { Image(systemName: "chevron.left") }
                Button(action: model.next) { Image(systemName: "chevron.right") }
                Button(action: model.speak) { Image(systemName: "speaker.wave.2.fill") }
                    .disabled(!model.speechAvailable)
                    .help(model.speechAvailable
                          ? "Phát âm"
                          : "Cài giọng tiếng Nhật trong System Settings › Accessibility › Spoken Content")
                Button(action: model.toggleKnown) {
                    Image(systemName: model.currentIsKnown ? "checkmark.circle.fill" : "checkmark.circle")
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .buttonStyle(.borderless)
            .disabled(model.current == nil && !model.isAllKnown)
            Text("\(model.positionText)  ⏱\(model.remainingText)")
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
