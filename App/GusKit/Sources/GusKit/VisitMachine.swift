/// Where a visit is. Only the owner (or the debug failsafe) can move it back to idle.
public enum VisitState: Equatable, Sendable {
    case idle
    case visiting
    case askingOwner
}

public enum VisitEvent: Equatable, Sendable {
    case start
    case giveBack
    case authSucceeded
    case authFailed
    case notDoneYet
    case failsafeFired
    /// Gus relaunched after dying mid-visit.
    case recovered
}

public enum VisitMachine {
    public static func next(_ state: VisitState, _ event: VisitEvent) -> VisitState {
        switch (state, event) {
        case (_, .failsafeFired): return .idle
        case (.idle, .start): return .visiting
        case (.idle, .recovered): return .askingOwner
        case (.visiting, .giveBack): return .askingOwner
        case (.askingOwner, .authSucceeded): return .idle
        case (.askingOwner, .authFailed), (.askingOwner, .notDoneYet): return .visiting
        default: return state
        }
    }
}
