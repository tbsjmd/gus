import Testing
@testable import GusKit

@Suite("Quitting during a visit")
struct TerminationDecisionTests {
    @Test func anyQuitIsAllowedWithoutAVisit() {
        #expect(TerminationDecision.decide(visitActive: false, quitReason: nil) == .allow)
    }

    @Test func plainQuitIsCancelledDuringAVisit() {
        // Command-Q or a script asking Gus to quit carries no reason.
        #expect(TerminationDecision.decide(visitActive: true, quitReason: nil) == .cancel)
    }

    @Test(arguments: ["shut", "rest", "rlgo", "logo"])
    func macOSShutdownRestartAndLogoutAreAllowed(_ reason: String) {
        // Rule 3: a restart always ends the visit.
        #expect(TerminationDecision.decide(visitActive: true, quitReason: QuitReason.code(reason)) == .allow)
    }

    @Test func unknownReasonIsCancelledDuringAVisit() {
        #expect(TerminationDecision.decide(visitActive: true, quitReason: QuitReason.code("abcd")) == .cancel)
    }

    @Test func codeMakesTheFourCharacterValue() {
        #expect(QuitReason.code("shut") == 0x7368_7574)
    }
}
