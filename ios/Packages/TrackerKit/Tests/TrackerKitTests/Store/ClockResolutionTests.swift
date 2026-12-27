// The running clock after a load (docs/ios/port/02-store.md vectors §5.6).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ClockResolutionTests {
    typealias V = StoreVectors
    static let run = V.uri("time", "t1")
    static let read = V.uri("time", "t2")
    static let sp = V.uri(in: V.personal, "time", "s1")

    private func at(_ time: String) -> String { "2026-10-18T\(time):00.000Z" }

    private func clock(_ tracker: String, _ time: String, category: String? = nil) -> RunningClock {
        RunningClock(trackerUri: tracker, startedAt: at(time), category: category)
    }

    private func rec(_ tracker: String, _ time: String) -> ClockResolution.Read {
        .value(["tracker": .string(tracker), "startedAt": .string(at(time))])
    }

    private func put(_ tracker: String, _ time: String, queued: Bool) -> LocalWrite {
        let record: JSONObject = ["tracker": .string(tracker), "startedAt": .string(at(time))]
        return LocalWrite(op: V.op("p", "timer", "self", record, ts: 1), queued: queued)
    }

    private func delete(_ time: String, queued: Bool) throws -> LocalWrite {
        let ts = try #require(JSDate.parseMs(at(time), cal: V.london))
        return LocalWrite(op: V.delete("d", "timer", "self", ts: Int(ts)), queued: queued)
    }

    private func resolve(_ held: RunningClock? = nil, _ read: ClockResolution.Read, _ local: LocalWrite? = nil,
                         changedHere: Bool = false, logged: String? = nil) -> ClockResolution {
        ClockResolution.resolve(held: held, read: read, local: local, changedHere: changedHere, cal: V.london) { $0.startedAt == logged }
    }

    @Test func theHostsClock() {
        let mine = clock(Self.run, "10:00")
        #expect(resolve(mine, rec(Self.read, "09:00"), changedHere: true) == ClockResolution(running: mine), "A")
        #expect(resolve(mine, .failed) == ClockResolution(running: mine), "B")
        #expect(resolve(nil, .absent) == ClockResolution(running: nil), "C")
        #expect(resolve(mine, .absent) == ClockResolution(running: nil), "stopped on another device")
        let deep = resolve(nil, .value(["tracker": .string(Self.read), "startedAt": .string(at("09:00")), "category": "Deep"]))
        #expect(deep == ClockResolution(running: clock(Self.read, "09:00", category: "Deep")), "D")
    }

    @Test func thisDevicesWrite() throws {
        let host = rec(Self.read, "11:00")
        #expect(resolve(nil, host, put(Self.run, "10:00", queued: true)).running == clock(Self.run, "10:00"), "E")
        #expect(resolve(nil, host, try delete("10:30", queued: true)).running == nil, "F")
        #expect(resolve(nil, host, put(Self.run, "10:00", queued: false)).running == clock(Self.read, "11:00"), "G")
        #expect(resolve(nil, rec(Self.read, "09:00"), put(Self.run, "10:00", queued: false)).running
            == clock(Self.run, "10:00"), "H")
        #expect(resolve(nil, host, try delete("10:30", queued: false)).running == clock(Self.read, "11:00"), "I")
        #expect(resolve(nil, rec(Self.read, "10:00"), try delete("10:30", queued: false)).running == nil, "J")
        #expect(resolve(nil, .absent, put(Self.run, "10:00", queued: false)).running == clock(Self.run, "10:00"),
                "the read left before the put arrived")
        #expect(resolve(nil, rec(Self.run, "10:00"), put(Self.run, "10:00", queued: false)).running == clock(Self.run, "10:00"))
    }

    @Test func aClockInASpace() {
        let mine = clock(Self.sp, "10:00")
        #expect(resolve(nil, rec(Self.sp, "09:00"))
            == ClockResolution(running: clock(Self.sp, "09:00"), drop: clock(Self.sp, "09:00")), "K")
        #expect(resolve(mine, .absent) == ClockResolution(running: mine), "L")
        #expect(resolve(mine, rec(Self.read, "11:00"))
            == ClockResolution(running: clock(Self.read, "11:00"), handoff: .init(running: mine, endedAt: at("11:00"))), "M")
        #expect(resolve(mine, rec(Self.read, "09:00"))
            == ClockResolution(running: mine, handoff: .init(running: clock(Self.read, "09:00"), endedAt: at("10:00")),
                               drop: clock(Self.read, "09:00")), "N")
        #expect(resolve(mine, rec(Self.sp, "10:00")) == ClockResolution(running: mine, drop: mine), "O")
        #expect(resolve(mine, rec(Self.read, "10:00")).running == clock(Self.read, "10:00"), "a tie goes to the host's")
        #expect(resolve(mine, .failed).running == mine)
    }

    /// Its session is there, so it was stopped, whatever put it back.
    @Test func stoppedSince() {
        let mine = clock(Self.sp, "09:30"), theirs = clock(Self.run, "10:00"), host = rec(Self.run, "10:00")
        #expect(resolve(nil, host, logged: at("10:00")) == ClockResolution(running: nil, drop: theirs))
        #expect(resolve(theirs, host, put(Self.run, "10:00", queued: false), logged: at("10:00")) == ClockResolution(running: nil, drop: theirs))
        #expect(resolve(mine, host, logged: at("10:00")) == ClockResolution(running: mine, drop: theirs))
        #expect(resolve(nil, host, logged: at("09:00")) == ClockResolution(running: theirs))
    }

    /// A write of our own that names a space tracker isn't the host's leak.
    @Test func notALeak() {
        let ours = put(Self.sp, "10:00", queued: true)
        #expect(resolve(nil, .absent, ours) == ClockResolution(running: clock(Self.sp, "10:00")))
    }

    /// A start no calendar can read is later than nothing, as `NaN` is.
    @Test func badTimes() {
        let mine = clock(Self.sp, "10:00")
        let bad = ClockResolution.Read.value(["tracker": .string(Self.read), "startedAt": "soon"])
        let out = resolve(mine, bad)
        #expect(out.running == mine && out.handoff?.running.startedAt == "soon" && out.drop == out.handoff?.running)
        #expect(resolve(nil, bad, put(Self.run, "10:00", queued: false)).running == clock(Self.run, "10:00"))
    }

    @Test func pieces() {
        #expect(ClockResolution.clock(from: nil) == nil && ClockResolution.clock(from: [:]) == nil)
        #expect(ClockResolution.clock(from: ["tracker": ""]) == nil)
        #expect(ClockResolution.clock(from: ["tracker": "at://x", "category": "", "note": "n"])
            == RunningClock(trackerUri: "at://x", startedAt: "", note: "n"))
        #expect(ClockResolution.isLocal(clock(Self.sp, "10:00")) && !ClockResolution.isLocal(clock(Self.run, "10:00")))
        #expect(!ClockResolution.isLocal(nil))
        #expect(ClockResolution.same(nil, nil) && !ClockResolution.same(nil, clock(Self.run, "10:00")))
        #expect(ClockResolution.same(clock(Self.run, "10:00"), clock(Self.run, "10:00", category: "Deep")))
    }
}
