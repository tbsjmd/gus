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

    @Test func endedVisitIsTidiedUp() {
        #expect(RecoveryDecision.decide(record: record(.ended), currentBoot: "boot-A", currentLogin: 100,
                                        now: start, debugLimit: nil) == .finish)
        #expect(RecoveryDecision.decide(record: record(.gaveUp), currentBoot: "boot-A", currentLogin: 100,
                                        now: start, debugLimit: nil) == .finish)
    }

    @Test func endedVisitFromAnotherLoginIsOnlyDiscarded() {
        // Those apps are gone, and their process IDs may belong to other apps now.
        #expect(RecoveryDecision.decide(record: record(.ended), currentBoot: "boot-A", currentLogin: 101,
                                        now: start, debugLimit: nil) == .discard)
    }

    @Test func debugLimitEndsAnOldVisit() {
        #expect(RecoveryDecision.decide(record: record(), currentBoot: "boot-A", currentLogin: 100,
                                        now: start.addingTimeInterval(120), debugLimit: 120) == .finish)
        #expect(RecoveryDecision.decide(record: record(), currentBoot: "boot-A", currentLogin: 100,
                                        now: start.addingTimeInterval(119), debugLimit: 120) == .recover)
    }

    @Test func repeatedCrashesStopRecovering() {
        var r = record()
        r.recoveries = RecoveryDecision.maxRecoveries - 1
        #expect(RecoveryDecision.decide(record: r, currentBoot: "boot-A", currentLogin: 100, now: start, debugLimit: nil) == .recover)
        r.recoveries = RecoveryDecision.maxRecoveries
        #expect(RecoveryDecision.decide(record: r, currentBoot: "boot-A", currentLogin: 100, now: start, debugLimit: nil) == .giveUp)
        // The debug limit still wins, so a test visit always ends the ordinary way.
        #expect(RecoveryDecision.decide(record: r, currentBoot: "boot-A", currentLogin: 100,
                                        now: start.addingTimeInterval(120), debugLimit: 120) == .finish)
    }

    @Test func theDisplaySleepsOnlyWhenGusDiedInAVisit() {
        #expect(RecoveryDecision.recover.sleepsDisplay)
        #expect(RecoveryDecision.giveUp.sleepsDisplay)
        #expect(!RecoveryDecision.none.sleepsDisplay)
        #expect(!RecoveryDecision.finish.sleepsDisplay)
        #expect(!RecoveryDecision.discard.sleepsDisplay)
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

    @Test func hiddenAppsSurviveASaveAndLoad() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("gus-\(UUID())")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = VisitRecordStore(directory: dir)
        var r = record()
        r.hiddenApps = [HiddenApp(pid: 7, bundleID: "a.mail"), HiddenApp(pid: 8, bundleID: nil)]
        try store.save(r)
        #expect(store.load()?.hiddenApps == r.hiddenApps)
    }

    @Test func onlySavedAppsThatAreStillTheSameAppComeBack() {
        let saved = [HiddenApp(pid: 7, bundleID: "a.mail"), HiddenApp(pid: 8, bundleID: "a.notes"),
                     HiddenApp(pid: 9, bundleID: "a.photos")]
        // Notes quit and its process ID was reused; Photos quit; the owner had Chat hidden before the visit.
        let running = [HiddenApp(pid: 7, bundleID: "a.mail"), HiddenApp(pid: 8, bundleID: "a.other"),
                       HiddenApp(pid: 10, bundleID: "a.chat")]
        #expect(HiddenApp.toRestore(saved, running: running) == [HiddenApp(pid: 7, bundleID: "a.mail")])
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
