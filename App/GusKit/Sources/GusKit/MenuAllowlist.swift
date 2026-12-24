/// A right-click menu item, reduced to what the filter needs.
public struct MenuEntry: Equatable, Sendable {
    public var identifier: String?
    public var action: String?
    public var isSeparator: Bool

    public init(identifier: String?, action: String?, isSeparator: Bool = false) {
        self.identifier = identifier
        self.action = action
        self.isSeparator = isSeparator
    }

    public static let separator = MenuEntry(identifier: nil, action: nil, isSeparator: true)
}

/// Keeps only items Gus knows are harmless. WebKit's identifiers are not in Apple's public headers,
/// so this fails closed: an unknown or renamed item is dropped.
public enum MenuAllowlist {
    public static let identifiers: Set<String> = [
        "WKMenuItemIdentifierCopy", "WKMenuItemIdentifierCopyLink", "WKMenuItemIdentifierCopyImage",
        "WKMenuItemIdentifierPaste", "WKMenuItemIdentifierGoBack", "WKMenuItemIdentifierGoForward",
        "WKMenuItemIdentifierReload",
    ]
    public static let actions: Set<String> = ["cut:", "copy:", "paste:", "pasteAsPlainText:", "selectAll:"]

    public static func keeps(_ e: MenuEntry) -> Bool {
        if e.isSeparator { return true }
        if let id = e.identifier, identifiers.contains(id) { return true }
        if let a = e.action, actions.contains(a) { return true }
        return false
    }

    /// Positions of the items to keep, with stray separators removed.
    public static func keptIndices(_ entries: [MenuEntry]) -> [Int] {
        var out: [Int] = []
        for (i, e) in entries.enumerated() where keeps(e) {
            if e.isSeparator && (out.isEmpty || entries[out.last!].isSeparator) { continue }
            out.append(i)
        }
        if let last = out.last, entries[last].isSeparator { out.removeLast() }
        return out
    }

    public static func filter(_ entries: [MenuEntry]) -> [MenuEntry] {
        keptIndices(entries).map { entries[$0] }
    }
}
