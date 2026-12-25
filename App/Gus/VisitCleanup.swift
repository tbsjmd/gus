import AppKit
import GusKit

/// What every ending has in common, including the ones where Gus itself was stuck or gone.
enum VisitCleanup {
    /// For a visit whose own Gus can't tidy up. The owner's saved clipboard went with that Gus, so this can
    /// only remove what the guest copied.
    static func finish(_ record: VisitRecord) {
        restoreApps(record.hiddenApps)
        // After giving up, the watchdog has already cleared it, and the owner may have copied something since.
        if record.phase != .gaveUp { clearClipboard() }
    }

    static func clearClipboard() { NSPasteboard.general.clearContents() }

    static func restoreApps(_ saved: [HiddenApp]) {
        let running = saved.compactMap { NSRunningApplication(processIdentifier: $0.pid) }.map(HiddenApp.init)
        for app in HiddenApp.toRestore(saved, running: running) {
            NSRunningApplication(processIdentifier: app.pid)?.unhide()
        }
    }
}

extension HiddenApp {
    init(_ app: NSRunningApplication) {
        self.init(pid: app.processIdentifier, bundleID: app.bundleIdentifier)
    }
}
