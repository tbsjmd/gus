import LocalAuthentication
import Testing
@testable import GusKit

@Suite("Can the owner get back in?")
struct OwnerAuthTests {
    @Test func policyAllowsPasswordFallback() {
        #expect(OwnerAuth.policy == .deviceOwnerAuthentication)
    }

    @Test func availableWhenThePolicyCanRun() {
        #expect(OwnerAuth.availability(canEvaluate: true, errorCode: nil) == .available)
    }

    @Test func noPasswordBlocksStart() {
        let a = OwnerAuth.availability(canEvaluate: false, errorCode: LAError.Code.passcodeNotSet.rawValue)
        guard case .unavailable(let why) = a else { Issue.record("expected unavailable"); return }
        #expect(why.contains("password"))
    }

    @Test func anyOtherFailureAlsoBlocksStart() {
        let a = OwnerAuth.availability(canEvaluate: false, errorCode: -9999)
        #expect(a != .available)
    }

    @Test func failureWithoutErrorStillBlocksStart() {
        #expect(OwnerAuth.availability(canEvaluate: false, errorCode: nil) != .available)
    }
}
