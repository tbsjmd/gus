import AppKit
import Testing
@testable import GusKit

/// These use a private pasteboard, never the real clipboard.
@Suite("Owner's clipboard")
@MainActor
struct ClipboardKeeperTests {
    let board = NSPasteboard.withUniqueName()
    let custom = NSPasteboard.PasteboardType("com.example.custom")

    func copy(_ strings: String...) {
        board.clearContents()
        board.writeObjects(strings.map { s in
            let item = NSPasteboardItem()
            item.setString(s, forType: .string)
            item.setData(Data([1, 2, 3]), forType: custom)
            return item
        })
    }

    @Test func everyItemAndTypeComesBack() {
        copy("one", "two")
        let keeper = ClipboardKeeper(board)
        #expect(keeper.save())
        keeper.clear()
        keeper.restore()
        #expect(board.pasteboardItems?.map { $0.string(forType: .string) } == ["one", "two"])
        #expect(board.pasteboardItems?.allSatisfy { $0.data(forType: custom) == Data([1, 2, 3]) } == true)
    }

    @Test func typesKeepTheirOrder() {
        // Apps paste the first type they understand, so the order is part of the content.
        let types = ["a", "b", "c", "d", "e", "f"].map { NSPasteboard.PasteboardType("com.example.\($0)") }
        let item = NSPasteboardItem()
        types.forEach { item.setData(Data([1]), forType: $0) }
        board.clearContents()
        board.writeObjects([item])
        let keeper = ClipboardKeeper(board)
        _ = keeper.save()
        keeper.restore()
        #expect(board.pasteboardItems?.first?.types == types)
    }

    @Test func clearLeavesNothingForTheGuest() {
        copy("secret")
        let keeper = ClipboardKeeper(board)
        _ = keeper.save()
        keeper.clear()
        #expect(board.pasteboardItems?.isEmpty != false)
        #expect(board.string(forType: .string) == nil)
    }

    @Test func whatTheGuestCopiedIsRemoved() {
        copy("owner")
        let keeper = ClipboardKeeper(board)
        _ = keeper.save()
        keeper.clear()
        copy("guest", "guest two")
        keeper.restore()
        #expect(board.pasteboardItems?.map { $0.string(forType: .string) } == ["owner"])
    }

    @Test func restoringWithNothingSavedStillRemovesTheGuestsCopy() {
        let keeper = ClipboardKeeper(board)
        copy("guest")
        keeper.restore()
        #expect(board.string(forType: .string) == nil)
    }

    @Test func theSavedCopyIsForgottenOnceUsed() {
        copy("owner")
        let keeper = ClipboardKeeper(board)
        _ = keeper.save()
        keeper.restore()
        keeper.restore()
        #expect(board.string(forType: .string) == nil)
    }

    @Test func anEmptyClipboardCountsAsSaved() {
        board.clearContents()
        #expect(ClipboardKeeper(board).save())
    }
}
