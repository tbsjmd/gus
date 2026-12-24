#if DEBUG
import Foundation
import GusKit

/// Rule 2: every debug build ends a visit by itself after 2 minutes, whatever else fails.
/// It runs on its own thread and uses wall-clock time, so a stuck main thread or a sleep can't stop it.
final class DebugFailsafeRunner: @unchecked Sendable {
    private let cancelled = DispatchSemaphore(value: 0)

    init(visitStart: Date, store: VisitRecordStore, onFire: @escaping @MainActor @Sendable () -> Void) {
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
            // The main thread is stuck. Mark the visit ended so the watchdog won't reopen it, then quit.
            // macOS removes the kiosk options and the covers with the process.
            if var r = store.load() { r.phase = .ended; try? store.save(r) }
            EscapeLog.write("\(DebugFailsafe.marker): Gus was stuck, so it quit to end the visit")
            _exit(0)
        }
    }

    func stop() { cancelled.signal() }
}
#endif
