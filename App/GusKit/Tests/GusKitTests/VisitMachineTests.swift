import Testing
@testable import GusKit

@Suite("Visit states")
struct VisitMachineTests {
    @Test func startBeginsAVisit() {
        #expect(VisitMachine.next(.idle, .start) == .visiting)
    }

    @Test func giveBackAsksForTheOwner() {
        #expect(VisitMachine.next(.visiting, .giveBack) == .askingOwner)
    }

    @Test func ownerSuccessEndsTheVisit() {
        #expect(VisitMachine.next(.askingOwner, .authSucceeded) == .idle)
    }

    @Test func failedOrCancelledAuthReturnsToTheVisit() {
        #expect(VisitMachine.next(.askingOwner, .authFailed) == .visiting)
    }

    @Test func notDoneYetReturnsToTheVisit() {
        #expect(VisitMachine.next(.askingOwner, .notDoneYet) == .visiting)
    }

    @Test(arguments: [VisitState.idle, .visiting, .askingOwner])
    func failsafeAlwaysEndsTheVisit(from state: VisitState) {
        #expect(VisitMachine.next(state, .failsafeFired) == .idle)
    }

    @Test func authSuccessWithoutAPromptDoesNothing() {
        // Only a success that answers "Is that you?" may end a visit.
        #expect(VisitMachine.next(.visiting, .authSucceeded) == .visiting)
    }

    @Test func guestEventsNeverReachIdle() {
        let guestEvents: [VisitEvent] = [.start, .giveBack, .authFailed, .notDoneYet, .recovered]
        for from in [VisitState.visiting, .askingOwner] {
            for event in guestEvents {
                #expect(VisitMachine.next(from, event) != .idle, "\(from) + \(event)")
            }
        }
    }

    @Test func recoveredVisitWaitsForTheOwner() {
        // After a crash, Gus covers the screen with "Is that you?". "Not done yet" can still return to a fresh browser.
        #expect(VisitMachine.next(.idle, .recovered) == .askingOwner)
    }

    @Test func recoveredDuringAVisitChangesNothing() {
        #expect(VisitMachine.next(.visiting, .recovered) == .visiting)
    }

    @Test func startWhileIdleOnlyAndGiveBackWhileIdleIsIgnored() {
        #expect(VisitMachine.next(.idle, .giveBack) == .idle)
        #expect(VisitMachine.next(.idle, .authSucceeded) == .idle)
    }
}
