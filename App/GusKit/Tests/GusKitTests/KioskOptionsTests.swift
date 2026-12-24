import AppKit
import Testing
@testable import GusKit

@Suite("Kiosk options")
struct KioskOptionsTests {
    @Test func visitOptionsAreValid() {
        #expect(KioskOptions.isValid(KioskOptions.visit))
    }

    @Test func visitOptionsBlockTheMainExits() {
        let o = KioskOptions.visit
        #expect(o.contains(.disableProcessSwitching))
        #expect(o.contains(.disableForceQuit))
        #expect(o.contains(.hideDock))
        #expect(o.contains(.hideMenuBar))
        #expect(o.contains(.disableAppleMenu))
        #expect(o.contains(.disableHideApplication))
        #expect(o.contains(.disableSessionTermination))
    }

    @Test func dockOptionsAreMutuallyExclusive() {
        #expect(!KioskOptions.isValid([.hideDock, .autoHideDock]))
    }

    @Test func menuBarOptionsAreMutuallyExclusive() {
        #expect(!KioskOptions.isValid([.hideDock, .hideMenuBar, .autoHideMenuBar]))
    }

    @Test func hideMenuBarNeedsHideDock() {
        #expect(!KioskOptions.isValid([.hideMenuBar]))
        #expect(!KioskOptions.isValid([.hideMenuBar, .autoHideDock]))
    }

    @Test func autoHideMenuBarNeedsADockOption() {
        #expect(!KioskOptions.isValid([.autoHideMenuBar]))
        #expect(KioskOptions.isValid([.autoHideMenuBar, .autoHideDock]))
    }

    @Test(arguments: [
        NSApplication.PresentationOptions.disableProcessSwitching,
        .disableForceQuit, .disableSessionTermination, .disableMenuBarTransparency,
    ])
    func disableOptionsNeedADockOption(_ option: NSApplication.PresentationOptions) {
        #expect(!KioskOptions.isValid(option))
        #expect(KioskOptions.isValid([option, .hideDock]))
    }

    @Test func autoHideToolbarNeedsFullScreenAndAutoHideMenuBar() {
        #expect(!KioskOptions.isValid([.autoHideToolbar, .autoHideMenuBar, .autoHideDock]))
        #expect(KioskOptions.isValid([.autoHideToolbar, .fullScreen, .autoHideMenuBar, .autoHideDock]))
    }
}
