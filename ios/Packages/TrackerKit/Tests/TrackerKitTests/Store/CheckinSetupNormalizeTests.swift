import Foundation
import Testing
@testable import TrackerKit

/// The check-in setup's normalisers (02 §2.18): 02 §5.9's computed vectors,
/// and every row of `js-store-device-setup.json`, which ran trackerStore.js's
/// own functions.
@Suite struct CheckinSetupNormalizeTests {
    private typealias N = CheckinSetupNormalize
    private static let london = JSCoreFixture.london
    private static let now = "2026-10-18T19:20:00.000Z"
    private static let me = "did:plc:me"
    private static let a = "at://did:plc:me/to.atpota.tracker.number/a"
    private static let list = "at://did:plc:me/to.atpota.tracker.list/l1"
    private static let spaceNumber = "at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.number/s1"
    private static let tid = "3ktidtidtidaa"

    private static func day(_ d: Int) -> JSONValue {
        .string(String(format: "2026-10-%02dT00:00:00.000Z", d))
    }

    private static func pause(_ start: Int, _ end: Int? = nil) -> JSONObject {
        var p: JSONObject = ["start": day(start)]
        if let end { p["end"] = day(end) }
        return p
    }

    private static func nowDate() throws -> Date {
        try JSStoreDeviceFixture.date(now)
    }

    // MARK: 02 §5.9 cleanPauses

    @Test func cleanPausesDropsTheBadAndSorts() {
        let input: JSONValue = [
            ["start": Self.day(10), "end": Self.day(12)], ["start": "bad"], ["start": Self.day(5)],
            ["start": Self.day(14), "end": Self.day(13)], ["start": Self.day(15), "end": Self.day(15)], .null,
        ]
        #expect(N.cleanPauses(input, cal: Self.london) == [Self.pause(5), Self.pause(10, 12)])
        #expect(N.cleanPauses("nope", cal: Self.london).isEmpty)
    }

    @Test func cleanPausesKeepsTheNewest64() throws {
        let start = try JSStoreDeviceFixture.date("2026-01-01T00:00:00.000Z")
        let list = (0..<70).map { JSONValue.object(["start": .string(ISOTime.string(start.addingTimeInterval(Double($0) * 86_400)))]) }
        let kept = N.cleanPauses(.array(list), cal: Self.london)
        #expect(kept.count == 64)
        #expect(kept.first?["start"] == "2026-01-07T00:00:00.000Z")
    }

    // MARK: 02 §5.9 endPausesAt

