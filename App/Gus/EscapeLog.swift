import Foundation

/// A plain text log the owner reads after testing: ~/Library/Logs/Gus/escapes.log.
/// It records what Gus saw (another app came forward, a link was blocked, a display changed).
/// It never records the pages or addresses the guest visits.
enum EscapeLog {
    static let url: URL = {
        let logs = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Logs/Gus", isDirectory: true)
        return logs.appendingPathComponent("escapes.log")
    }()

    private static let lock = NSLock()

    static func write(_ message: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date()))  \(message)\n"
        lock.lock()
        defer { lock.unlock() }
        let fm = FileManager.default
        try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !fm.fileExists(atPath: url.path) { fm.createFile(atPath: url.path, contents: nil) }
        guard let h = try? FileHandle(forWritingTo: url) else { return }
        defer { try? h.close() }
        _ = try? h.seekToEnd()
        try? h.write(contentsOf: Data(line.utf8))
    }
}
