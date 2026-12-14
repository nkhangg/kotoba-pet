import AppKit
import SwiftUI
import KotobaCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel!
    private var panel: FloatingPanel!
    private var menuBar: MenuBarController!
    private var hotkey: HotkeyManager!
    private var walker: WalkerController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let fm = FileManager.default
        let folder = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("KotobaPet", isDirectory: true)
        let progressURL = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("KotobaPet/progress.json")

        model = AppModel(folderURL: folder, progressURL: progressURL)
        model.start()
        panel = FloatingPanel(rootView: ContentView(model: model))
        panel.place(at: model.settings.panelOrigin)
        panel.onMoved = { [weak self] origin in self?.panelMoved(origin) }
        applyMode(model.settings.displayMode)

        if model.settings.panelVisible {
            panel.orderFrontRegardless()
        } else {
            model.setPanelVisible(false)
            walker?.setHidden(true)
        }

        menuBar = MenuBarController(model: model,
                                    togglePanel: { [weak self] in self?.togglePanel() },
                                    setMode: { [weak self] mode in self?.setMode(mode) })
        hotkey = HotkeyManager { [weak self] in self?.togglePanel() }
        hotkey.registerOptionJ()
    }

    func togglePanel() {
        let show = !panel.isVisible
        if show { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
        model.setPanelVisible(show)
        walker?.setHidden(!show)
        model.settings.panelVisible = show
    }

    private func setMode(_ mode: DisplayMode) {
        model.settings.displayMode = mode
        applyMode(mode)
    }

    private func applyMode(_ mode: DisplayMode) {
        walker?.stop()
        walker = nil
        if mode.isWalking {
            let controller = WalkerController(panel: panel, model: model, mode: mode)
            panel.setRoot(WalkerView(model: model, walker: controller.state))
            controller.start()
            controller.setHidden(!model.settings.panelVisible)
            walker = controller
        } else {
            panel.setRoot(ContentView(model: model))
            panel.place(at: model.settings.panelOrigin)
        }
    }

    /// Corner mode remembers where the user put the card; walking modes relocate the walker.
    private func panelMoved(_ origin: CGPoint) {
        if let walker { walker.panelDidMove() } else { model.settings.panelOrigin = origin }
    }
}
