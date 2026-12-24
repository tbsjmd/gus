import LocalAuthentication

public enum OwnerAuthAvailability: Equatable, Sendable {
    case available
    case unavailable(String)
}

public enum OwnerAuth {
    /// Touch ID or Apple Watch first, with the Mac password as the fallback.
    public static let policy: LAPolicy = .deviceOwnerAuthentication

    public static func availability(canEvaluate: Bool, errorCode: Int?) -> OwnerAuthAvailability {
        if canEvaluate { return .available }
        if errorCode == LAError.Code.passcodeNotSet.rawValue {
            return .unavailable("This Mac has no login password, so Gus couldn't let you back in. Set a password first.")
        }
        return .unavailable("Gus can't ask for Touch ID or your password right now, so it won't start a visit.")
    }

    /// Asks macOS now. Gus only starts a visit when this says .available.
    public static func checkNow() -> OwnerAuthAvailability {
        var error: NSError?
        let ok = LAContext().canEvaluatePolicy(policy, error: &error)
        return availability(canEvaluate: ok, errorCode: error?.code)
    }
}
