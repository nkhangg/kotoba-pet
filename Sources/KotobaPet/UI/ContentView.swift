import SwiftUI
import KotobaCore

struct ContentView: View {
    let model: AppModel
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            PetView(state: model.petState, since: model.petStateSince)
                .padding(.top, 16)
                .contentShape(Rectangle())
                .onTapGesture { model.pokePet() }
            VStack(alignment: .leading, spacing: 8) {
                card
                ControlBar(model: model)
                    .opacity(hovering ? 1 : 0)
                    .allowsHitTesting(hovering)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .frame(width: 340)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(alignment: .topLeading) { bubble }
        .background(HoverReader { inside in
            withAnimation(.easeInOut(duration: 0.15)) { hovering = inside }
            if inside { model.userInteracted() }
        })
        .animation(.easeInOut(duration: 0.3), value: model.wordChangeID)
        .animation(.spring(duration: 0.25), value: model.petState)
    }

    @ViewBuilder
    private var card: some View {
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

    @ViewBuilder
    private var bubble: some View {
        if case .poked(let phrase) = model.petState {
            Text(phrase)
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.background, in: Capsule())
                .shadow(radius: 2)
                .offset(x: 70, y: 6)
                .transition(.scale.combined(with: .opacity))
        }
    }
}

private struct ControlBar: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 10) {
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
            Spacer(minLength: 4)
            Text("\(model.setName) · \(model.positionText)  ⏱\(model.remainingText)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.head)
        }
        .buttonStyle(.borderless)
        .disabled(model.current == nil && !model.isAllKnown)
    }
}
