import AppKit

/// Holds the owner's clipboard for the length of a visit. Memory only: never written to disk or the log.
@MainActor
public final class ClipboardKeeper {
    private let board: NSPasteboard
    private var saved: [[(type: NSPasteboard.PasteboardType, data: Data)]] = []

    public init(_ board: NSPasteboard) { self.board = board }

    /// macOS may ask the owner's permission here. False means there was something Gus couldn't read.
    public func save() -> Bool {
        let hadContent = board.types?.isEmpty == false
        saved = (board.pasteboardItems ?? []).map { item in
            item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
        }.filter { !$0.isEmpty }
        return !hadContent || !saved.isEmpty
    }

    public func clear() { board.clearContents() }

    /// Removes whatever the guest copied, then puts the owner's back, on this Mac only.
    public func restore() {
        board.prepareForNewContents(with: .currentHostOnly)
        let items = saved.map { contents in
            let item = NSPasteboardItem()
            for (type, data) in contents { item.setData(data, forType: type) }
            return item
        }
        if !items.isEmpty { board.writeObjects(items) }
        saved = []
    }
}
