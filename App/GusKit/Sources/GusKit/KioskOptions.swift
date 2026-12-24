import AppKit

public enum KioskOptions {
    /// What Gus asks macOS for while a visit is on screen. These only apply while Gus is the active app.
    public static let visit: NSApplication.PresentationOptions = [
        .hideDock, .hideMenuBar, .disableProcessSwitching, .disableForceQuit,
        .disableSessionTermination, .disableHideApplication, .disableAppleMenu,
    ]

    /// Apple's documented rules for combining presentation options. A bad combination raises an exception.
    public static func isValid(_ o: NSApplication.PresentationOptions) -> Bool {
        let dock = o.contains(.hideDock) || o.contains(.autoHideDock)
        if o.contains(.hideDock) && o.contains(.autoHideDock) { return false }
        if o.contains(.hideMenuBar) && o.contains(.autoHideMenuBar) { return false }
        if o.contains(.hideMenuBar) && !o.contains(.hideDock) { return false }
        if o.contains(.autoHideMenuBar) && !dock { return false }
        let needsDock: NSApplication.PresentationOptions = [
            .disableProcessSwitching, .disableForceQuit, .disableSessionTermination, .disableMenuBarTransparency,
        ]
        if !o.isDisjoint(with: needsDock) && !dock { return false }
        if o.contains(.autoHideToolbar) && !(o.contains(.fullScreen) && o.contains(.autoHideMenuBar)) { return false }
        return true
    }
}
