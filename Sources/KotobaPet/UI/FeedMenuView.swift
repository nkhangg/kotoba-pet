import SwiftUI
import KotobaCore

/// Opens when the cat is clicked: the shared bag, one button per food the bag has. Stays open
/// after each bite, so several can be given in a row.
struct FeedMenuView: View {
    let model: AppModel
    let cat: PetSlotModel

    var body: some View {
        let foods = FoodCatalog.all.filter { model.bagCount($0.id) > 0 }
        let full = Double(cat.fullness) >= PetNeeds.fullFrom
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Cho ăn").font(.system(size: 14, weight: .semibold))
                Spacer(minLength: 6)
                HStack(spacing: 3) {
                    PixelIconView(name: PixelIcon.mood(cat.mood), fallback: moodIcon)
                    Text("No \(cat.fullness) · Vui \(cat.happiness)")
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                }
                Button { model.closeFeedMenu() } label: {
                    Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .buttonStyle(.plain)
                .help("Đóng")
            }
            if full {
                Text("No căng bụng rồi~").font(.system(size: 12)).foregroundStyle(.white.opacity(0.85))
            } else if foods.isEmpty {
                Text("Trả lời đúng để kiếm đồ ăn").font(.system(size: 12)).foregroundStyle(.white.opacity(0.85))
            } else {
                HStack(spacing: 8) {
                    ForEach(foods) { food in
                        Button { model.feed(cat.slot, foodID: food.id) } label: {
                            VStack(spacing: 1) {
                                PixelIconView(name: PixelIcon.food(food), fallback: food.emoji)
                                Text("\(food.name) ×\(model.bagCount(food.id))").font(.system(size: 10))
                            }
                            .padding(4)
                            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.white.opacity(0.14)))
                        }
                        .buttonStyle(.plain)
                        .help("+\(Int(food.fullness)) no")
                    }
                }
            }
        }
    }

    private var moodIcon: String {
        switch cat.mood {
        case .happy: return "😺"
        case .normal: return "🐱"
        case .sluggish: return "😿"
        }
    }
}
