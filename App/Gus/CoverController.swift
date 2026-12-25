import AppKit
import GusKit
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
    #if DEBUG
    /// The Start window's test picker changes this. It goes back to today's level each time Gus opens.
    static var askingLevel = NSWindow.Level(rawValue: AskingLevel.today.rawValue)
    #else
    static let askingLevel = NSWindow.Level.normal
    #endif

    var onWake: (() -> Void)?
    var level: NSWindow.Level = guestLevel {
        didSet { windows.forEach { $0.level = level } }
    }

    private var windows: [CoverWindow] = []
    private var mainContent: NSView = NSView()
    private var observing = false

    /// Covers every display at once.
    func show(_ content: NSView) {
        mainContent = content
        startObserving()
        rebuild()
    }

    /// Covers every display with a circle that grows from `center`, which is measured across all of them.
    /// `done` is called when nothing shows through any more.
    func open(_ content: NSView, from center: NSPoint, calm: Bool, done: @escaping @MainActor () -> Void) {
        show(content)
        for (i, w) in windows.enumerated() {
            // Until the circle is fully open the window is partly see-through. It still catches every click.
            w.isOpaque = false
            w.backgroundColor = .clear
            w.ignoresMouseEvents = false
            (w.contentView as? CoverRoot)?.open(from: w.convertPoint(fromScreen: center), calm: calm) { [weak w] in
                w?.isOpaque = true
                w?.backgroundColor = NSColor(Color.gusThistle)
                if i == 0 { done() }
            }
        }
    }

    /// The visit is over and the owner is back. The covers stay up a moment longer to say goodbye, above the menu
    /// bar and Dock but below anything macOS needs to ask. `level` doesn't change, so the next visit starts at its own.
    func letGo() {
        stopObserving()
        windows.forEach { $0.level = .statusBar }
    }

    func close(onto center: NSPoint, calm: Bool) {
        let closing = windows
        windows = []
        for w in closing {
            w.isOpaque = false
            w.backgroundColor = .clear
            w.ignoresMouseEvents = true
            (w.contentView as? CoverRoot)?.close(onto: w.convertPoint(fromScreen: center), calm: calm)
        }
        Task {
            try? await Task.sleep(for: .seconds(CoverRoot.closing + 0.05))
            closing.forEach { $0.contentView = NSView(); $0.orderOut(nil) }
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
            w.appearance = NSAppearance(named: .aqua)
            w.contentView = CoverRoot(index == 0 ? mainContent : NSHostingView(rootView: PlainCoverView()), frame: screen.frame)
            w.orderFrontRegardless()
            return w
        }
        windows.first?.makeKeyAndOrderFront(nil)
    }

    #if DEBUG
    /// Writes down which windows are above the cover, and which system windows are under it. App names, levels and
    /// sizes only: no titles or contents.
    func logWindowsAroundCover() {
        let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        func level(_ w: [String: Any]) -> Int { w[kCGWindowLayer as String] as? Int ?? 0 }
        func describe(_ w: [String: Any]) -> String {
            let size = (w[kCGWindowBounds as String] as? [String: Double]) ?? [:]
            return "\(w[kCGWindowOwnerName as String] as? String ?? "unknown") (level \(level(w)), \(Int(size["Width"] ?? 0))x\(Int(size["Height"] ?? 0)))"
        }
        // macOS lists windows from front to back.
        let cover = all.firstIndex { $0[kCGWindowOwnerPID as String] as? Int32 == getpid() } ?? all.endIndex
        let above = all[..<cover].map(describe)
        let under = all[cover...].filter { level($0) > 0 && $0[kCGWindowOwnerPID as String] as? Int32 != getpid() }.map(describe)
        EscapeLog.write("Password box, cover at level \(self.level.rawValue). ABOVE the cover: \(above.isEmpty ? "nothing" : above.joined(separator: ", ")). System windows under it: \(under.isEmpty ? "none" : under.joined(separator: ", ")).")
    }
    #endif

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
            .font(Brand.font(26, .bold))
            .foregroundStyle(Color.gusMocha)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.gusThistle)
    }
}
