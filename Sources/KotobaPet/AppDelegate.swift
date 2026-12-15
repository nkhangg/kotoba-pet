import AppKit
import SwiftUI
import KotobaCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel!
    private var panel: FloatingPanel!
    private var menuBar: MenuBarController!
    private var hotkey: HotkeyManager!
    private var walker: FlockController?
    private var settingsWindow: SettingsWindowController!
    private var itemsWindow: ItemsWindowController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let fm = FileManager.default
        let folder = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("KotobaPet", isDirectory: true)
        let progressURL = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("KotobaPet/progress.json")

        let lifeURL = progressURL.deletingLastPathComponent().appendingPathComponent("pet-life.json")
        model = AppModel(folderURL: folder, progressURL: progressURL, lifeURL: lifeURL)
        model.start()
        panel = FloatingPanel(rootView: ContentView(model: model))
        panel.place(at: model.settings.panelOrigin)
        panel.onMoved = { [weak self] origin in self?.panelMoved(origin) }
        model.onLayoutChange = { [weak self] in self?.applyMode() }
        model.onInteractionsChange = { [weak self] in self?.walker?.setInteractions($0) }
        model.onFollowCursorChange = { [weak self] in self?.walker?.setFollowCursor($0) }
        settingsWindow = SettingsWindowController(model: model)
        itemsWindow = ItemsWindowController(model: model)
        applyMode()
        if !model.settings.panelVisible { model.setPanelVisible(false) }

        menuBar = MenuBarController(model: model,
                                    togglePanel: { [weak self] in self?.togglePanel() },
                                    openSettings: { [weak self] in self?.settingsWindow.show() },
                                    openItems: { [weak self] in self?.itemsWindow.show() })
        hotkey = HotkeyManager { [weak self] in self?.togglePanel() }
        hotkey.registerOptionJ()
    }

    func togglePanel() {
        let show = !model.settings.panelVisible
        if let walker {
            walker.setVisible(show)
        } else if show {
            panel.orderFrontRegardless()
        } else {
            panel.orderOut(nil)
        }
        model.setPanelVisible(show)
        model.settings.panelVisible = show
    }

    /// Rebuilds the corner card or the flock for the current mode and cat choice.
    private func applyMode() {
        let mode = model.displayMode
        walker?.stop()
        walker = nil
        if mode.isWalking {
            // The cat walks on the screen where the corner card lives.
            let screen = panel.screen
            panel.orderOut(nil)
            model.setCats(model.enabledSkins)
            let controller = FlockController(model: model, mode: mode)
            controller.onScreensChanged = { [weak self] in self?.applyMode() }
            controller.start(on: screen, visible: model.settings.panelVisible)
            walker = controller
        } else {
            model.setCats([AppModel.firstSkin(model.settings.enabledCats)])
            panel.place(at: model.settings.panelOrigin)
            if model.settings.panelVisible { panel.orderFrontRegardless() }
        }
    }

    /// Corner mode remembers where the user put the card.
    private func panelMoved(_ origin: CGPoint) {
        if walker == nil { model.settings.panelOrigin = origin }
    }
}
