import Foundation
import Testing
import TrackerKit

/// The running clock after a load (02 §2.8): 02 §5.6's cases A to O, the
/// helpers, and every case of `js-store-pure-clock.json`, which ran
/// trackerStore.js's own `resolveClock`.
@Suite struct ClockResolutionTests {
    private static let me = "did:plc:me"
    private static let run = "at://did:plc:me/to.atpota.tracker.time/t1"
    private static let read = "at://did:plc:me/to.atpota.tracker.time/t2"
    private static let sp = "at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.time/s1"
    private static let timer = "to.atpota.tracker.timer"
    private static let london = JSCoreFixture.london

    private static func t(_ hm: String) -> String { "2026-10-18T\(hm):00.000Z" }

    private static func clock(_ tracker: String, _ hm: String, category: String? = nil) -> RunningClock {
        RunningClock(trackerUri: tracker, startedAt: t(hm), category: category)
    }

    /// `rec(t, s)`: a timer record `{ tracker, startedAt }`.
    private static func rec(_ tracker: String, _ hm: String, category: String? = nil) -> ClockResolution.Read {
        var value: JSONObject = ["tracker": .string(tracker), "startedAt": .string(t(hm))]
        if let category { value["category"] = .string(category) }
        return .found(RepoRecord(uri: "at://\(me)/\(timer)/self", rkey: "self", collection: timer, value: value))
    }

    private static func put(_ tracker: String, _ hm: String, queued: Bool) -> LoadJournal.LocalWrite {
        let ms = Int(JSDate.parse(t(hm), cal: london).map { $0.timeIntervalSince1970 * 1000 } ?? 0)
        return LoadJournal.LocalWrite(op: .put(did: me, collection: timer, rkey: "self", record: ["tracker": .string(tracker), "startedAt": .string(t(hm))],
                                               ts: ms, id: "p"), queued: queued)
    }

    private static func delete(at hm: String, queued: Bool) -> LoadJournal.LocalWrite {
        let ms = Int(JSDate.parse(t(hm), cal: london).map { $0.timeIntervalSince1970 * 1000 } ?? 0)
        return LoadJournal.LocalWrite(op: .delete(did: me, collection: timer, rkey: "self", ts: ms, id: "d"), queued: queued)
    }

    private static func resolve(_ current: RunningClock?, _ read: ClockResolution.Read, _ local: LoadJournal.LocalWrite? = nil,
                                epochMoved: Bool = false) -> ClockResolution.Result {
        ClockResolution.resolve(current: current, read: read, local: local, epochMoved: epochMoved, cal: london)
    }

    // MARK: 02 §5.6

