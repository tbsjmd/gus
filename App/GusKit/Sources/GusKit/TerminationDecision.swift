public enum QuitReason {
    /// Four-character Apple event code, such as "shut".
    public static func code(_ s: String) -> UInt32 {
        s.utf8.prefix(4).reduce(0) { ($0 << 8) | UInt32($1) }
    }

    /// True for the reasons macOS itself gives when shutting down, restarting or logging out.
    public static func isSystem(_ reason: UInt32?) -> Bool {
        guard let reason else { return false }
        return ["shut", "rest", "rlgo", "logo"].map(code).contains(reason)
    }
}

public enum TerminationDecision: Equatable, Sendable {
    case allow
    case cancel

    /// During a visit Gus never agrees to quit, even for a restart. If it did and another app then cancelled
    /// the restart, the desktop would be left uncovered. A forced restart doesn't ask, so it still works.
    public static func decide(visitActive: Bool) -> TerminationDecision {
        visitActive ? .cancel : .allow
    }
}
