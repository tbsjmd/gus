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
    /// Called when nothing outside Gus is on screen any more, so the start window can go.
    var onCovered: (() -> Void)?
    /// Called when the goodbye is over. The visit itself ended before it began. Returns where the cover should
    /// close to, measured across every display.
    var onGoodbyeOver: (() -> NSPoint?)?
    private(set) var isSayingGoodbye = false

    private let store = VisitRecordStore.standard
    private let covers = CoverController()
    private var activationGuard: ActivationGuard?
    private let gus: Gus
    private var screen: VisitScreen?
    private var next: VisitModel?
    private var goodbyeDone: DispatchSemaphore?
    nonisolated static let goodbyeTime = 2.4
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

    init(gus: Gus) { self.gus = gus }

    // MARK: Starting

    func start() {
        guard state == .idle else { return }
        if isSayingGoodbye { leave() }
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

    /// Makes the next guest's browser ahead of time, so "Hand it over" answers at once. Each one is used once.
    func prepare() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard let self, !self.isActive, self.next == nil else { return }
            self.next = VisitModel()
            // The first text field an app edits takes a moment to set up. Better now than while Gus is in mid-air.
            let rehearsal = CoverWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: true)
            rehearsal.isReleasedWhenClosed = false
            let field = NSTextField()
            rehearsal.contentView?.addSubview(field)
            rehearsal.makeFirstResponder(field)
        }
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
        // A new visit opens out of Gus in the start window, so the owner's windows stay until the circle has
        // passed them. After a crash everything is covered and hidden at once.
        let opening = event == .start
        NSApp.presentationOptions = KioskOptions.visit

        let g = ActivationGuard()
        g.onReclaim = { [weak self] in self?.covers.bringToFront() }
        activationGuard = g
        covers.onWake = { [weak g] in
            guard let g, !g.paused else { return }
            g.reclaim()
        }
        #if DEBUG
        failsafe = DebugFailsafeRunner(visitStart: record.startedAt) { [weak self] in
            self?.failsafeFired()
        }
        #endif

        transition(event)
        let model = next ?? VisitModel()
        next = nil
        model.phase = state == .visiting ? .arriving : .asking
        model.onGiveBack = { [weak self] in self?.giveBack() }
        model.onUnlock = { [weak self] in self?.askOwner() }
        model.onNotDoneYet = { [weak self] in self?.notDoneYet() }
        model.onLeave = { [weak self] in self?.leave() }
        let screen = VisitScreen(model: model, gus: gus)
        self.screen = screen
        let from = gus.body.center
        if opening { model.from = gus.body.shot }
        let content = NSHostingView(rootView: screen)
        if opening {
            covers.open(content, from: NSPoint(x: from.x, y: from.y), calm: gus.calm) { [weak self] in self?.covered() }
        } else {
            covers.show(content)
        }
        content.layoutSubtreeIfNeeded()  // puts the stage in the window, so its first frame can come with the cover
        gus.hush()
        gus.move(to: screen.stage)
        screen.stage.drawNow()
        if opening {
            gus.hop(to: .pile, height: 1)
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(0.2))
                model.from = nil
                try? await Task.sleep(for: .seconds(0.25))
                self?.backToGuest()
                // In case the animation never reports back. Doing this twice does no harm.
                try? await Task.sleep(for: .seconds(1))
                self?.covered()
            }
        } else {
            covered()
        }
        EscapeLog.write(event == .start ? "Visit started." : "Visit covered again; waiting for the owner.")
    }

    /// Nothing shows round the cover any more, so what's behind it can be hidden.
    private func covered() {
        guard isActive else { return }
        visibleApps().forEach { $0.hide() }
        onCovered?()
    }

    // MARK: During the visit

    func giveBack() {
        transition(.giveBack)
        guard state == .askingOwner else { return }
        screen?.browser.letGo()
        screen?.model.phase = .asking
        gus.hop(to: .pile, height: 0.4)
    }

    func notDoneYet() {
        guard !authInFlight else { return }
        transition(.notDoneYet)
        backToGuest()
        gus.hop(to: .pile, height: 0.5)
    }

    private func backToGuest() {
        guard state == .visiting else { return }
        screen?.model.phase = .visiting
        focusGuest()
    }

    /// A moment later, when the browser is back in the window.
    private func focusGuest() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(60))
            guard let self, self.state == .visiting else { return }
            self.screen?.browser.focus()
        }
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
            isSayingGoodbye = true
            transition(.authSucceeded)
            end(reason: "Owner unlocked with Touch ID or password.")
        } else {
            transition(.authFailed)
            backToGuest()
            gus.body.refuse()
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

    /// Everything that ends a visit happens here, at once. Only then, and only for the owner, does Gus say goodbye.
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
        if isSayingGoodbye { covers.letGo() } else { covers.hide() }
        screen?.browser.tearDown()
        NSApp.presentationOptions = []
        VisitCleanup.restoreApps(hiddenApps)
        clipboard.restore()
        hiddenApps = []
        store.delete()
        watchdog?.terminate()
        watchdog = nil
        EscapeLog.write("Visit ended. \(reason)")
        if isSayingGoodbye { sayGoodbye() } else { screen = nil }
        onStateChange?(state)
    }

    private func sayGoodbye() {
        screen?.model.phase = .goodbye
        gus.hop(to: .floor)
        let done = DispatchSemaphore(value: 0)
        goodbyeDone = done
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(Self.goodbyeTime))
            guard let self, self.goodbyeDone === done else { return }
            self.leave()
        }
        // The visit is already over, so if Gus gets stuck here he quits, and macOS takes the cover away with him.
        Thread.detachNewThread {
            if done.wait(timeout: .now() + Self.goodbyeTime + 5) == .timedOut { _exit(0) }
        }
    }

    private func leave() {
        guard isSayingGoodbye else { return }
        isSayingGoodbye = false
        if let center = onGoodbyeOver?() { covers.close(onto: center, calm: gus.calm) } else { covers.hide() }
        screen = nil
        goodbyeDone?.signal()
        goodbyeDone = nil
    }

    // MARK: Helpers

    private func transition(_ event: VisitEvent) {
        state = VisitMachine.next(state, event)
        onStateChange?(state)
    }

    /// What Gus hides for the visit. Hidden apps don't show in Mission Control or app switching.
    /// Apps the owner had already hidden aren't included, so they stay hidden afterwards too.
    private func visibleApps() -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.processIdentifier != getpid() && !$0.isHidden
        }
    }
}
