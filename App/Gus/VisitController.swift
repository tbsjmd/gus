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
    private var hiddenApps: [NSRunningApplication] = []
    private var authInFlight = false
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
        guard let boot = BootSession.current() else {
            EscapeLog.write("Did not start: couldn't read the boot session, so a restart might not end the visit.")
            return
        }
        begin(VisitRecord(startedAt: Date(), bootSessionID: boot, ownerPID: getpid(), phase: .visiting), event: .start)
    }

    func recover(from record: VisitRecord) {
        var r = record
        r.recoveries += 1
        r.ownerPID = getpid()
        EscapeLog.write("Reopened after Gus stopped during a visit (relaunch \(r.recoveries)).")
        begin(r, event: .recovered)
    }

    private func begin(_ record: VisitRecord, event: VisitEvent) {
        do {
            try store.save(record)
        } catch {
            EscapeLog.write("Did not start: couldn't save the visit record (\(error.localizedDescription)).")
            return
        }
        precondition(KioskOptions.isValid(KioskOptions.visit))
        NSApp.activate()
        hideOtherApps()
        NSApp.presentationOptions = KioskOptions.visit

        let g = ActivationGuard()
        g.onReclaim = { [weak self] in self?.covers.bringToFront() }
        activationGuard = g
        covers.onWake = { [weak g] in g?.reclaim() }
        watchdog = Watchdog.spawn(watching: getpid())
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
        Task { @MainActor in
            var ok = false
            do {
                ok = try await context.evaluatePolicy(OwnerAuth.policy, localizedReason: "end the visit")
            } catch {
                EscapeLog.write("Owner check didn't pass (\(error.localizedDescription)).")
            }
            self.authFinished(ok)
        }
    }

    private func authFinished(_ ok: Bool) {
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

    /// macOS is shutting down, restarting or logging out: rule 3, that always ends the visit.
    func endForSystem() {
        guard isActive else { return }
        state = .idle
        end(reason: "macOS is shutting down, restarting or logging out.")
    }

    // MARK: Ending

    private func end(reason: String) {
        #if DEBUG
        failsafe?.stop()
        failsafe = nil
        #endif
        activationGuard?.stop()
        activationGuard = nil
        covers.hide()
        browser?.tearDown()
        browser = nil
        NSApp.presentationOptions = []
        hiddenApps.forEach { $0.unhide() }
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
            if browser == nil { browser = GuestBrowser(onGiveBack: { [weak self] in self?.giveBack() }) }
            return browser!.view
        case .askingOwner, .idle:
            return NSHostingView(rootView: UnlockView(
                onUnlock: { [weak self] in self?.askOwner() },
                onNotDoneYet: { [weak self] in self?.notDoneYet() }))
        }
    }

    /// Hidden apps don't show in Mission Control or app switching. They come back when the visit ends.
    private func hideOtherApps() {
        let me = getpid()
        hiddenApps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != me && !$0.isHidden
        }
        hiddenApps.forEach { $0.hide() }
    }
}
