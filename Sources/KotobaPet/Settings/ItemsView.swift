import SwiftUI
import KotobaCore

/// Settings › Vật phẩm: place, put away and check the items.
struct ItemsView: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Đặt đồ ra màn hình cho mèo chơi. Rê chuột vào đồ để kéo đi chỗ khác; bấm vào đồ để cất "
                 + "(bát: đổ đồ ăn hoặc nước; máy cho ăn: chọn món, hết thì máy tự lấy trong túi đổ thêm; "
                 + "cuộn len: bấm để ném, chuột phải để cất). Mỗi thứ đặt được nhiều cái.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !model.displayMode.isWalking {
                Label("Chỉ dùng được ở chế độ đi lại.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            ForEach(ItemKind.allCases) { kind in
                let placed = model.items(of: kind)
                HStack(spacing: 10) {
                    let icon = PixelIcon.item(kind, in: placed.first)
                    PixelIconView(name: icon, scale: Self.listScale(icon))
                        .frame(width: 56, alignment: .center)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(placed.count > 1 ? "\(kind.name) ×\(placed.count)" : kind.name).font(.headline)
                        if kind == .catTree {
                            Text("Mèo cào, leo lên ngồi; kéo cuộn len thả lên để treo (3 cuộn)").font(.caption).foregroundStyle(.secondary)
                        }
                        if kind == .fountain {
                            Text("Nước sạch luôn đầy, không cần đổ; mèo tự lại uống").font(.caption).foregroundStyle(.secondary)
                        }
                        if kind.holdsFood, !placed.isEmpty {
                            Text(placed.map(bowlText).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer()
                    if !placed.isEmpty {
                        Button(placed.count > 1 ? "Cất hết" : "Cất đi") { model.removeAll(kind) }
                    }
                    Button(placed.isEmpty ? "Đặt ra" : "Thêm") { model.requestPlace(kind) }
                        .disabled(!model.canPlace(kind))
                        .help(placed.count >= Item.maxPerKind ? "Tối đa \(Item.maxPerKind) cái" : "")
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

    /// Tall pictures (the cat tree) are shrunk to fit a row.
    private static func listScale(_ name: String) -> CGFloat {
        guard let image = PixelIcon.image(name) else { return PixelIcon.scale }
        return min(PixelIcon.scale, 36 / CGFloat(image.height))
    }

    private func bowlText(_ bowl: Item) -> String {
        if bowl.kind == .feeder {
            guard let food = bowl.feederFood.flatMap(FoodCatalog.food(id:)) else { return "chưa chọn món" }
            return "\(food.name) \(bowl.portions)/\(Item.bowlCapacity), túi còn \(model.bagCount(food.id))"
        }
        guard let contents = bowl.bowl, let food = FoodCatalog.food(id: contents.foodID) else { return "trống" }
        return "\(food.name) \(contents.portions)/\(Item.bowlCapacity)"
    }
}
