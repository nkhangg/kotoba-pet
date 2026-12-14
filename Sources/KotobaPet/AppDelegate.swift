import AppKit
import SwiftUI
import KotobaCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel!
    private var panel: FloatingPanel!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let fm = FileManager.default
        let folder = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("KotobaPet", isDirectory: true)
        let progressURL = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("KotobaPet/progress.json")

        model = AppModel(folderURL: folder, progressURL: progressURL)
        panel = FloatingPanel(rootView: ContentView(model: model))
        model.start()
        panel.place(at: model.settings.panelOrigin)
        panel.onMoved = { [weak self] origin in self?.model.settings.panelOrigin = origin }

        if model.settings.panelVisible {
            panel.orderFrontRegardless()
        } else {
            model.setPanelVisible(false)
        }
    }

    func togglePanel() {
        let show = !panel.isVisible
        if show { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
        model.setPanelVisible(show)
        model.settings.panelVisible = show
    }
}
