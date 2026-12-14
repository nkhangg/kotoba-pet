import AppKit
import SwiftUI
import KotobaCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: FloatingPanel!
    private let settings = AppSettings()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let preview = HStack(spacing: 12) {
            PetView(state: .idle, since: Date()).padding(.top, 16)
            VStack(alignment: .leading) {
                Text("勉強").font(.system(size: 30, weight: .bold))
                Text("べんきょう").foregroundStyle(.secondary)
                Text("học tập")
            }
            Spacer()
        }
        .padding(14)
        .frame(width: 340)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

        panel = FloatingPanel(rootView: preview)
        panel.place(at: settings.panelOrigin)
        panel.onMoved = { [weak self] origin in self?.settings.panelOrigin = origin }
        panel.orderFrontRegardless()
    }
}
