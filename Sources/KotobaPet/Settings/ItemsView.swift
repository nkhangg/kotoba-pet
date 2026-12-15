import AppKit
import SwiftUI
import KotobaCore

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
        }
        .padding(20)
        .frame(width: 420)
    }

    private func bowlText(_ bowl: Item) -> String {
        guard let contents = bowl.bowl, let food = FoodCatalog.food(id: contents.foodID) else {
            return "Bát trống: bấm vào bát trên màn hình để đổ đồ ăn"
        }
        return "Đang có \(contents.portions)/\(Item.bowlCapacity) phần \(food.name)"
    }
}

/// "Vật phẩm…" window: one instance, brought to front when reopened.
final class ItemsWindowController {
    private let model: AppModel
    private var window: NSWindow?

    init(model: AppModel) { self.model = model }

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "KotobaPet – Vật phẩm"
            w.contentViewController = NSHostingController(rootView: ItemsView(model: model))
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
