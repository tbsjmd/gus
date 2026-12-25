import AppKit
import GusKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let visit = VisitController()
    private var startWindow: NSWindow?
    private var quitItem: NSMenuItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()
        visit.onStateChange = { [weak self] state in self?.stateChanged(state) }

        let store = VisitRecordStore.standard
        let record = store.load()
        switch RecoveryDecision.decide(record: record, currentBoot: BootSession.current(),
                                       currentLogin: LoginSession.current(), now: Date(), debugLimit: Watchdog.debugLimit) {
        case .recover:
            if let record { visit.recover(from: record) } else { showStart() }
        case .finish, .giveUp:
            if let record { VisitCleanup.finish(record) }
            store.delete()
            EscapeLog.write("Found a visit that had already ended. Brought back the apps Gus hid\(record?.phase == .gaveUp ? "" : " and cleared the clipboard").")
            showStart()
        case .discard:
            store.delete()
            EscapeLog.write("Found a visit from before a restart or logout. Discarded it.")
            showStart()
        case .none:
            showStart()
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let reason = NSAppleEventManager.shared().currentAppleEvent?
            .attributeDescriptor(forKeyword: QuitReason.code("why?"))?.enumCodeValue
        switch TerminationDecision.decide(visitActive: visit.isActive) {
        case .cancel:
            EscapeLog.write(QuitReason.isSystem(reason)
                ? "macOS asked Gus to quit for a restart, shutdown or logout. Refused, so the cover stays up."
                : "ESCAPE ATTEMPT: something asked Gus to quit during a visit. Refused.")
            return .terminateCancel
        case .allow:
            return .terminateNow
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !visit.isActive { showStart() }
        return true
    }

    private func stateChanged(_ state: VisitState) {
        quitItem?.isHidden = state != .idle
        if state == .idle {
            showStart()
        } else {
            startWindow?.orderOut(nil)
        }
    }

    private func showStart() {
        let view = StartView(autoLogin: AutoLogin.read(), ownerAuth: OwnerAuth.checkNow()) { [weak self] in
            self?.visit.start()
        }
        let window = startWindow ?? NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable],
                                             backing: .buffered, defer: false)
        window.title = "Gus"
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        window.setContentSize(window.contentView!.fittingSize)
        window.center()
        startWindow = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        let quit = NSMenuItem(title: "Quit Gus", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenu.addItem(quit)
        appItem.submenu = appMenu
        main.addItem(appItem)
        quitItem = quit

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)
        NSApp.mainMenu = main
        NSApp.servicesMenu = nil
    }
}
