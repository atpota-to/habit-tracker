// What the widgets' file costs to make (docs/ios/port/00-conventions.md §3.17).
// The app makes it on the main actor a moment after every change of an account
// that may hold years, so it reads each record once, however many moments of
// the week it answers for, and a second time only what has changed.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct WidgetSnapshotCostTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }
    private var now: Date { world.clock.now() }

    /// A check-in of every kind over `trackers` trackers with `days` days of
    /// entries, and `occurrences` of the check-ins.
    private func account(trackers: Int = 40, days: Int = 100, occurrences: Int = 2000) async {
        await world.signInThenOffline()
        let model = CheckinModel(cal: world.clock.cal), today = world.clock.cal.dayKey(now)
        func day(_ ago: Int) -> String { model.addDays(today, Double(-ago)) ?? today }
        let list = (0 ..< trackers).map { i in
            V.row("number", "t\(i)", ["name": .string("Tracker \(i)"), "inputMethod": i % 3 == 0 ? "counter" : "toggle", "scale": 0])
        }
        store.trackers = list
        store.entriesByTracker = Dictionary(uniqueKeysWithValues: list.enumerated().map { i, t in
            (t.uri, (0 ..< days).reversed().map { ago in
                V.row("entry", "e\(i)x\(ago)", ["tracker": .string(t.uri), "date": .string(day(ago + i % 2)), "value": .int(1 + ago % 3),
                                                "createdAt": .string("\(day(ago + i % 2))T08:00:00.000Z")])
            })
        })
        let kinds: [(id: String, schedule: JSONObject)] = [
            ("anytime", ["kind": "anytime"]), ("morning", ["kind": "times", "count": 1]), ("thrice", ["kind": "times", "count": 3]),
            ("mood", ["kind": "random", "count": 3]), ("daily", ["kind": "count", "count": 2]), ("weekly", ["kind": "count", "count": 4, "period": "week"]),
        ]
        store.checkins = V.row("checkins", "self", ["checkins": .array(kinds.enumerated().map { k, c in
            ["id": .string(c.id), "schedule": .object(c.schedule), "trackers": .array((0 ..< 6).map { .string(list[(k * 6 + $0) % trackers].uri) })]
        })])
        store.device.setSettings("morning", times: ["07:30"])
        store.device.setSettings("thrice", times: ["09:00", "13:00", "21:30"])
        store.device.setSettings("mood", window: CheckinWindow(from: "10:00", to: "01:00"))
        store.checkinRecords = (0 ..< occurrences).reversed().map { k in
            let id = kinds[k % 6].id, date = day(k / 12 + 1), n = 1 + (k / 6) % 2
            return V.row("checkin", "\(id)-\(date)-\(n)", [
                "checkin": .string(id), "date": .string(date), "n": .int(n), "answered": .array((0 ..< 5).map { .string(list[$0].uri) }), "skipped": [],
                "startedAt": .string("\(date)T07:00:00.000Z"), "finishedAt": .string("\(date)T07:04:00.000Z"),
            ])
        }
    }

    /// The least of a few goes: what else the machine does only ever adds.
    private func least(_ goes: Int = 7, _ work: () -> Void) -> Double { (0 ..< goes).map { _ in cpuSeconds(work) }.min() ?? 0 }

    /// Every moment of the week together costs less than reading each stored
    /// occurrence once. Asked one moment after another, it was four times that.
    @Test func aWeekReadsNothingTwice() async {
        await account()
        #expect(store.checkinMoments(now: now, health: [:]).count > 7)
        let week = least { _ = store.checkinMoments(now: now, health: [:]) }
        let model = CheckinModel(cal: world.clock.cal), records = store.checkinRecords.map(OccurrenceRecord.init)
        let once = least { for record in records { _ = model.readOccurrence(record) } }
        #expect(week < once, "\(week * 1000) ms for the week, \(once * 1000) ms to read each record")
    }

    /// After one tracker is logged, the rest aren't read again.
    @Test func aChangeReadsWhatChanged() async throws {
        await account(trackers: 200, days: 60, occurrences: 60)
        let tracker = try #require(store.trackers.first)
        func changed() -> Double {
            world.log(tracker, 2)
            return cpuSeconds { _ = store.widgetSnapshot(now: now) }
        }
        func afresh() -> Double {
            store.glance.keep([])
            return cpuSeconds { _ = store.widgetSnapshot(now: now) }
        }
        _ = afresh()
        let next = (0 ..< 5).map { _ in changed() }.min() ?? 0, first = (0 ..< 5).map { _ in afresh() }.min() ?? 0
        #expect(next * 2 < first, "\(next * 1000) ms after a change, \(first * 1000) ms from nothing")
    }

    /// What is remembered never shows: made again after any change, the file is
    /// the one made from nothing.
    @Test func whatIsRememberedNeverShows() async throws {
        await account(trackers: 12, days: 9, occurrences: 40)
        var random = Mulberry32(61), seen: Set<Data> = []
        for step in 0 ..< 200 {
            let t = store.trackers.isEmpty ? nil : store.trackers[random.next(store.trackers.count)]
            let when = now.addingTimeInterval(Double(random.next(14) * 43_200))
            switch (random.next(11), t) {
            case (0, _): store.trackers.append(V.row("number", "n\(step)", ["name": .string("New \(step)"), "inputMethod": "rating"]))
            case (1, let t?): store.trackers.removeAll { $0.uri == t.uri }
            case (2, let t?): store.trackers = store.trackers.map { row in
                var row = row
                if row.uri == t.uri { row.value["name"] = random.next(2) == 0 ? "Mood" : .string("Renamed \(step)") }
                return row
            }
            case (3, let t?): store.trackers = store.trackers.map { row in
                var row = row
                if row.uri == t.uri { row.value["archivedAt"] = row.value["archivedAt"] == nil ? "2026-10-01T00:00:00.000Z" : nil }
                return row
            }
            case (4, let t?): store.entriesByTracker[t.uri] = nil
            case (5, let t?): if let i = store.entriesByTracker[t.uri]?.indices.randomElement(using: &random) { store.entriesByTracker[t.uri]?.remove(at: i) }
            case (6, let t?):
                // An edit leaves a row where it stands, whatever day it then is of.
                if let i = store.entriesByTracker[t.uri]?.indices.randomElement(using: &random) {
                    store.entriesByTracker[t.uri]?[i].value["date"] = .string("2026-10-\(17 + random.next(4))")
                }
            case (7, let t?): store.entriesByTracker = store.entriesByTracker.mapValues { $0.filter { _ in random.next(9) > 0 } }.filter { $0.key != t.uri }
            case (8, let t?): store.health.device.update(t.uri) { [on = random.next(2) == 0] in
                $0.syncHere = on
                $0.metric = "steps"
                $0.localLink = on ? ["metric": "steps", "direction": "read"] : nil
            }
            case (_, let t?): world.log(t, random.next(3), on: "2026-10-\(17 + random.next(4))")
            case (_, nil): break
            }
            let kept = store.widgetSnapshot(now: when)
            store.glance.keep([])
            #expect(kept == store.widgetSnapshot(now: when), "step \(step)")
            var said = kept
            said.writtenAt = ""
            try seen.insert(said.encoded())
        }
        #expect(seen.count > 150, "\(seen.count) different files")
    }
}

/// The generator the web's check scripts use.
private struct Mulberry32: RandomNumberGenerator {
    private var state: UInt32

    init(_ seed: UInt32) { state = seed }

    private mutating func word() -> UInt32 {
        state = state &+ 0x6D2B_79F5
        var t = (state ^ (state >> 15)) &* (1 | state)
        t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
        return t ^ (t >> 14)
    }

    mutating func next() -> UInt64 { UInt64(word()) << 32 | UInt64(word()) }
    mutating func next(_ below: Int) -> Int { Int(UInt64(word()) * UInt64(below) >> 32) }
}
