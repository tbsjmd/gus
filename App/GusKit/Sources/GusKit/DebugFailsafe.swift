#if DEBUG
import Foundation

/// Safety rule 2: every debug build ends a visit by itself after 2 minutes, whatever else fails.
/// This type only exists in debug builds; Scripts/check-release.sh proves Release has no trace of it.
public enum DebugFailsafe {
    public static let marker = "GUS_DEBUG_FAILSAFE"
    public static let limit: TimeInterval = 120

    public static func deadline(visitStart: Date) -> Date {
        visitStart.addingTimeInterval(limit)
    }

    public static func hasExpired(visitStart: Date, now: Date) -> Bool {
        now >= deadline(visitStart: visitStart)
    }
}
#endif
