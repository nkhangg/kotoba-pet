import SwiftUI
import KotobaCore

/// One cat's profile, opened from Settings › Mèo: needs, mood and history.
struct PetProfileView: View {
    let model: AppModel
    let skin: PetSkin

    var body: some View {
        // Needs change by the minute and the store isn't observed: re-read every second.
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(alignment: .leading, spacing: 18) {
                ProfileCard(profile: model.profile(skin)) { model.setResting(skin, $0) }
            }
        }
    }
}

private struct ProfileCard: View {
    let profile: PetProfile
    let setResting: (Bool) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(spacing: 8) {
                PetView(state: profile.state ?? .idle, since: .distantPast, skin: profile.skin,
                        motion: nil, facing: .right, activity: profile.state == nil ? SpriteAnimator.sleep(.right) : nil,
                        hungry: profile.hungry)
                    .frame(width: SpriteSheet.displaySize.width, height: SpriteSheet.displaySize.height)
                    .frame(width: 140, height: 120)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.black.opacity(0.35)))
                Label(placeText, systemImage: placeIcon)
                    .font(.caption).foregroundStyle(.secondary)
                Picker("Hoạt động", selection: Binding(get: { profile.resting }, set: setResting)) {
                    Text("Tự do").tag(false)
                    Text("Ngủ").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 140)
                .help("Ngủ: nằm ngủ tại chỗ, không đi, không chơi, không đố. Vẫn vuốt ve và cho ăn được.")
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(profile.skin.name).font(.title2.weight(.semibold))
                    PixelIconView(name: PixelIcon.mood(profile.mood))
                    Text(moodText).foregroundStyle(.secondary)
                }
                if let since = profile.since {
                    Text("Nuôi từ \(since.formatted(date: .long, time: .omitted))")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Meter(title: "No", value: profile.fullness, tint: .orange,
                      note: profile.hungry ? "Đang đói — Vui giảm 4 mỗi giờ" : nil)
                Meter(title: "Vui", value: profile.happiness, tint: .pink,
                      note: profile.mood == .sluggish ? "Ù lì: nằm nhiều, đi chậm, không chơi" : nil)
                if let word = profile.word {
                    HStack(spacing: 6) {
                        Text("Đang cầm:").foregroundStyle(.secondary)
                        Text(word.word).font(.headline)
                        Text(word.meaning).foregroundStyle(.secondary).lineLimit(1)
                    }
                    .font(.callout)
                }
            }
        }

        GroupBox {
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 8) {
                GridRow {
                    stat("Trả lời đúng", .correct, "checkmark.circle")
                    stat("Trả lời sai", .wrong, "xmark.circle")
                }
                GridRow {
                    stat("Hết giờ", .timedOut, "hourglass")
                    stat("Được cho ăn", .fed, "hand.raised")
                }
                GridRow {
                    stat("Tự ăn ở bát", .ateFromBowl, "fork.knife")
                    stat("Uống nước", .drank, "drop")
                    stat("Đập bóng", .kickedBall, "circle.circle")
                }
                GridRow {
                    stat("Ngủ nệm / vào hộp", .rested, "bed.double")
                    stat("Leo trụ cào", .climbed, "arrow.up.to.line")
                    stat("Được vuốt ve", .petted, "heart")
                }
                GridRow {
                    stat("Vồ cần câu", .playedWand, "wand.and.rays")
                    stat("Bị chọc giận", .angered, "flame")
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text("Thành tích").font(.headline)
        }

        if let rate = correctRate {
            Text("Tỉ lệ trả lời đúng: \(rate)%").font(.callout).foregroundStyle(.secondary)
        }

        Text("Vui giảm khi trả lời sai (−10), hết giờ (−5), bị chọc giận (−5) hoặc đói lâu; tăng khi được ăn (+5, súp +15), "
             + "chơi bóng (+8), ngủ nệm hay ngồi hộp (+5), được vuốt ve (+2, mỗi phút một lần).")
            .font(.caption).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var placeText: String {
        if !profile.isOut { return "Đang nghỉ trong nhà" }
        return profile.resting ? "Đang ngủ trên màn hình" : "Đang dạo màn hình"
    }

    private var placeIcon: String {
        if !profile.isOut { return "house" }
        return profile.resting ? "moon.zzz" : "figure.walk"
    }

    private var moodText: String {
        switch profile.mood {
        case .happy: return "Vui vẻ"
        case .normal: return "Bình thường"
        case .sluggish: return "Ù lì"
        }
    }

    private var correctRate: Int? {
        let s = profile.stats
        let total = s.count(.correct) + s.count(.wrong) + s.count(.timedOut)
        return total == 0 ? nil : Int((Double(s.count(.correct)) / Double(total) * 100).rounded())
    }

    private func stat(_ title: String, _ event: PetStats.Event, _ icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 18)
            Text(title)
            Spacer(minLength: 12)
            Text("\(profile.stats.count(event))").monospacedDigit().fontWeight(.semibold)
        }
        .frame(minWidth: 200)
    }
}

/// A labelled 0–100 bar.
private struct Meter: View {
    let title: String
    let value: Int
    let tint: Color
    var note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title).font(.callout.weight(.medium))
                Spacer()
                Text("\(value)/100").monospacedDigit().foregroundStyle(.secondary)
            }
            ProgressView(value: Double(value), total: 100).tint(tint)
            if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: 320)
    }
}
