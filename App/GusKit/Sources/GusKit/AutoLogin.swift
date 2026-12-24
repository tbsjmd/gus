import Foundation

public enum AutoLoginStatus: Equatable, Sendable {
    case off
    case on(user: String)
}

/// Automatic login lets a restart skip the password. Gus only reads this setting; it never changes it.
public enum AutoLogin {
    public static let systemPlist = URL(fileURLWithPath: "/Library/Preferences/com.apple.loginwindow.plist")

    public static func status(from plist: [String: Any]?) -> AutoLoginStatus {
        guard let user = plist?["autoLoginUser"] as? String, !user.isEmpty else { return .off }
        return .on(user: user)
    }

    public static func read(plistAt url: URL = systemPlist) -> AutoLoginStatus {
        status(from: NSDictionary(contentsOf: url) as? [String: Any])
    }
}
