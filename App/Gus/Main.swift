import AppKit

/// Gus starts in one of two ways:
/// - as the app, or
/// - as its own crash watchdog (`--watchdog <pid>`), a child process with no windows.
@main
enum Main {
    static func main() {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--watchdog"), i + 1 < args.count, let pid = Int32(args[i + 1]) {
            Watchdog.run(watching: pid)
        }
        MainActor.assumeIsolated {
            let app = NSApplication.shared
            let delegate = AppDelegate()
            app.delegate = delegate
            app.setActivationPolicy(.regular)
            withExtendedLifetime(delegate) { app.run() }
        }
    }
}
