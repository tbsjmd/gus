import AppKit
import GusKit

/// A small child process that outlives Gus. If Gus dies during a visit, it reopens Gus straight into
/// the cover, which then waits for the owner, and turns the display off at the same moment. That locks the Mac
/// only if it asks for a password immediately after the display turns off: no public API locks it directly.
enum Watchdog {
    static var debugLimit: TimeInterval? {
        #if DEBUG
        DebugFailsafe.limit
        #else
        nil
        #endif
    }

    @MainActor
    static func spawn(watching pid: pid_t) -> Process? {
        guard let exe = Bundle.main.executableURL else { return nil }
        let p = Process()
        p.executableURL = exe
        p.arguments = ["--watchdog", String(pid)]
        do {
            try p.run()
            return p
        } catch {
            EscapeLog.write("Watchdog could not start: \(error.localizedDescription)")
            return nil
        }
    }

    static func run(watching pid: pid_t) -> Never {
        let source = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        source.setEventHandler { ownerExited() }
        source.resume()
        if kill(pid, 0) != 0 { ownerExited() }

        #if DEBUG
        // Rule 2, second layer: if Gus is still alive 10 s after the debug limit, stop it outright.
        if let record = VisitRecordStore.standard.load() {
            let wait = max(0, DebugFailsafe.deadline(visitStart: record.startedAt).timeIntervalSinceNow) + 10
            DispatchQueue.main.asyncAfter(wallDeadline: .now() + wait) {
                guard kill(pid, 0) == 0 else { return }
                let store = VisitRecordStore.standard
                if var r = store.load() { r.phase = .ended; try? store.save(r) }
                EscapeLog.write("\(DebugFailsafe.marker): watchdog stopped Gus after the debug limit")
                kill(pid, SIGKILL)
            }
        }
        #endif

        withExtendedLifetime(source) { dispatchMain() }
    }

    private static func ownerExited() {
        let store = VisitRecordStore.standard
        let record = store.load()
        let decision = RecoveryDecision.decide(record: record, currentBoot: BootSession.current(),
                                               currentLogin: LoginSession.current(), now: Date(), debugLimit: debugLimit)
        if decision.sleepsDisplay { sleepDisplay() }
        switch decision {
        case .none:
            exit(0)
        case .discard:
            store.delete()
            exit(0)
        case .finish:
            if let record { VisitCleanup.finish(record) }
            store.delete()
            EscapeLog.write("The visit is over. The watchdog brought back the apps Gus hid.")
            exit(0)
        case .giveUp:
            // The guest may still be here, so the owner's apps stay hidden until Gus is next opened.
            VisitCleanup.clearClipboard()
            if var r = record { r.phase = .gaveUp; try? store.save(r) }
            EscapeLog.write("Gus stopped too many times and won't reopen. Open Gus to bring your apps back.")
            exit(0)
        case .recover:
            EscapeLog.write("Gus stopped during a visit. Reopening it over the screen.")
            let config = NSWorkspace.OpenConfiguration()
            config.arguments = ["--recover"]
            config.activates = true
            NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, error in
                if let error { EscapeLog.write("Watchdog could not reopen Gus: \(error.localizedDescription)") }
                exit(0)
            }
        }
    }

    /// Doesn't wait for pmset: reopening Gus matters more.
    private static func sleepDisplay() {
        do {
            try Process.run(URL(fileURLWithPath: "/usr/bin/pmset"), arguments: ["displaysleepnow"])
        } catch {
            EscapeLog.write("Couldn't turn the display off: \(error.localizedDescription)")
        }
    }
}
