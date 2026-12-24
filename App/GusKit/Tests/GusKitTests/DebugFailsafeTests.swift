#if DEBUG
import Foundation
import Testing
@testable import GusKit

@Suite("Debug failsafe")
struct DebugFailsafeTests {
    let start = Date(timeIntervalSinceReferenceDate: 1_000)

    @Test func limitIsTwoMinutes() {
        #expect(DebugFailsafe.limit == 120)
    }

    @Test func deadlineIsTwoMinutesAfterStart() {
        #expect(DebugFailsafe.deadline(visitStart: start) == start.addingTimeInterval(120))
    }

    @Test func notExpiredAt119Seconds() {
        #expect(!DebugFailsafe.hasExpired(visitStart: start, now: start.addingTimeInterval(119)))
    }

    @Test func expiredAt120Seconds() {
        #expect(DebugFailsafe.hasExpired(visitStart: start, now: start.addingTimeInterval(120)))
    }

    @Test func expiredLongAfter() {
        #expect(DebugFailsafe.hasExpired(visitStart: start, now: start.addingTimeInterval(3_600)))
    }

    @Test func markerIsTheStringTheReleaseCheckLooksFor() {
        #expect(DebugFailsafe.marker == "GUS_DEBUG_FAILSAFE")
    }
}
#endif
