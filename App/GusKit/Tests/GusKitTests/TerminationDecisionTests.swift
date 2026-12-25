import Testing
@testable import GusKit

@Suite("Quitting during a visit")
struct TerminationDecisionTests {
    @Test func anyQuitIsAllowedWithoutAVisit() {
        #expect(TerminationDecision.decide(visitActive: false) == .allow)
    }

    @Test func everyQuitIsCancelledDuringAVisit() {
        // Even when macOS asks: if another app then cancels the restart, the desktop would be exposed.
        #expect(TerminationDecision.decide(visitActive: true) == .cancel)
    }

    @Test(arguments: ["shut", "rest", "rlgo", "logo"])
    func shutdownRestartAndLogoutAreRecognised(_ reason: String) {
        #expect(QuitReason.isSystem(QuitReason.code(reason)))
    }

    @Test func otherReasonsAreNotFromMacOS() {
        #expect(!QuitReason.isSystem(nil))
        #expect(!QuitReason.isSystem(QuitReason.code("abcd")))
    }

    @Test func codeMakesTheFourCharacterValue() {
        #expect(QuitReason.code("shut") == 0x7368_7574)
    }
}
