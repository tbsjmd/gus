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
            // The password box belongs to one of Apple's background helpers, and hiding it would lock the
            // owner out. So only Apple's own non-ordinary helpers are exempt, and each is logged by name.
            // Ordinary apps are hidden. Third-party helpers are logged, but macOS doesn't let Gus hide them.
            if app.activationPolicy != .regular, id.hasPrefix("com.apple.") {
                EscapeLog.write("\(name) (\(id)) came forward while the password box was up. Left alone (Apple system helper).")
                return
            }
            EscapeLog.write("ESCAPE ATTEMPT: \(name) (\(id)) came forward while the password box was up. \(Self.hide(app))")
            return
        }
        EscapeLog.write("ESCAPE ATTEMPT: \(name) (\(id)) came forward. \(Self.hide(app)) Took the screen back.")
        reclaim()
    }

    /// Hides the app and says honestly whether that can work: macOS ignores the request for background apps
    /// (launchers, menu bar tools), so only the cover's level keeps those out of sight.
    private static func hide(_ app: NSRunningApplication) -> String {
        app.hide()
        return app.activationPolicy == .regular ? "Hid it." : "Couldn't hide it: it's a background app."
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
