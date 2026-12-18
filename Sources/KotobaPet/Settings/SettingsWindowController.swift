import AppKit
import SwiftUI

/// The "Cài đặt…" window: one instance, brought to front when reopened.
final class SettingsWindowController {
    private let model: AppModel
    private var window: NSWindow?
    private let nav = SettingsNavigation()

    init(model: AppModel) { self.model = model }

    func show(_ section: SettingsView.Section? = nil) {
        if let section { nav.section = section }
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 540),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable],
                             backing: .buffered, defer: false)
            w.title = "KotobaPet – Cài đặt"
            w.contentViewController = NSHostingController(rootView: SettingsView(model: model, nav: nav))
            w.setContentSize(NSSize(width: 760, height: 540))
            w.contentMinSize = NSSize(width: 640, height: 440)
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
