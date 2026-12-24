import AppKit
import SwiftUI

final class CoverWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    private lazy var guardedEditor = GuardedFieldEditor(frame: .zero)

    override func fieldEditor(_ createFlag: Bool, for object: Any?) -> NSText? {
        guardedEditor
    }
}

/// One borderless window on every display. The first display's window holds what the guest uses.
@MainActor
final class CoverController: NSObject {
    /// While the guest is using the Mac.
    static let guestLevel = NSWindow.Level.screenSaver
    /// Only while the Touch ID or password box is up, so that box can't end up hidden behind the cover.
    static let askingLevel = NSWindow.Level.normal

    var onWake: (() -> Void)?
    var level: NSWindow.Level = guestLevel {
        didSet { windows.forEach { $0.level = level } }
    }

    private var windows: [CoverWindow] = []
    private var mainContent: NSView = NSView()
    private var observing = false

    func show(_ content: NSView) {
        mainContent = content
        startObserving()
        rebuild()
    }

    func setContent(_ content: NSView) {
        mainContent = content
        if let first = windows.first {
            first.contentView = content
            first.makeKeyAndOrderFront(nil)
        }
    }

    func bringToFront() {
        windows.forEach { $0.orderFrontRegardless() }
        windows.first?.makeKeyAndOrderFront(nil)
    }

    func hide() {
        stopObserving()
        windows.forEach { $0.contentView = NSView(); $0.orderOut(nil) }
        windows = []
    }

    func rebuild() {
        windows.forEach { $0.contentView = NSView(); $0.orderOut(nil) }
        windows = NSScreen.screens.enumerated().map { index, screen in
            let w = CoverWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.setFrame(screen.frame, display: false)
            w.isReleasedWhenClosed = false
            w.level = level
            w.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            w.backgroundColor = NSColor(Color.gusThistle)
            w.hasShadow = false
            w.isMovable = false
            w.contentView = index == 0 ? mainContent : NSHostingView(rootView: PlainCoverView())
            w.orderFrontRegardless()
            return w
        }
        windows.first?.makeKeyAndOrderFront(nil)
    }

    private func startObserving() {
        guard !observing else { return }
        observing = true
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(woke(_:)), name: NSWorkspace.didWakeNotification, object: nil)
        ws.addObserver(self, selector: #selector(woke(_:)), name: NSWorkspace.screensDidWakeNotification, object: nil)
        ws.addObserver(self, selector: #selector(woke(_:)), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        ws.addObserver(self, selector: #selector(sleeping), name: NSWorkspace.willSleepNotification, object: nil)
    }

    private func stopObserving() {
        guard observing else { return }
        observing = false
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    @objc private func screensChanged() {
        EscapeLog.write("Displays changed (\(NSScreen.screens.count) now). Covering each one again.")
        rebuild()
    }

    @objc private func woke(_ note: Notification) {
        EscapeLog.write("Woke up (\(note.name.rawValue)). Covering the screen again.")
        rebuild()
        onWake?()
    }

    @objc private func sleeping() {
        EscapeLog.write("Going to sleep.")
    }
}

struct PlainCoverView: View {
    var body: some View {
        Text("Gus is sitting on everything else.")
            .font(.title2)
            .foregroundStyle(Color.gusMocha)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.gusThistle)
    }
}
