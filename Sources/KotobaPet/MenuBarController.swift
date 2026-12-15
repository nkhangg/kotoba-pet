import AppKit
import KotobaCore

final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let model: AppModel
    private let togglePanel: () -> Void
    private let openSettings: () -> Void
    private let openItems: () -> Void

    private static let modes: [(DisplayMode, String)] = [
        (.corner, "Ngồi ở góc"), (.bottomEdge, "Đi dọc mép dưới"), (.wander, "Đi khắp màn hình"),
    ]

    init(model: AppModel, togglePanel: @escaping () -> Void, openSettings: @escaping () -> Void,
         openItems: @escaping () -> Void) {
        self.model = model
        self.togglePanel = togglePanel
        self.openSettings = openSettings
        self.openItems = openItems
        super.init()
        statusItem.button?.title = "🐾"
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        statusItem.menu = menu
    }

    /// Rebuilt every time it opens so checkmarks and counts are current.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let toggle = ActionItem("Ẩn/Hiện ô từ vựng") { [weak self] in self?.togglePanel() }
        toggle.keyEquivalent = "j"
        toggle.keyEquivalentModifierMask = [.option]
        menu.addItem(toggle)
        menu.addItem(.separator())

        menu.addItem(submenu("Chế độ", Self.modes.map { mode, title in
            ActionItem(title, checked: model.displayMode == mode) { [weak self] in self?.model.setDisplayMode(mode) }
        }))
        menu.addItem(submenu("Bộ từ", setItems()))
        menu.addItem(.separator())
        menu.addItem(ActionItem("Vật phẩm…") { [weak self] in self?.openItems() })
        let wand = ActionItem("Cầm cần câu", checked: model.holdingWand) { [weak self] in
            guard let self else { return }
            self.model.setHoldingWand(!self.model.holdingWand)
        }
        wand.isEnabled = model.displayMode.isWalking
        menu.addItem(wand)
        let settings = ActionItem("Cài đặt…") { [weak self] in self?.openSettings() }
        settings.keyEquivalent = ","
        settings.keyEquivalentModifierMask = [.command]
        menu.addItem(settings)
        menu.addItem(ActionItem("Mở thư mục từ vựng…") { [weak self] in self?.model.openFolder() })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Thoát") { NSApp.terminate(nil) })
    }

    private func setItems() -> [NSMenuItem] {
        var items: [NSMenuItem] = model.sets.map { set in
            let title = "\(set.name) (\(model.knownCount(for: set))/\(set.words.count))"
            return ActionItem(title, checked: set.fileName == model.selectedFileName) { [weak self] in
                self?.model.selectSet(set.fileName)
            }
        }
        for error in model.loadErrors {
            items.append(disabledItem("⚠️ \(error.fileName): \(error.reason)"))
        }
        if items.isEmpty { items.append(disabledItem("(chưa có bộ từ)")) }
        return items
    }

    private func submenu(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let sub = NSMenu()
        sub.autoenablesItems = false
        items.forEach(sub.addItem)
        parent.submenu = sub
        return parent
    }

    private func disabledItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }


}

/// NSMenuItem that runs a closure.
final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, checked: Bool = false, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
        state = checked ? .on : .off
    }

    required init(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    @objc private func fire() { handler() }
}
