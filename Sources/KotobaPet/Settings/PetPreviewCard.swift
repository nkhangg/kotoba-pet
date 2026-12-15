import SwiftUI
import KotobaCore

/// One cat in Settings › Mèo: an animated preview that cycles walk / sit / nap, its name and
/// a checkbox (walking modes) or radio (corner mode). The box puts the cat out or away; the
/// rest of the card opens its profile.
struct PetPreviewCard: View {
    let skin: PetSkin
    let selected: Bool
    let radio: Bool
    /// The box can't be changed (the last cat out).
    let disabled: Bool
    let onToggle: () -> Void
    let onOpen: () -> Void

    private static let poses: [(PetMotion?, SpriteClip?)] = [
        (PetMotion(gait: .walk, heading: .right), nil),
        (nil, SpriteAnimator.meow),
        (PetMotion(gait: .run, heading: .right), nil),
        (nil, SpriteAnimator.sleep(.right)),
    ]

    @State private var hovering = false

    var body: some View {
        VStack(spacing: 8) {
            TimelineView(.periodic(from: .now, by: 3)) { context in
                let pose = Self.poses[Int(context.date.timeIntervalSinceReferenceDate / 3) % Self.poses.count]
                PetView(state: .idle, since: .distantPast, skin: skin,
                        motion: pose.0, facing: .right, activity: pose.1)
                    .frame(width: SpriteSheet.displaySize.width, height: SpriteSheet.displaySize.height)
            }
            .frame(maxWidth: .infinity, minHeight: 96)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.35)))

            HStack(spacing: 6) {
                Button(action: onToggle) {
                    Image(systemName: radio ? (selected ? "largecircle.fill.circle" : "circle")
                                            : (selected ? "checkmark.square.fill" : "square"))
                        .foregroundStyle(selected ? Color.accentColor : .secondary)
                        .font(.title3)
                }
                .buttonStyle(.plain)
                .disabled(disabled)
                .help(selected ? "Cất vào nhà" : "Thả ra màn hình")
                Text(skin.name).font(.callout.weight(.medium))
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(selected ? 0.08 : 0.03)))
        .overlay(RoundedRectangle(cornerRadius: 12)
            .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(hovering ? 0.3 : 0.1),
                          lineWidth: selected ? 2 : 1))
        .contentShape(Rectangle())
        .onTapGesture(perform: onOpen)
        .onHover { hovering = $0 }
        .help("Xem hồ sơ của \(skin.name)")
    }
}
