import SwiftUI
import KotobaCore

/// Settings › Vật phẩm: place, put away and check the items.
struct ItemsView: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Đặt đồ ra màn hình cho mèo chơi. Rê chuột vào đồ để kéo đi chỗ khác; bấm vào đồ để cất "
                 + "(bát: đổ đồ ăn; cuộn len: bấm để ném, chuột phải để cất).")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !model.displayMode.isWalking {
                Label("Chỉ dùng được ở chế độ đi lại.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            ForEach(ItemKind.allCases) { kind in
                let placed = model.item(kind)
                HStack(spacing: 10) {
                    PixelIconView(name: PixelIcon.item(kind, in: placed))
                        .frame(width: 56, alignment: .center)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(kind.name).font(.headline)
                        if kind == .bowl, let bowl = placed {
                            Text(bowlText(bowl)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if placed != nil {
                        Button("Cất đi") { model.removeItem(kind) }
                    } else {
                        Button("Đặt ra") { model.requestPlace(kind) }
                            .disabled(!model.displayMode.isWalking)
                    }
                }
            }
            // The teaser is held, not placed: same row, "Cầm lên" instead of "Đặt ra".
            HStack(spacing: 10) {
                PixelIconView(name: "item-wand-feather")
                    .frame(width: 56, alignment: .center)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Cần câu").font(.headline)
                    Text(model.holdingWand ? "Đang cầm: vẫy chuột cho mèo vồ (để yên 1 phút thì tự cất)"
                                           : "Cầm trên tay, túm lông đung đưa dưới chuột")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if model.holdingWand {
                    Button("Cất đi") { model.setHoldingWand(false) }
                } else {
                    Button("Cầm lên") { model.setHoldingWand(true) }
                        .disabled(!model.displayMode.isWalking)
                }
            }
        }
        .frame(maxWidth: 520, alignment: .leading)
    }

    private func bowlText(_ bowl: Item) -> String {
        guard let contents = bowl.bowl, let food = FoodCatalog.food(id: contents.foodID) else {
            return "Bát trống: bấm vào bát trên màn hình để đổ đồ ăn"
        }
        return "Đang có \(contents.portions)/\(Item.bowlCapacity) phần \(food.name)"
    }
}
