import AppKit
import GusKit

/// What every ending has in common, including the ones where Gus itself was stuck or gone.
enum VisitCleanup {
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
