import Foundation
import Testing
@testable import GusKit

@Suite("Visit record and crash recovery")
struct VisitRecordTests {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    func record(_ phase: VisitRecord.Phase = .visiting, boot: String = "boot-A",
                login: UInt32 = 100) -> VisitRecord {
        VisitRecord(startedAt: start, bootSessionID: boot, loginSessionID: login, ownerPID: 42, phase: phase)
    }

    @Test func noRecordMeansNothingToDo() {
        #expect(RecoveryDecision.decide(record: nil, currentBoot: "boot-A", currentLogin: 100, now: start, debugLimit: nil) == .none)
    }

    @Test func liveVisitInTheSameBootIsRecovered() {
        #expect(RecoveryDecision.decide(record: record(), currentBoot: "boot-A", currentLogin: 100,
                                        now: start.addingTimeInterval(30), debugLimit: nil) == .recover)
    }

    @Test func restartDiscardsTheVisit() {
        // Rule 3: a restart always ends the visit.
        #expect(RecoveryDecision.decide(record: record(), currentBoot: "boot-B", currentLogin: 100,
                                        now: start.addingTimeInterval(30), debugLimit: nil) == .discard)
    }

    @Test func unknownBootDiscardsTheVisit() {
        #expect(RecoveryDecision.decide(record: record(), currentBoot: nil, currentLogin: 100,
                                        now: start.addingTimeInterval(30), debugLimit: nil) == .discard)
    }

    @Test func logoutDiscardsTheVisitEvenWithoutARestart() {
        #expect(RecoveryDecision.decide(record: record(), currentBoot: "boot-A", currentLogin: 101,
                                        now: start.addingTimeInterval(30), debugLimit: nil) == .discard)
    }

    @Test func unknownLoginDiscardsTheVisit() {
        #expect(RecoveryDecision.decide(record: record(), currentBoot: "boot-A", currentLogin: nil,
                                        now: start.addingTimeInterval(30), debugLimit: nil) == .discard)
    }

    @Test func loginSessionIsReadableAndStable() {
        let a = LoginSession.current()
        #expect(a != nil)
        #expect(LoginSession.current() == a)
    }

    @Test func recordFromAnOlderBuildIsNotRecovered() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gus-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = VisitRecordStore(directory: dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(#"{"startedAt":"2027-01-01T12:00:00Z","bootSessionID":"b","ownerPID":1,"phase":"visiting","recoveries":0}"#.utf8)
            .write(to: store.fileURL)
        #expect(store.load() == nil)
    }

    @Test func endedVisitIsDiscarded() {
        #expect(RecoveryDecision.decide(record: record(.ended), currentBoot: "boot-A", currentLogin: 100,
                                        now: start, debugLimit: nil) == .discard)
    }

    @Test func debugLimitDiscardsAnOldVisit() {
        #expect(RecoveryDecision.decide(record: record(), currentBoot: "boot-A", currentLogin: 100,
                                        now: start.addingTimeInterval(120), debugLimit: 120) == .discard)
        #expect(RecoveryDecision.decide(record: record(), currentBoot: "boot-A", currentLogin: 100,
                                        now: start.addingTimeInterval(119), debugLimit: 120) == .recover)
    }

    @Test func repeatedCrashesStopRecovering() {
        var r = record()
        r.recoveries = RecoveryDecision.maxRecoveries - 1
        #expect(RecoveryDecision.decide(record: r, currentBoot: "boot-A", currentLogin: 100, now: start, debugLimit: nil) == .recover)
        r.recoveries = RecoveryDecision.maxRecoveries
        #expect(RecoveryDecision.decide(record: r, currentBoot: "boot-A", currentLogin: 100, now: start, debugLimit: nil) == .discard)
    }

    @Test func maxRecoveriesIsThree() {
        #expect(RecoveryDecision.maxRecoveries == 3)
    }

    @Test func newRecordHasNoRecoveries() {
        #expect(record().recoveries == 0)
    }

    @Test func storeRoundTripsAndDeletes() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gus-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = VisitRecordStore(directory: dir)
        #expect(store.load() == nil)
        try store.save(record())
        #expect(store.load() == record())
        store.delete()
        #expect(store.load() == nil)
    }

    @Test func corruptFileLoadsAsNil() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gus-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = VisitRecordStore(directory: dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.fileURL)
        #expect(store.load() == nil)
    }

    @Test func bootSessionIsReadableAndStable() {
        let a = BootSession.current()
        #expect(a?.isEmpty == false)
        #expect(BootSession.current() == a)
    }
}
