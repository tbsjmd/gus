public enum QuitReason {
    /// Four-character Apple event code, such as "shut".
    public static func code(_ s: String) -> UInt32 {
        s.utf8.prefix(4).reduce(0) { ($0 << 8) | UInt32($1) }
    }

    /// Reasons macOS itself gives when shutting down, restarting or logging out.
    public static let systemReasons: Set<UInt32> = Set(["shut", "rest", "rlgo", "logo"].map(code))
}

public enum TerminationDecision: Equatable, Sendable {
    case allow
    case cancel

    public static func decide(visitActive: Bool, quitReason: UInt32?) -> TerminationDecision {
        guard visitActive else { return .allow }
        guard let quitReason, QuitReason.systemReasons.contains(quitReason) else { return .cancel }
        return .allow
    }
}
