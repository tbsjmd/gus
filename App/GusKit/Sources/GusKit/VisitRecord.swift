import Darwin
import Foundation

/// Saved while a visit runs so a relaunched Gus knows to cover the screen again.
/// File: ~/Library/Application Support/Gus/visit.json, for example
/// {"startedAt":"2027-01-01T12:00:00Z","bootSessionID":"…","ownerPID":123,"phase":"visiting","recoveries":0}
public struct VisitRecord: Codable, Equatable, Sendable {
    public enum Phase: String, Codable, Sendable { case visiting, ended }

    public var startedAt: Date
    public var bootSessionID: String
    public var ownerPID: Int32
    public var phase: Phase
    /// How many times Gus has relaunched into this visit after dying.
    public var recoveries: Int

    public init(startedAt: Date, bootSessionID: String, ownerPID: Int32, phase: Phase, recoveries: Int = 0) {
        self.startedAt = startedAt
        self.bootSessionID = bootSessionID
        self.ownerPID = ownerPID
        self.phase = phase
        self.recoveries = recoveries
    }
}

public enum RecoveryDecision: Equatable, Sendable {
    case none
    case recover
    case discard

    /// Stops a crash loop: after this many relaunches the visit is given up.
    public static let maxRecoveries = 3

    /// A restart always ends a visit: a record from another boot is thrown away.
    public static func decide(record: VisitRecord?, currentBoot: String?, now: Date,
                              debugLimit: TimeInterval?) -> RecoveryDecision {
        guard let record else { return .none }
        guard record.phase == .visiting, let currentBoot, record.bootSessionID == currentBoot else { return .discard }
        if record.recoveries >= maxRecoveries { return .discard }
        if let debugLimit, now.timeIntervalSince(record.startedAt) >= debugLimit { return .discard }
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
