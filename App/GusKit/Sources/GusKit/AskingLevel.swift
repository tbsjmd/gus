#if DEBUG
/// How high the cover sits while the password box is up. Test builds can compare these, because only a real
/// visit shows which ones hide the box. Release always uses today's level.
public enum AskingLevel: Int, CaseIterable, Sendable {
    case today = 0
    case aboveMenuBar = 26
    case aboveMenus = 102
    case justUnderGuestCover = 999

    public var label: String {
        switch self {
        case .today: "0: today's level"
        case .aboveMenuBar: "26: above the menu bar"
        case .aboveMenus: "102: above open menus"
        case .justUnderGuestCover: "999: just under the guest's cover"
        }
    }
}
#endif
