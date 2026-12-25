#if DEBUG
import Foundation
import GusKit

/// Rule 2: every debug build ends a visit by itself after 2 minutes, whatever else fails.
/// It runs on its own thread and uses wall-clock time, so a stuck main thread or a sleep can't stop it.
final class DebugFailsafeRunner: @unchecked Sendable {
    private let cancelled = DispatchSemaphore(value: 0)

    init(visitStart: Date, onFire: @escaping @MainActor @Sendable () -> Void) {
        let deadline = DebugFailsafe.deadline(visitStart: visitStart)
        let cancelled = self.cancelled
        Thread.detachNewThread {
            let wait = max(0, deadline.timeIntervalSinceNow)
            if cancelled.wait(wallTimeout: .now() + wait) == .success { return }
            let confirmed = DispatchSemaphore(value: 0)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { onFire() }
                confirmed.signal()
            }
            if confirmed.wait(wallTimeout: .now() + 3) == .success { return }
            // The main thread is stuck. Quit: macOS removes the kiosk options and the covers with the process, and
            // the watchdog won't reopen a visit past its limit. Log from another thread, because the main one may
            // be stuck in the log itself.
            Thread.detachNewThread {
                EscapeLog.write("\(DebugFailsafe.marker): Gus was stuck, so it quit to end the visit")
            }
            Thread.sleep(forTimeInterval: 1)
            _exit(0)
        }
    }

    func stop() { cancelled.signal() }
}
#endif
