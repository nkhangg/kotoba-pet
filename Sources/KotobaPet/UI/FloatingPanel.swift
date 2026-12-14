import AppKit
import SwiftUI

/// Borderless, non-activating, always-on-top panel on every Space (incl. full-screen apps).
final class FloatingPanel: NSPanel {
    var onMoved: ((CGPoint) -> Void)?

    init<Content: View>(rootView: Content) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 340, height: 130),
                   styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
        contentView = DraggableHostingView(rootView: rootView)
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: self,
                                               queue: .main) { [weak self] _ in
            guard let self else { return }
            self.onMoved?(self.frame.origin)
        }
    }

    override var canBecomeKey: Bool { true }

    /// When SwiftUI content changes size, AppKit keeps the window's *top* edge fixed, so the
    /// content grows downward — the cat (at the bottom) would jump down when the card expands.
    /// Keep the bottom-left corner (the cat's feet) fixed instead.
    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        var rect = frameRect
        if rect.size != frame.size && frame.size != .zero {
            rect.origin = frame.origin
        }
        super.setFrame(rect, display: flag)
    }

    /// Swaps the SwiftUI content (corner card ↔ walker).
    func setRoot<Content: View>(_ view: Content) {
        contentView = DraggableHostingView(rootView: view)
        contentView?.layoutSubtreeIfNeeded()
    }

    /// Restores a saved origin if it is on a connected screen; otherwise bottom-right of main screen.
    func place(at saved: CGPoint?) {
        contentView?.layoutSubtreeIfNeeded()
        if let saved, NSScreen.screens.contains(where: { $0.frame.contains(saved) }) {
            setFrameOrigin(saved)
            return
        }
        guard let screen = NSScreen.main?.visibleFrame else { return }
        setFrameOrigin(NSPoint(x: screen.maxX - frame.width - 20, y: screen.minY + 20))
    }
}

/// Lets the user drag the panel from anywhere that is not a control.
final class DraggableHostingView<Content: View>: NSHostingView<Content> {
    override var mouseDownCanMoveWindow: Bool { true }
}