    @Test func endPausesAtEndsTheRunningOnes() throws {
        let pauses = [Self.pause(10), Self.pause(1, 30), Self.pause(1, 2), Self.pause(19)]
        let now: JSONValue = .string(Self.now)
        #expect(N.endPausesAt(pauses, at: try Self.nowDate(), cal: Self.london)
            == [["start": Self.day(1), "end": now], Self.pause(1, 2), ["start": Self.day(10), "end": now]])
    }

    // MARK: 02 §5.9 normalizeSchedule

    @Test func normalizeScheduleKeepsTheLexiconsShape() {
        let anytime: JSONObject = ["kind": "anytime"]
        #expect(N.normalizeSchedule(nil) == anytime)
        #expect(N.normalizeSchedule(.null) == anytime)
        #expect(N.normalizeSchedule([:]) == anytime)
        #expect(N.normalizeSchedule(["kind": "anytime", "count": 3]) == anytime)
        #expect(N.normalizeSchedule(["kind": "times", "count": "30", "days": [7, 1, 1, 9, "3", 0], "times": ["07:00"]])
            == ["kind": "times", "count": 24, "days": [1, 3, 7]])
        #expect(N.normalizeSchedule(["kind": "count", "count": 0, "period": "month"]) == ["kind": "count", "count": 1, "period": "day"])
        #expect(N.normalizeSchedule(["kind": "count", "count": 2.7, "period": "week"]) == ["kind": "count", "count": 2, "period": "week"])
        #expect(N.normalizeSchedule(["kind": "random", "count": "x", "days": [], "window": ["from": "10:00", "to": "20:00"]])
            == ["kind": "random", "count": 1])
        #expect(N.normalizeSchedule(["kind": "lunar", "phase": "full", "times": ["x"]]) == ["kind": "lunar", "phase": "full"])
        #expect(N.normalizeSchedule(["kind": "", "count": 5]) == anytime)
        #expect(N.normalizeSchedule(["kind": "times", "count": -4, "extra": "kept"]) == ["kind": "times", "extra": "kept", "count": 1])
    }

    // MARK: 02 §5.9 normalizeCheckin

    @Test func normalizeCheckinDropsTheDeviceAndEndsAnOpenPause() throws {
        let evening: JSONValue = [
            "id": "evening", "name": "  Evening  ", "trackers": [.string(Self.a)], "schedule": ["kind": "times", "count": 1, "times": ["20:30"]],
            "remind": true, "later": [], "paused": false, "pauses": [["start": Self.day(10)]], "futureField": 1,
        ]
        #expect(N.normalizeCheckin(evening, now: try Self.nowDate(), cal: Self.london) == [
            "id": "evening", "name": "Evening", "trackers": [.string(Self.a)], "schedule": ["kind": "times", "count": 1],
            "pauses": [["start": Self.day(10), "end": .string(Self.now)]], "futureField": 1,
        ])
    }

    @Test func normalizeCheckinKeepsAPausedOnesStretchOpen() throws {
        let paused: JSONValue = ["id": "m", "name": "M", "paused": true, "pauses": [["start": Self.day(10)]]]
        #expect(N.normalizeCheckin(paused, now: try Self.nowDate(), cal: Self.london) == [
            "id": "m", "name": "M", "paused": true, "pauses": [["start": Self.day(10)]], "trackers": [], "schedule": ["kind": "anytime"],
        ])
    }

    @Test func normalizeCheckinNeedsAnId() throws {
        #expect(N.normalizeCheckin(["id": "", "name": "x"], now: try Self.nowDate(), cal: Self.london) == nil)
        #expect(N.normalizeCheckin(nil, now: try Self.nowDate(), cal: Self.london) == nil)
        #expect(N.normalizeCheckin(["name": "x"], now: try Self.nowDate(), cal: Self.london) == nil)
        #expect(N.normalizeCheckin(["id": 5, "name": "x"], now: try Self.nowDate(), cal: Self.london) == nil)
    }

    @Test func aNameIsCutTo64CodePoints() throws {
        let name = String(repeating: "\u{1F600}", count: 70)
        let out = try #require(N.normalizeCheckin(["id": "e", "name": .string(name)], now: try Self.nowDate(), cal: Self.london))
        let kept = try #require(out["name"]?.stringValue)
        #expect(kept.unicodeScalars.count == 64 && kept.utf16.count == 128)
    }

    /// The store's `clampText` cuts code points, not graphemes: a family
    /// emoji of seven code points is cut inside, as the JS cuts it.
    @Test func clampTextCountsCodePoints() {
        #expect(N.clampText("  Evening  ", 64) == "Evening")
        #expect(N.clampText("\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}", 3) == "\u{1F468}\u{200D}\u{1F469}")
        #expect(N.clampText(nil as String?, 5) == "")
        #expect(N.clampText(.int(5), 5) == "5")
        #expect(N.clampText("abcdef", -2) == "abcd")
    }

    // MARK: 02 §5.9 cleanCheckinTrackers

    @Test func cleanCheckinTrackersKeepsPublicURIsOnce() {
        let input: JSONValue = [.string(Self.a), "x", 5, .string(Self.a), .string(Self.spaceNumber), .string(Self.list)]
        #expect(N.cleanCheckinTrackers(input) == [Self.a, Self.list])
        #expect(N.namesSpaceTracker(input))
        #expect(!N.namesSpaceTracker([.string(Self.a)]))
        #expect(StoreRefusal.checkinSpaceTracker.message == "Trackers in a private space can\u{2019}t be in a check-in.")
    }

    // MARK: 02 §5.9 newCheckinId

    @Test func newCheckinIdSlugsAndNumbers() {
        let checkins: [JSONObject] = ["morning", "evening", "evening-2"].map { ["id": .string($0), "name": .string($0)] }
        let occurrences = [RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.checkin/night-2026-10-17-1", rkey: "night-2026-10-17-1",
                                      collection: TrackerCollection.checkin.nsid, value: ["checkin": "night"])]
        let ids = JSStoreDeviceFixture.StubIDs(tidValue: Self.tid)
        func id(_ wanted: String?) -> String {
            N.newCheckinId(wanted, checkins: checkins, occurrences: occurrences, ids: ids)
        }
        #expect(id(nil) == Self.tid && id("") == Self.tid && id("---") == Self.tid)
        #expect(id("Morning") == "morning-2")
        #expect(id("evening") == "evening-3")
        #expect(id("Night") == "night-2")                   // an occurrence keeps it used
        #expect(id("  Lunch Break! ") == "lunch-break")
        #expect(id("Caf\u{E9} au lait") == "caf-au-lait")
        #expect(id(String(repeating: "A", count: 40)) == String(repeating: "a", count: 28))
        #expect(id("x--y__z") == "x-y-z")
        #expect(id("-lead") == "lead" && id("trail-") == "trail")
    }

    @Test func newCheckinIdFallsBackToATIDWhenEveryNumberIsTaken() {
        let checkins: [JSONObject] = (["a"] + (2..<1000).map { "a-\($0)" }).map { ["id": .string($0)] }
        let ids = JSStoreDeviceFixture.StubIDs(tidValue: Self.tid)
        #expect(N.newCheckinId("a", checkins: checkins, occurrences: [], ids: ids) == Self.tid)
        #expect(N.newCheckinId("b", checkins: checkins, occurrences: [], ids: ids) == "b")
    }

    // MARK: 02 §5.9 reorderBy

    @Test func reorderByPutsTheNamedFirstAndKeepsTheRest() {
        #expect(N.reorderBy(["a", "b", "c", "d"], ["c", "x", "a", "c"]) == ["c", "a", "b", "d"])
        let items: [JSONObject] = ["a", "b", "c", "d"].map { ["id": .string($0)] }
        #expect(N.reorderBy(items, ids: ["c", "x", "a", "c"]).map { $0["id"] } == ["c", "a", "b", "d"])
        #expect(N.reorderBy(items, ids: nil) == items)
    }

    // MARK: js-store-device-setup.json

    @Test func everySetupRowMatchesTheJS() throws {
        let f: JSStoreDeviceFixture.Setup = try JSStoreDeviceFixture.load("js-store-device-setup")
        #expect(f.refusedWords == StoreRefusal.checkinSpaceTracker.message)
        var checked = 0
        for row in f.clampText {
            #expect(N.clampText(row.value, row.max) == row.result, "clampText(\(String(describing: row.value)), \(row.max))")
            checked += 1
        }
        for row in f.cleanPauses {
            #expect(N.cleanPauses(row.list, cal: Self.london) == row.result, "cleanPauses(\(String(describing: row.list)))")
            checked += 1
        }
        for row in f.endPausesAt {
            #expect(N.endPausesAt(row.pauses, at: try JSStoreDeviceFixture.date(row.at), cal: Self.london) == row.result,
                    "endPausesAt(\(row.pauses), \(row.at))")
            checked += 1
        }
        for row in f.normalizeSchedule {
            #expect(N.normalizeSchedule(row.schedule) == row.result, "normalizeSchedule(\(String(describing: row.schedule)))")
            checked += 1
        }
        for row in f.normalizeCheckin {
            #expect(N.normalizeCheckin(row.checkin, now: try JSStoreDeviceFixture.date(row.now), cal: Self.london) == row.result,
                    "normalizeCheckin(\(String(describing: row.checkin)))")
            checked += 1
        }
        for row in f.cleanCheckinTrackers {
            #expect(N.cleanCheckinTrackers(row.list) == row.result, "cleanCheckinTrackers(\(String(describing: row.list)))")
            checked += 1
        }
        for row in f.refuseSpaceTrackers {
            #expect(N.namesSpaceTracker(row.list) == row.result, "refuseSpaceTrackers(\(String(describing: row.list)))")
            checked += 1
        }
        let ids = JSStoreDeviceFixture.StubIDs(tidValue: f.tid)
        for row in f.newCheckinId.rows {
            let state = f.newCheckinId.states[row.state]
            let checkins = state.checkins.map { JSONObject(dictionaryLiteral: ("id", $0)) }
            let occurrences = state.occurrences.enumerated().map { index, checkin in
                RepoRecord(uri: "at://\(Self.me)/to.atpota.tracker.checkin/o\(index)", rkey: "o\(index)",
                           collection: TrackerCollection.checkin.nsid, value: ["checkin": checkin])
            }
            #expect(N.newCheckinId(row.wanted, checkins: checkins, occurrences: occurrences, ids: ids) == row.result,
                    "newCheckinId(\(String(describing: row.wanted))) in state \(row.state)")
            checked += 1
        }
        for row in f.reorderCheckins {
            #expect(N.reorderBy(row.items, ids: row.keys) == row.result, "reorderBy(\(row.items), \(String(describing: row.keys)))")
            checked += 1
        }
        for row in f.reorderTrackers {
            #expect(N.reorderBy(row.items, row.keys) == row.result, "reorderBy(\(row.items), \(String(describing: row.keys)))")
            checked += 1
        }
        #expect(checked > 800)
    }
}
