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
    private func account(trackers: Int = 40, days: Int = 100, occurrences: Int = 4000) async {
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

    /// Every moment of the week together costs less than reading each stored
    /// occurrence once. Asked one moment after another, it was four times that.
    @Test func aWeekReadsNothingTwice() async {
        await account()
        #expect(store.checkinMoments(now: now, health: [:]).count > 7)
        let model = CheckinModel(cal: world.clock.cal), records = store.checkinRecords.map(OccurrenceRecord.init)
        // By turns, so that whatever slows one of them slows the other.
        let goes = (0 ..< 7).map { _ in
            (cpuSeconds { _ = store.checkinMoments(now: now, health: [:]) }, cpuSeconds { for record in records { _ = model.readOccurrence(record) } })
        }
        let week = goes.map(\.0).min() ?? 0, once = goes.map(\.1).min() ?? 0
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
        let goes = (0 ..< 7).map { _ in (afresh(), changed()) }
        let first = goes.map(\.0).min() ?? 0, next = goes.map(\.1).min() ?? 0
        #expect(next * 2 < first, "\(next * 1000) ms after a change, \(first * 1000) ms from nothing")
    }

    /// A day's answer changed where it stands: as many entries as before, and
    /// another file.
    @Test func anAnswerTurnedOver() async throws {
        await account(trackers: 12, days: 9, occurrences: 40)
        let tracker = try #require(store.trackers.first { $0.tracker.inputMethod == .toggle }), today = world.clock.cal.dayKey(now)
        world.log(tracker, 1, on: today)
        #expect(store.widgetSnapshot(now: now).doneToday.contains(tracker.uri))
        let i = try #require(store.entriesByTracker[tracker.uri]?.lastIndex { $0.value["date"]?.stringValue == today })
        store.entriesByTracker[tracker.uri]?[i].value["value"] = 0
        #expect(!store.widgetSnapshot(now: now).doneToday.contains(tracker.uri))
        store.entriesByTracker[tracker.uri]?[i].value["value"] = 1
        #expect(store.widgetSnapshot(now: now).doneToday.contains(tracker.uri))
    }

    /// What is remembered never shows: made again after any change, the file is
    /// the one made from nothing.
    @Test func whatIsRememberedNeverShows() async throws {
        await account(trackers: 12, days: 9, occurrences: 40)
        var random = Mulberry32(61), seen: Set<Data> = [], kinds: Set<Int> = []
        var when = now, gone: [RepoRecord] = []
        for step in 0 ..< 400 {
            let t = store.trackers.isEmpty ? nil : store.trackers[random.next(store.trackers.count)]
            // Most changes come one after another on the same day.
            if random.next(5) == 0 { when = now.addingTimeInterval(Double(random.next(14) * 43_200)) }
            let kind = random.next(20)
            kinds.insert(kind)
            switch (kind, t) {
            case (0, _) where !gone.isEmpty: store.trackers.append(gone.removeFirst())
            case (0, _): store.trackers.append(V.row("number", "n\(step)", ["name": .string("New \(step)"), "inputMethod": "rating"]))
            case (1, let t?):
                gone.append(t)
                store.trackers.removeAll { $0.uri == t.uri }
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
                // An edit leaves a row where it stands, whatever day it then is
                // of, and as many of them as there were.
                let today = world.clock.cal.dayKey(when), rows = store.entriesByTracker[t.uri] ?? []
                let shown = random.next(2) == 0 ? rows.firstIndex { $0.value["date"]?.stringValue == today } : nil
                if let i = shown ?? rows.indices.randomElement(using: &random) {
                    if random.next(2) == 0 {
                        store.entriesByTracker[t.uri]?[i].value["date"] = .string("2026-10-\(17 + random.next(4))")
                    } else {
                        store.entriesByTracker[t.uri]?[i].value["value"] = .int(random.next(4))
                    }
                }
            case (7, let t?): store.entriesByTracker = store.entriesByTracker.mapValues { $0.filter { _ in random.next(9) > 0 } }.filter { $0.key != t.uri }
            case (8, let t?): store.health.device.update(t.uri) { [on = random.next(2) == 0] in
                $0.syncHere = on
                $0.metric = "steps"
                $0.localLink = on ? ["metric": "steps", "direction": "read"] : nil
            }
            case (11 ... 15, let t?):
                // The day's answer, turned over where it stands.
                let today = world.clock.cal.dayKey(when)
                if let i = store.entriesByTracker[t.uri]?.firstIndex(where: { $0.value["date"]?.stringValue == today }) {
                    store.entriesByTracker[t.uri]?[i].value["value"] = .int(random.next(2))
                } else {
                    world.log(t, 1, on: today)
                }
            case (_, let t?): world.log(t, random.next(5), on: "2026-10-\(17 + random.next(4))")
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
        #expect(kinds.count == 20, "every kind of change was tried")
    }
}
