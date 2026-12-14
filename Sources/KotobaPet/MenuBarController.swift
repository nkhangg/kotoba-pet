import AppKit
import ServiceManagement
import KotobaCore

final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let model: AppModel
    private let togglePanel: () -> Void
    private let setMode: (DisplayMode) -> Void

    private static let modes: [(DisplayMode, String)] = [
        (.corner, "Ngồi ở góc"), (.bottomEdge, "Đi dọc mép dưới"), (.wander, "Đi khắp màn hình"),
    ]

    private static let breeds: [(CatBreed, String)] = [
        (.orange, "Mèo cam"), (.black, "Mèo đen"), (.white, "Mèo trắng"),
    ]

    private static let intervals: [(TimeInterval, String)] = [
        (30, "30 giây"), (60, "1 phút"), (120, "2 phút"), (300, "5 phút"),
    ]

    private static let opacities: [(Double, String)] = [
        (0, "Trong suốt hoàn toàn"), (0.3, "Trong suốt"), (0.55, "Mờ vừa"), (0.8, "Đậm"),
    ]

    init(model: AppModel, togglePanel: @escaping () -> Void, setMode: @escaping (DisplayMode) -> Void) {
        self.model = model
        self.togglePanel = togglePanel
        self.setMode = setMode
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
            ActionItem(title, checked: model.settings.displayMode == mode) { [weak self] in self?.setMode(mode) }
        }))

        menu.addItem(submenu("Mèo", Self.breeds.map { breed, title in
            ActionItem(title, checked: model.catBreed == breed) { [weak self] in self?.model.setCatBreed(breed) }
        }))
        menu.addItem(submenu("Bộ từ", setItems()))
        menu.addItem(submenu("Chuyển từ sau", Self.intervals.map { secs, title in
            ActionItem(title, checked: model.settings.interval == secs) { [weak self] in self?.model.setInterval(secs) }
        }))
        menu.addItem(submenu("Thứ tự", [
            ActionItem("Ngẫu nhiên", checked: model.settings.order == .random) { [weak self] in self?.model.setOrder(.random) },
            ActionItem("Theo file", checked: model.settings.order == .sequential) { [weak self] in self?.model.setOrder(.sequential) },
        ]))
        menu.addItem(submenu("Độ trong suốt", Self.opacities.map { value, title in
            ActionItem(title, checked: abs(model.backgroundOpacity - value) < 0.01) { [weak self] in
                self?.model.setBackgroundOpacity(value)
            }
        }))
        menu.addItem(ActionItem("Ẩn từ đã thuộc", checked: model.settings.hideKnown) { [weak self] in
            guard let self else { return }
            self.model.setHideKnown(!self.model.settings.hideKnown)
        })
        menu.addItem(ActionItem("Tự phát âm khi đổi từ", checked: model.settings.autoSpeak) { [weak self] in
            guard let self else { return }
            self.model.setAutoSpeak(!self.model.settings.autoSpeak)
        })
        menu.addItem(.separator())
        menu.addItem(ActionItem("Mở thư mục từ vựng…") { [weak self] in self?.model.openFolder() })
        menu.addItem(ActionItem("Tải lại bộ từ") { [weak self] in self?.model.reload() })
        menu.addItem(ActionItem("Reset tiến độ bộ hiện tại…") { [weak self] in self?.confirmReset() })
        menu.addItem(ActionItem("Khởi động cùng máy", checked: SMAppService.mainApp.status == .enabled) { [weak self] in
            self?.toggleLaunchAtLogin()
        })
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

    private func confirmReset() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Reset tiến độ bộ \"\(model.setName)\"?"
        alert.informativeText = "Tất cả từ đã đánh dấu thuộc trong bộ này sẽ bị bỏ đánh dấu."
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Huỷ")
        if alert.runModal() == .alertFirstButtonReturn { model.resetCurrentSet() }
    }

    private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSApp.activate(ignoringOtherApps: true)
            NSAlert(error: error).runModal()
        }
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
