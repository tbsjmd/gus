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
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        // O_APPEND keeps lines from Gus and its watchdog from overwriting each other.
        let fd = open(url.path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard fd >= 0 else { return }
        defer { close(fd) }
        _ = Array(line.utf8).withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
    }
}
