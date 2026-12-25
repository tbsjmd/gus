import Darwin
import Foundation
import Security

/// Saved while a visit runs so a relaunched Gus knows to cover the screen again.
/// File: ~/Library/Application Support/Gus/visit.json, for example
/// {"startedAt":"2027-01-01T12:00:00Z","bootSessionID":"…","loginSessionID":100020,"ownerPID":123,"phase":"visiting","recoveries":0,
/// "hiddenApps":[{"pid":456,"bundleID":"com.apple.mail"}]}
public struct VisitRecord: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable {
        case visiting, ended
        /// Gus crashed too often. The desktop is open, but the apps stay hidden until Gus is next opened.
        case gaveUp
    }

    public var startedAt: Date
    public var bootSessionID: String
    public var loginSessionID: UInt32
    public var ownerPID: Int32
    public var phase: Phase
    /// How many times Gus has relaunched into this visit after dying.
    public var recoveries: Int
    /// The apps Gus hid when the visit started. Never added to later, so it can't pick up apps the guest opened.
    public var hiddenApps: [HiddenApp]

    public init(startedAt: Date, bootSessionID: String, loginSessionID: UInt32, ownerPID: Int32, phase: Phase,
                recoveries: Int = 0, hiddenApps: [HiddenApp] = []) {
        self.startedAt = startedAt
        self.bootSessionID = bootSessionID
        self.loginSessionID = loginSessionID
        self.ownerPID = ownerPID
        self.phase = phase
        self.recoveries = recoveries
        self.hiddenApps = hiddenApps
    }
}

public struct HiddenApp: Codable, Hashable, Sendable {
    public var pid: Int32
    public var bundleID: String?

    public init(pid: Int32, bundleID: String?) {
        self.pid = pid
        self.bundleID = bundleID
    }

    /// The saved apps that are still running. A process ID that now belongs to another app doesn't count.
    public static func toRestore(_ saved: [HiddenApp], running: [HiddenApp]) -> [HiddenApp] {
        saved.filter(running.contains)
    }
}

public enum RecoveryDecision: Equatable, Sendable {
    case none
    case recover
    /// The visit is over but nothing tidied up after it: bring the hidden apps back and clear the clipboard.
    case finish
    /// Gus crashed too often to reopen.
    case giveUp
    /// The visit belongs to another boot or login: only the record is left to remove.
    case discard

    /// Only when Gus died with the visit still on. Never after a normal end or the debug limit.
    public var sleepsDisplay: Bool { self == .recover || self == .giveUp }

    /// Stops a crash loop: after this many relaunches the visit is given up.
    public static let maxRecoveries = 3

    /// A restart or logout always ends a visit: a record from another boot or login is thrown away.
    public static func decide(record: VisitRecord?, currentBoot: String?, currentLogin: UInt32?, now: Date,
                              debugLimit: TimeInterval?) -> RecoveryDecision {
        guard let record else { return .none }
        guard let currentBoot, record.bootSessionID == currentBoot,
              let currentLogin, record.loginSessionID == currentLogin else { return .discard }
        guard record.phase == .visiting else { return .finish }
        if let debugLimit, now.timeIntervalSince(record.startedAt) >= debugLimit { return .finish }
        if record.recoveries >= maxRecoveries { return .giveUp }
        return .recover
    }
}

public struct VisitRecordStore: Sendable {
    public let directory: URL
    public var fileURL: URL { directory.appendingPathComponent("visit.json") }

    public init(directory: URL) { self.directory = directory }

    public static var standard: VisitRecordStore {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return VisitRecordStore(directory: base.appendingPathComponent("Gus", isDirectory: true))
    }

    public func save(_ record: VisitRecord) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        try enc.encode(record).write(to: fileURL, options: .atomic)
    }

    public func load() -> VisitRecord? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(VisitRecord.self, from: data)
    }

    public func delete() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}

public enum BootSession {
    /// A new value every time the Mac starts up (public sysctl kern.bootsessionuuid).
    public static func current() -> String? {
        var size = 0
        guard sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.bootsessionuuid", &buf, &size, nil, 0) == 0 else { return nil }
        let bytes = buf.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        let s = String(decoding: bytes, as: UTF8.self)
        return s.isEmpty ? nil : s
    }
}

public enum LoginSession {
    /// A new value for every login (public Security framework call). Locking the screen doesn't change it.
    /// The boot session alone can't tell a logout from a crash.
    public static func current() -> UInt32? {
        var id = SecuritySessionId()
        var attributes = SessionAttributeBits()
        guard SessionGetInfo(callerSecuritySession, &id, &attributes) == errSessionSuccess, id != 0 else { return nil }
        return id
    }
}
