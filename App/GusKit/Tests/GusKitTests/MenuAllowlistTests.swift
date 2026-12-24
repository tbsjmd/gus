import Testing
@testable import GusKit

@Suite("Right-click menu filter")
struct MenuAllowlistTests {
    typealias E = MenuEntry

    @Test(arguments: [
        "WKMenuItemIdentifierCopy", "WKMenuItemIdentifierCopyLink", "WKMenuItemIdentifierPaste",
        "WKMenuItemIdentifierGoBack", "WKMenuItemIdentifierGoForward", "WKMenuItemIdentifierReload",
    ])
    func safeWebKitItemsAreKept(_ id: String) {
        #expect(MenuAllowlist.keeps(E(identifier: id, action: nil)))
    }

    @Test(arguments: [
        "WKMenuItemIdentifierShareMenu", "WKMenuItemIdentifierLookUp", "WKMenuItemIdentifierSearchWeb",
        "WKMenuItemIdentifierOpenLinkInNewWindow", "WKMenuItemIdentifierDownloadLinkedFile",
        "WKMenuItemIdentifierDownloadImage", "WKMenuItemIdentifierSpeechMenu",
        "WKMenuItemIdentifierAddHighlightToNewQuickNote", "WKMenuItemIdentifierRevealImage",
        "WKMenuItemIdentifierTranslate", "WKMenuItemIdentifierWritingTools",
        "WKMenuItemIdentifierInspectElement", "SomethingNewInAFutureMacOS",
    ])
    func everythingElseIsDropped(_ id: String) {
        #expect(!MenuAllowlist.keeps(E(identifier: id, action: nil)))
    }

    @Test(arguments: ["cut:", "copy:", "paste:", "pasteAsPlainText:", "selectAll:"])
    func standardEditActionsAreKept(_ action: String) {
        #expect(MenuAllowlist.keeps(E(identifier: nil, action: action)))
    }

    @Test func unknownItemsWithoutIdentifierAreDropped() {
        // Services and similar items arrive this way.
        #expect(!MenuAllowlist.keeps(E(identifier: nil, action: "doServiceThing:")))
        #expect(!MenuAllowlist.keeps(E(identifier: nil, action: nil)))
    }

    @Test func keptIndicesPointAtTheItemsToKeep() {
        let input = [E.separator, E(identifier: "WKMenuItemIdentifierShareMenu", action: nil), E.separator,
                     E(identifier: "WKMenuItemIdentifierCopy", action: nil), E.separator, E.separator,
                     E(identifier: "WKMenuItemIdentifierReload", action: nil), E.separator]
        #expect(MenuAllowlist.keptIndices(input) == [3, 4, 6])
    }

    @Test func filterTidiesSeparators() {
        let input = [E.separator, E(identifier: "WKMenuItemIdentifierShareMenu", action: nil), E.separator,
                     E(identifier: "WKMenuItemIdentifierCopy", action: nil), E.separator, E.separator,
                     E(identifier: "WKMenuItemIdentifierReload", action: nil), E.separator]
        let out = MenuAllowlist.filter(input)
        #expect(out == [E(identifier: "WKMenuItemIdentifierCopy", action: nil), E.separator,
                        E(identifier: "WKMenuItemIdentifierReload", action: nil)])
    }
}
