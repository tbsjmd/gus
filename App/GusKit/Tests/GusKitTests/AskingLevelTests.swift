#if DEBUG
import AppKit
import Testing
@testable import GusKit

@Suite("Cover levels to compare")
struct AskingLevelTests {
    @Test func theFirstChoiceIsTodaysLevel() {
        #expect(AskingLevel.allCases.first == .today)
        #expect(AskingLevel.today.rawValue == NSWindow.Level.normal.rawValue)
    }

    @Test func everyChoiceIsBelowTheGuestCover() {
        #expect(AskingLevel.allCases.allSatisfy { $0.rawValue < NSWindow.Level.screenSaver.rawValue })
    }

    @Test func aboveMenuBarCoversTheMenuBarAndItsIcons() {
        #expect(AskingLevel.aboveMenuBar.rawValue > NSWindow.Level.statusBar.rawValue)
    }
}
#endif
