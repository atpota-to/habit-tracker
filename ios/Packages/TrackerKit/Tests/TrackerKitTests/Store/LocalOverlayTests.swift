// Local writes laid over a load's records (docs/ios/port/02-store.md vectors
// §5.5; C-43).

import Foundation
import Testing
@testable import TrackerKit
// On Linux `timespec` belongs to this module, and member import visibility
// asks for it by name: without it this file builds or not by which others
// are compiled beside it.
#if os(Linux) && canImport(SwiftOverlayShims)
import SwiftOverlayShims
#endif

@Suite struct LocalOverlayTests {
    typealias V = StoreVectors
    static let t1 = V.uri("number", "t1")

    private func at(_ time: String) -> JSONValue { .string("2026-10-18T\(time):00.000Z") }

    private func writes(_ list: [(OutboxOp, Bool)]) -> LocalWrites {
        var out = LocalWrites()
        for (op, queued) in list { out[op.key] = LocalWrite(op: op, queued: queued) }
        return out
    }

    private func overlay(_ slices: RecordSlices, _ list: [(OutboxOp, Bool)]) -> RecordSlices {
        LocalOverlay.overlay(slices, with: writes(list), did: V.me)
    }

    @Test func aLoad() {
        var base = RecordSlices()
        base.trackers = [V.row("number", "t1", cid: "c1", ["name": "Run", "updatedAt": at("08:00")]),
                         V.row("list", "t2", cid: "c2")]
        base.entriesByTracker = [Self.t1: [V.row("entry", "old", ["date": "2026-10-17"])]]
        base.folders = [V.row("folder", "f1", uri: "f", ["name": "Remote newer", "updatedAt": at("12:00")])]
        base.preferences = V.row("preferences", "self", cid: "cp", uri: "p", ["theme": "dark", "updatedAt": at("06:00")])

        let light: JSONObject = ["theme": "light", "updatedAt": at("09:30")]
        let out = overlay(base, [
            (V.op("1", "number", "t1", ["name": "Run 2", "updatedAt": at("09:00")], ts: 1), true),
            (V.op("2", "entry", "e1", ["tracker": .string(Self.t1), "date": "2026-10-18", "value": 3], ts: 2), true),
            (V.delete("3", "entry", "old", ts: 3), true),
            (V.op("4", "folder", "f1", ["name": "Mine older", "updatedAt": at("10:00")], ts: 4), false),
            (V.op("5", "folder", "f2", ["name": "New folder", "updatedAt": at("10:00")], ts: 5), true),
            (V.op("6", "preferences", "self", light, ts: 6), true),
            (V.delete("7", "list", "t2", ts: 7), true),
        ])
        #expect(out.trackers.map { [$0.rkey, $0.tracker.name, $0.cid] } == [["t1", "Run 2", "c1"]])
        #expect(out.entriesByTracker.mapValues { $0.map { [$0.rkey, $0.uri, $0.cid] } }
            == [Self.t1: [["e1", "at://did:plc:me/app.ethogram.entry/e1", nil]]])
        #expect(out.folders.map { [$0.rkey, $0.folder.name, $0.uri] }
            == [["f2", "New folder", "at://did:plc:me/app.ethogram.folder/f2"], ["f1", "Remote newer", "f"]])
        #expect(out.preferences == V.row("preferences", "self", cid: "cp", light))
    }

    @Test func nothingLocal() {
        var base = RecordSlices()
        base.trackers = [V.row("number", "b", ["createdAt": "1"]), V.row("number", "a", ["createdAt": "2"])]
        #expect(overlay(base, []) == base, "not even sorted")
    }

    /// A list left empty has no key.
    @Test func theLastEntryDeleted() {
        var base = RecordSlices()
        base.entriesByTracker = [Self.t1: [V.row("entry", "e1")], "at://other": [V.row("entry", "e2")]]
        let out = overlay(base, [(V.delete("a", "entry", "e1"), true), (V.delete("b", "entry", "gone"), true)])
        #expect(Set(out.entriesByTracker.keys) == ["at://other"])
    }

    /// A space's record and the public one may share an rkey.
    @Test func aSpaceIsAnotherRepo() {
        var base = RecordSlices()
        base.trackers = [V.row("number", "t", ["name": "Public"]), V.row("number", "t", space: V.personal, ["name": "Private"])]
        let renamed = overlay(base, [(V.op("a", "number", "t", ["name": "Mine"], space: V.personal), true)])
        #expect(Set(renamed.trackers.compactMap(\.tracker.name)) == ["Public", "Mine"])
        #expect(renamed.trackers.first { $0.tracker.name == "Mine" }?.uri == V.uri(in: V.personal, "number", "t"))
        let gone = overlay(base, [(V.delete("a", "number", "t"), true)])
        #expect(gone.trackers.map(\.tracker.name) == ["Private"])

        let tracker = V.uri(in: V.personal, "number", "t")
        base.entriesByTracker = [tracker: [V.row("entry", "e", space: V.personal)], Self.t1: [V.row("entry", "e")]]
        let deleted = overlay(base, [(V.delete("a", "entry", "e", space: V.personal), true)])
        #expect(Set(deleted.entriesByTracker.keys) == [Self.t1])
    }

    /// The parts are lists like any other, in the personal space.
    @Test func parts() {
        var base = RecordSlices()
        base.entryParts = [V.row("entryPart", "r1", cid: "c", space: V.personal, ["fields": []])]
        let fields: JSONObject = ["fields": [["key": "hr", "value": 150]]]
        let out = overlay(base, [(V.op("a", "entryPart", "r1", fields, space: V.personal, ts: 1), true),
                                 (V.op("b", "folderPart", "f", ["members": []], space: V.personal, ts: 2), true)])
        #expect(out.entryParts == [V.row("entryPart", "r1", cid: "c", space: V.personal, fields)])
        #expect(out.folderParts.map(\.uri) == [V.uri(in: V.personal, "folderPart", "f")])
    }

    /// Only `self` in the public repo is the account's one record; the clock
    /// and comments are resolved elsewhere.
    @Test func ignored() {
        var base = RecordSlices()
        base.preferences = V.row("preferences", "self", ["theme": "dark"])
        let light: JSONObject = ["theme": "light"]
        let out = overlay(base, [
            (V.op("a", "preferences", "self", light, space: V.personal), true),
            (V.op("b", "preferences", "other", light), true),
            (V.op("c", "timer", "self", ["tracker": .string(Self.t1)]), true),
            (V.op("d", "comment", "c1", ["text": "hi"]), true),
            (V.op("e", "entry", "e1", ["value": 1]), true),
            (V.op("f", "nothing.known", "x"), true),
        ])
        #expect(out == base)
        #expect(overlay(base, [(V.delete("a", "preferences", "self"), true)]).preferences == nil)
    }

    /// What has left yields to a newer copy; what is queued never does.
    @Test func theHostsNewerCopy() {
        var base = RecordSlices()
        base.trackers = [V.row("number", "t", cid: "h", ["name": "Host", "updatedAt": at("12:00")])]
        base.profile = V.row("profile", "self", ["displayName": "Host", "updatedAt": at("12:00")])
        base.follows = [V.row("follow", "f", ["subject": "a"])]
        let mine = V.op("a", "number", "t", ["name": "Mine", "updatedAt": at("10:00")], ts: 1)
        let profile = V.op("b", "profile", "self", ["displayName": "Mine", "updatedAt": at("10:00")], ts: 2)
        let follow = V.op("c", "follow", "f", ["subject": "b"], ts: 3)
        let sent = overlay(base, [(mine, false), (profile, false), (follow, false)])
        #expect(sent.trackers == base.trackers && sent.profile == base.profile)
        #expect(sent.follows.map { $0.value["subject"] } == ["b"], "one with no updatedAt never yields")
        let queued = overlay(base, [(mine, true), (profile, true)])
        #expect(queued.trackers.map(\.tracker.name) == ["Mine"] && queued.trackers[0].cid == "h")
        #expect(queued.profile?.value["displayName"] == "Mine")
        #expect(overlay(base, [(V.delete("d", "number", "t"), false)]).trackers.isEmpty, "nor does a delete")
    }

    /// Trackers newest first, entries by their time, check-ins by occurrence;
    /// the rest in place.
    @Test func order() {
        var base = RecordSlices()
        base.trackers = [V.row("number", "b", ["createdAt": "2026-10-02"]), V.row("number", "a", ["createdAt": "2026-10-01"])]
        base.entriesByTracker = [Self.t1: [V.row("entry", "e1", ["date": "2026-10-01"]), V.row("entry", "e3", ["date": "2026-10-03"])]]
        base.checkinRecords = [V.row("checkin", "evening-2026-10-18-1", ["date": "2026-10-18", "checkin": "evening", "n": 1])]
        base.likes = [V.row("like", "l1"), V.row("like", "l2", cid: "c")]
        let out = overlay(base, [
            (V.op("1", "list", "c", ["createdAt": "2026-10-03"], ts: 1), true),
            (V.op("2", "entry", "e2", ["tracker": .string(Self.t1), "date": "2026-10-02"], ts: 2), true),
            (V.op("3", "checkin", "evening-2026-10-17-1", ["date": "2026-10-17", "checkin": "evening", "n": 1], ts: 3), true),
            (V.op("4", "like", "l2", ["subject": "x"], ts: 4), true),
            (V.op("5", "like", "l3", ts: 5), true),
        ])
        #expect(out.trackers.map(\.rkey) == ["c", "b", "a"])
        #expect(out.entriesByTracker[Self.t1]?.map(\.rkey) == ["e1", "e2", "e3"])
        #expect(out.checkinRecords.map(\.rkey) == ["evening-2026-10-17-1", "evening-2026-10-18-1"])
        #expect(out.likes.map(\.rkey) == ["l3", "l1", "l2"] && out.likes[2].cid == "c")
    }

    /// A put that stood back leaves the trackers as they were, a moved one (or
    /// a delete, even of none) sorts them.
    @Test func whatSortsTheTrackers() {
        var base = RecordSlices()
        base.trackers = [V.row("number", "a", ["updatedAt": at("08:00")]), V.row("number", "b", ["updatedAt": at("12:00")])]
        let older = V.op("1", "number", "b", ["updatedAt": at("10:00")])
        #expect(overlay(base, [(older, false)]).trackers == base.trackers)
        #expect(overlay(base, [(older, false), (V.delete("2", "number", "gone"), true)]).trackers.map(\.rkey) == ["b", "a"])
    }

    /// A record the host listed twice: a put or a delete takes both of an
    /// entry's, and the first of any other's.
    @Test func listedTwice() {
        var base = RecordSlices()
        let e = V.row("entry", "e", cid: "c", ["tracker": .string(Self.t1)])
        base.entriesByTracker = [Self.t1: [e, V.row("entry", "f"), e]]
        base.likes = [V.row("like", "l", cid: "1"), V.row("like", "l", cid: "2")]
        let gone = overlay(base, [(V.delete("a", "entry", "e"), true), (V.delete("b", "like", "l"), true)])
        #expect(gone.entriesByTracker[Self.t1]?.map(\.rkey) == ["f"] && gone.likes.map(\.cid) == ["2"])
        let put = overlay(base, [(V.op("a", "entry", "e", ["tracker": .string(Self.t1), "date": "2026"]), true)])
        #expect(put.entriesByTracker[Self.t1]?.map { [$0.rkey, $0.cid] } == [["f", nil], ["e", "c"]])
    }

    /// Two thousand ops queued offline (a tracker deleted with its entries, an
    /// import) over a few thousand rows: laying them walks each list once, not
    /// once an op. The time is this thread's own, however busy the machine.
    @Test func aLongQueue() {
        let form = V.uri("dataset", "ride")
        func entry(_ i: Int) -> JSONObject {
            ["tracker": .string(form), "date": .string("20\(10 + i / 400)-10-\(10 + i % 20)"), "createdAt": at("10:00")]
        }
        var base = RecordSlices()
        base.entriesByTracker = [form: (0 ..< 4000).map { V.row("entry", "e\($0)", entry($0)) }]
        base.entryParts = (0 ..< 4000).map { V.row("entryPart", "e\($0)", space: V.personal, ["fields": []]) }
        let list: [OutboxOp] = (0 ..< 1000).flatMap { i in
            [V.delete("d\(i)", "entry", "e\(i)", ts: i), V.delete("dp\(i)", "entryPart", "e\(i)", space: V.personal, ts: i),
             V.op("n\(i)", "entry", "n\(i)", entry(i), ts: i), V.op("np\(i)", "entryPart", "n\(i)", space: V.personal, ts: i)]
        }
        let start = threadSeconds()
        let out = LocalOverlay.overlay(base, with: LocalWrites(queued: list), did: V.me)
        #expect(threadSeconds() - start < 15)
        #expect(out.entriesByTracker[form]?.count == 4000 && out.entryParts.count == 4000)
        #expect(out.entryParts.first?.rkey == "n999" && out.entryParts.last?.rkey == "e3999")
    }

    /// The processor time this thread has used.
    private func threadSeconds() -> Double {
        var time = timespec()
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &time)
        return Double(time.tv_sec) + Double(time.tv_nsec) / 1e9
    }

    /// C-43: an offline launch draws the queue over what the snapshot had.
    @Test func overAPaintedSnapshot() {
        var painted = RecordSlices()
        painted.trackers = [V.row("number", "t1", ["name": "Run", "updatedAt": at("12:00")])]
        let out = LocalOverlay.overlay(painted, with: LocalWrites(queued: [
            V.op("a", "number", "t1", ["name": "Run 2", "updatedAt": at("11:00")], ts: 1),
        ]), did: V.me)
        #expect(out.trackers.map(\.tracker.name) == ["Run 2"])
    }

    /// Two ops of one millisecond go as the web's `Map` holds them.
    @Test func aTie() {
        let puts = [V.op("a", "folder", "a", ts: 1), V.op("b", "folder", "b", ts: 1), V.op("c", "folder", "c", ts: 0)]
        #expect(overlay(RecordSlices(), puts.map { ($0, true) }).folders.map(\.rkey) == ["b", "a", "c"])
    }
}