    @Test func caseAToD() {
        #expect(Self.resolve(Self.clock(Self.run, "10:00"), Self.rec(Self.read, "09:00"), epochMoved: true)
            == ClockResolution.Result(running: Self.clock(Self.run, "10:00")))
        #expect(Self.resolve(Self.clock(Self.run, "10:00"), .failed) == ClockResolution.Result(running: Self.clock(Self.run, "10:00")))
        #expect(Self.resolve(nil, .absent) == ClockResolution.Result(running: nil, dropSingleton: false))
        let d = Self.resolve(nil, Self.rec(Self.read, "09:00", category: "Deep"))
        #expect(d == ClockResolution.Result(running: RunningClock(trackerUri: Self.read, startedAt: Self.t("09:00"), category: "Deep", note: nil),
                                            dropSingleton: false))
    }

    @Test func caseEToJ() {
        #expect(Self.resolve(nil, Self.rec(Self.read, "11:00"), Self.put(Self.run, "10:00", queued: true)).running == Self.clock(Self.run, "10:00"))
        #expect(Self.resolve(nil, Self.rec(Self.read, "11:00"), Self.delete(at: "10:30", queued: true)).running == nil)
        #expect(Self.resolve(nil, Self.rec(Self.read, "11:00"), Self.put(Self.run, "10:00", queued: false)).running == Self.clock(Self.read, "11:00"))
        #expect(Self.resolve(nil, Self.rec(Self.read, "09:00"), Self.put(Self.run, "10:00", queued: false)).running == Self.clock(Self.run, "10:00"))
        #expect(Self.resolve(nil, Self.rec(Self.read, "11:00"), Self.delete(at: "10:30", queued: false)).running == Self.clock(Self.read, "11:00"))
        #expect(Self.resolve(nil, Self.rec(Self.read, "10:00"), Self.delete(at: "10:30", queued: false)).running == nil)
        for result in [Self.resolve(nil, Self.rec(Self.read, "11:00"), Self.put(Self.run, "10:00", queued: true)),
                       Self.resolve(nil, Self.rec(Self.read, "10:00"), Self.delete(at: "10:30", queued: false))] {
            #expect(result.handoff == nil && result.dropSingleton == false)
        }
    }

    @Test func caseKToO() {
        #expect(Self.resolve(nil, Self.rec(Self.sp, "09:00")) == ClockResolution.Result(running: Self.clock(Self.sp, "09:00"), dropSingleton: true))
        #expect(Self.resolve(Self.clock(Self.sp, "10:00"), .absent) == ClockResolution.Result(running: Self.clock(Self.sp, "10:00"), dropSingleton: false))
        #expect(Self.resolve(Self.clock(Self.sp, "10:00"), Self.rec(Self.read, "11:00"))
            == ClockResolution.Result(running: Self.clock(Self.read, "11:00"),
                                      handoff: .init(running: Self.clock(Self.sp, "10:00"), endedAt: Self.t("11:00")), dropSingleton: false))
        #expect(Self.resolve(Self.clock(Self.sp, "10:00"), Self.rec(Self.read, "09:00"))
            == ClockResolution.Result(running: Self.clock(Self.sp, "10:00"),
                                      handoff: .init(running: Self.clock(Self.read, "09:00"), endedAt: Self.t("10:00")), dropSingleton: true))
        #expect(Self.resolve(Self.clock(Self.sp, "10:00"), Self.rec(Self.sp, "10:00"))
            == ClockResolution.Result(running: Self.clock(Self.sp, "10:00"), dropSingleton: true))
    }

    // MARK: The helpers

    @Test func clockFromReadsARecordThatNamesATracker() {
        #expect(ClockResolution.clockFrom(nil) == nil)
        #expect(ClockResolution.clockFrom(["startedAt": "x"]) == nil)
        #expect(ClockResolution.clockFrom(["tracker": "", "startedAt": "x"]) == nil)
        #expect(ClockResolution.clockFrom(["tracker": .string(Self.run), "startedAt": "x", "category": "", "note": "n"])
            == RunningClock(trackerUri: Self.run, startedAt: "x", category: nil, note: "n"))
        // No start is "", which no date parses.
        #expect(ClockResolution.clockFrom(["tracker": .string(Self.run)]) == RunningClock(trackerUri: Self.run, startedAt: ""))
    }

    @Test func sameClockIsTheTrackerAndTheStartByCodeUnit() {
        #expect(ClockResolution.sameClock(nil, nil))
        #expect(!ClockResolution.sameClock(Self.clock(Self.run, "10:00"), nil))
        #expect(ClockResolution.sameClock(Self.clock(Self.run, "10:00"), RunningClock(trackerUri: Self.run, startedAt: Self.t("10:00"), category: "Deep")))
        #expect(!ClockResolution.sameClock(RunningClock(trackerUri: Self.run, startedAt: "caf\u{E9}"), RunningClock(trackerUri: Self.run, startedAt: "cafe\u{301}")))
        #expect(ClockResolution.isLocalClock(Self.clock(Self.sp, "10:00")) && !ClockResolution.isLocalClock(Self.clock(Self.run, "10:00")))
        #expect(!ClockResolution.isLocalClock(nil))
    }

    @Test func aStartThatIsNoDateComparesNeitherWay() {
        // A device-local clock whose start is no date meets a PDS clock: the
        // `>=` is false, so the local one runs and the PDS one is handed off.
        let mine = RunningClock(trackerUri: Self.sp, startedAt: "not a date")
        let result = Self.resolve(mine, Self.rec(Self.read, "11:00"))
        #expect(result == ClockResolution.Result(running: mine, handoff: .init(running: Self.clock(Self.read, "11:00"), endedAt: "not a date"),
                                                 dropSingleton: true))
    }

    // MARK: js-store-pure-clock.json

    @Test func everyCaseOfTheJS() throws {
        let fixture = try JSStorePureFixture.load("js-store-pure-clock", as: JSStorePureFixture.Clock.self)
        var mismatches = Mismatches()
        for row in fixture.cases {
            let read: ClockResolution.Read
            switch row.read {
            case .string("failed"): read = .failed
            case .string("absent"): read = .absent
            default:
                read = .found(RepoRecord(uri: "at://\(Self.me)/\(Self.timer)/self", rkey: "self", cid: "ct", collection: Self.timer,
                                         value: try #require(row.read.objectValue)))
            }
            let got = ClockResolution.resolve(current: row.current, read: read, local: row.local?.write, epochMoved: row.epochMoved ?? false,
                                              cal: Self.london)
            let want = ClockResolution.Result(running: row.result.running?.clock,
                                              handoff: row.result.handoff.map { .init(running: $0.running.clock, endedAt: $0.endedAt) },
                                              dropSingleton: row.result.dropSingleton)
            mismatches.check(got, want, row.name)
        }
        #expect(fixture.cases.count > 300)
        mismatches.report("js-store-pure-clock")
    }
}
