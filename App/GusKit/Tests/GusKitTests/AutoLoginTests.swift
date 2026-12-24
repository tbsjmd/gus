import Foundation
import Testing
@testable import GusKit

@Suite("Automatic login check")
struct AutoLoginTests {
    @Test func missingFileMeansOff() {
        #expect(AutoLogin.status(from: nil) == .off)
    }

    @Test func missingKeyMeansOff() {
        #expect(AutoLogin.status(from: ["lastUserName": "someone"]) == .off)
    }

    @Test func emptyUserMeansOff() {
        #expect(AutoLogin.status(from: ["autoLoginUser": ""]) == .off)
    }

    @Test func userNameMeansOn() {
        #expect(AutoLogin.status(from: ["autoLoginUser": "sam"]) == .on(user: "sam"))
    }

    @Test func readsAPlistFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("gus-loginwindow-\(UUID()).plist")
        try (["autoLoginUser": "sam"] as NSDictionary).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(AutoLogin.read(plistAt: url) == .on(user: "sam"))
    }

    @Test func unreadableFileMeansOff() {
        #expect(AutoLogin.read(plistAt: URL(fileURLWithPath: "/nonexistent/gus.plist")) == .off)
    }
}
