import SwiftUI
import KotobaCore

/// One cat in Settings › Mèo: an animated preview that cycles walk / sit / nap, its name and
/// a checkbox (walking modes) or radio (corner mode).
struct CatPreviewCard: View {
    let skin: CatSkin
    let selected: Bool
    let radio: Bool
    let disabled: Bool
    let action: () -> Void

    private static let poses: [(CatMotion?, CatClip?)] = [
        (CatMotion(gait: .walk, heading: .right), nil),
        (nil, CatAnimator.meow),
        (CatMotion(gait: .run, heading: .right), nil),
        (nil, CatAnimator.sleep(.right)),
    ]

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                TimelineView(.periodic(from: .now, by: 3)) { context in
                    let pose = Self.poses[Int(context.date.timeIntervalSinceReferenceDate / 3) % Self.poses.count]
                    PetView(state: .idle, since: .distantPast, skin: skin,
                            motion: pose.0, facing: .right, activity: pose.1)
                        .frame(width: CatSheet.displaySize.width, height: CatSheet.displaySize.height)
                }
                .frame(maxWidth: .infinity, minHeight: 96)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.black.opacity(0.35)))

                HStack(spacing: 6) {
                    Image(systemName: radio ? (selected ? "largecircle.fill.circle" : "circle")
                                            : (selected ? "checkmark.square.fill" : "square"))
                        .foregroundStyle(selected ? Color.accentColor : .secondary)
                    Text(skin.name).font(.callout.weight(.medium))
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(selected ? 0.08 : 0.03)))
            .overlay(RoundedRectangle(cornerRadius: 12)
                .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.1), lineWidth: selected ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.6 : 1)
    }
}
