import AppKit
import GusKit
import LocalAuthentication
import SwiftUI

/// Runs one visit: the kiosk options, the covers, the browser, the guard, the watchdog and the failsafe.
@MainActor
final class VisitController {
    private(set) var state: VisitState = .idle
    var onStateChange: ((VisitState) -> Void)?
    var isActive: Bool { state != .idle }

    private let store = VisitRecordStore.standard
    private let covers = CoverController()
    private var activationGuard: ActivationGuard?
    private var browser: GuestBrowser?
    private var watchdog: Process?
    private var hiddenApps: [HiddenApp] = []
    private let clipboard = ClipboardKeeper(.general)
    private var authInFlight = false
    private var authContext: LAContext?
    /// The password box closes by itself after this long, so a guest can't hold it open.
    static let authTimeout: Duration = .seconds(60)
    #if DEBUG
    private var failsafe: DebugFailsafeRunner?
    #endif

    // MARK: Starting

    func start() {
        guard state == .idle else { return }
        guard OwnerAuth.checkNow() == .available else {
            EscapeLog.write("Did not start: Touch ID or password isn't available.")
            return
        }
        guard let boot = BootSession.current(), let login = LoginSession.current() else {
            EscapeLog.write("Did not start: couldn't read the boot or login session, so a restart or logout might not end the visit.")
            return
        }
        // Before the visit, so macOS's own question about the clipboard comes before the cover and the 2 minutes.
        if !clipboard.save() {
            EscapeLog.write("macOS didn't let Gus read the clipboard, so it can't be put back after the visit.")
        }
        begin(VisitRecord(startedAt: Date(), bootSessionID: boot, loginSessionID: login, ownerPID: getpid(),
                          phase: .visiting, hiddenApps: visibleApps().map(HiddenApp.init)), event: .start)
    }

    func recover(from record: VisitRecord) {
        var r = record
        r.recoveries += 1
        r.ownerPID = getpid()
        EscapeLog.write("Reopened after Gus stopped during a visit (relaunch \(r.recoveries)).")
        begin(r, event: .recovered)
    }

    private func begin(_ record: VisitRecord, event: VisitEvent) {
        precondition(KioskOptions.isValid(KioskOptions.visit))
        do {
            try store.save(record)
        } catch {
            EscapeLog.write("Did not start: couldn't save the visit record (\(error.localizedDescription)).")
            if event == .recovered { VisitCleanup.finish(record) }
            onStateChange?(state)
            return
        }
        watchdog = Watchdog.spawn(watching: getpid())
        #if DEBUG
        // In test builds the watchdog is the failsafe's second layer, so no watchdog means no visit.
        if watchdog == nil {
            store.delete()
            EscapeLog.write("Did not start: the watchdog couldn't start.")
            if event == .recovered { VisitCleanup.finish(record) }
            onStateChange?(state)
            return
        }
        #endif
        clipboard.clear()
        NSApp.activate()
        hiddenApps = record.hiddenApps
        visibleApps().forEach { $0.hide() }
        NSApp.presentationOptions = KioskOptions.visit

        let g = ActivationGuard()
        g.onReclaim = { [weak self] in self?.covers.bringToFront() }
        activationGuard = g
        covers.onWake = { [weak g] in
            guard let g, !g.paused else { return }
            g.reclaim()
        }
        #if DEBUG
        failsafe = DebugFailsafeRunner(visitStart: record.startedAt, store: store) { [weak self] in
            self?.failsafeFired()
        }
        #endif

        transition(event)
        covers.show(contentForState())
        if state == .visiting { browser?.focusAddress() }
        EscapeLog.write(event == .start ? "Visit started." : "Visit covered again; waiting for the owner.")
    }

    // MARK: During the visit

    func giveBack() {
        transition(.giveBack)
        covers.setContent(contentForState())
    }

    func notDoneYet() {
        guard !authInFlight else { return }
        transition(.notDoneYet)
        covers.setContent(contentForState())
        browser?.focusAddress()
    }

    func askOwner() {
        guard state == .askingOwner, !authInFlight else { return }
        authInFlight = true
        activationGuard?.paused = true
        covers.level = CoverController.askingLevel
        let context = LAContext()
        authContext = context
        #if DEBUG
        for delay in [1, 5] {
            Task { @MainActor [weak self, weak context] in
                try? await Task.sleep(for: .seconds(delay))
                guard let self, let context, self.authContext === context else { return }
                self.covers.logWindowsAroundCover()
            }
        }
        #endif
        Task { @MainActor [weak self, weak context] in
            try? await Task.sleep(for: Self.authTimeout)
            guard let self, let context, self.authContext === context else { return }
            EscapeLog.write("The password box was open for a minute. Closed it.")
            context.invalidate()
        }
        Task { @MainActor in
            var ok = false
            do {
                ok = try await context.evaluatePolicy(OwnerAuth.policy, localizedReason: "end the visit")
            } catch {
                EscapeLog.write("Owner check didn't pass (\(error.localizedDescription)).")
            }
            self.authFinished(ok, context: context)
        }
    }

    private func authFinished(_ ok: Bool, context: LAContext) {
        // A late answer from a box that belongs to an earlier visit, or one already closed, changes nothing.
        guard context === authContext, state == .askingOwner else { return }
        authContext = nil
        authInFlight = false
        activationGuard?.paused = false
        covers.level = CoverController.guestLevel
        if ok {
            transition(.authSucceeded)
            end(reason: "Owner unlocked with Touch ID or password.")
        } else {
            transition(.authFailed)
            covers.setContent(contentForState())
            activationGuard?.reclaim()
        }
    }

    private func failsafeFired() {
        #if DEBUG
        guard isActive else { return }
        transition(.failsafeFired)
        end(reason: "\(DebugFailsafe.marker): debug visit reached 2 minutes.")
        #endif
    }

    // MARK: Ending

    private func end(reason: String) {
        #if DEBUG
        failsafe?.stop()
        failsafe = nil
        #endif
        authContext?.invalidate()
        authContext = nil
        authInFlight = false
        covers.level = CoverController.guestLevel
        activationGuard?.stop()
        activationGuard = nil
        covers.hide()
        browser?.tearDown()
        browser = nil
        NSApp.presentationOptions = []
        VisitCleanup.restoreApps(hiddenApps)
        clipboard.restore()
        hiddenApps = []
        store.delete()
        watchdog?.terminate()
        watchdog = nil
        EscapeLog.write("Visit ended. \(reason)")
        onStateChange?(state)
    }

    // MARK: Helpers

    private func transition(_ event: VisitEvent) {
        state = VisitMachine.next(state, event)
        onStateChange?(state)
    }

    private func contentForState() -> NSView {
        switch state {
        case .visiting:
            let b = browser ?? GuestBrowser(onGiveBack: { [weak self] in self?.giveBack() })
            browser = b
            return b.view
        case .askingOwner, .idle:
            return NSHostingView(rootView: UnlockView(
                onUnlock: { [weak self] in self?.askOwner() },
                onNotDoneYet: { [weak self] in self?.notDoneYet() }))
        }
    }

    /// What Gus hides for the visit. Hidden apps don't show in Mission Control or app switching.
    /// Apps the owner had already hidden aren't included, so they stay hidden afterwards too.
    private func visibleApps() -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != getpid() && !$0.isHidden
        }
    }
}
