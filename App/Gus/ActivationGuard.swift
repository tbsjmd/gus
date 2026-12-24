import AppKit
import GusKit

/// The backstop for anything the kiosk options don't block (Spotlight, Siri, a notification click, Quick Note).
/// If another app comes forward during a visit, Gus hides it, takes the screen back and writes it down.
@MainActor
final class ActivationGuard: NSObject {
    /// True only while the Touch ID or password box is up. Gus then keeps hiding ordinary apps but doesn't
    /// take focus back, so it never fights the box (which belongs to a background system process).
    var paused = false
    var onReclaim: (() -> Void)?

    override init() {
        super.init()
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(otherAppActivated(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(gusResigned), name: NSApplication.didResignActiveNotification, object: nil)
    }

    func stop() {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func otherAppActivated(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              app.processIdentifier != getpid() else { return }
        let name = app.localizedName ?? "an app"
        let id = app.bundleIdentifier ?? "unknown"
        if paused {
            guard app.activationPolicy == .regular else {
                EscapeLog.write("\(name) (\(id)) came forward while the password box was up. Left alone (system helper).")
                return
            }
            EscapeLog.write("ESCAPE ATTEMPT: \(name) (\(id)) came forward while the password box was up. Hid it.")
            app.hide()
            return
        }
        EscapeLog.write("ESCAPE ATTEMPT: \(name) (\(id)) came forward. Hid it and took the screen back.")
        app.hide()
        reclaim()
    }

    @objc private func gusResigned() {
        guard !paused else { return }
        EscapeLog.write("Gus stopped being the active app. Taking the screen back.")
        reclaim()
    }

    func reclaim() {
        NSApp.activate()
        NSApp.presentationOptions = KioskOptions.visit
        onReclaim?()
    }
}
