// What the Today widget lists (docs/ios/port/21-appintents-siri.md §10.1, §12):
// the whole account's, an area's, the day after, and which rows there is room
// for.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TodayGlanceTests {
    private static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    private let now = HomeBench.at("2026-10-18T20:20")

    private static func tracker(_ id: String, _ input: InputMethod = .toggle, _ substrate: Substrate = .number, connected: Bool = false) -> TrackerSnapshot {
        TrackerSnapshot(id: id, name: id, substrate: substrate, inputMethod: input.rawValue, isConnected: connected)
    }

    private func snapshot(_ trackers: [TrackerSnapshot], done: [String] = [], areas: [(String, [String])] = []) -> WidgetSnapshot {
        let left = trackers.filter { !$0.isConnected && $0.substrate != .project && !done.contains($0.id) }
        return WidgetSnapshot(did: "did:plc:me", writtenAt: "2026-10-18T19:00:00.000Z", day: "2026-10-18", isRead: true, trackers: trackers,
                              folders: areas.map { FolderSnapshot(id: $0.0, name: $0.0, memberIDs: $0.1, reading: "") }, doneToday: done,
                              today: DayProgressSnapshot(done: done.count, total: done.count + left.count, remaining: left))
    }

    private static let sample = [
        tracker("Run", .value), tracker("Teeth"), tracker("Water", .counter), tracker("Floss"), tracker("Posts", .value, connected: true),
        tracker("Stretch"), tracker("House", .value, .project), tracker("Read"), tracker("Vitamins"),
    ]

    @Test func everyTracker() {
        let glance = TodayGlance(snapshot(Self.sample, done: ["Teeth", "Water"]), now: now, cal: Self.cal)
        #expect(glance.area == nil && glance.done == 2 && glance.total == 7)
        // The yes or no ones, done or not, then what is left to open.
        #expect(glance.rows.map(\.id) == ["Teeth", "Floss", "Stretch", "Read", "Vitamins", "Run"])
        #expect(glance.rows.map(\.isDone) == [true, false, false, false, false, false])
        #expect(glance.rows.map(\.isHabit) == [true, true, true, true, true, false])
    }

    /// What is still to do first, in its own order.
    @Test func whatFits() {
        let glance = TodayGlance(snapshot(Self.sample, done: ["Teeth", "Water"]), now: now, cal: Self.cal)
        #expect(glance.rows(limit: 4).map(\.id) == ["Floss", "Stretch", "Read", "Vitamins"])
        #expect(glance.rows(limit: 5).map(\.id) == ["Teeth", "Floss", "Stretch", "Read", "Vitamins"])
        #expect(glance.rows(limit: 9) == glance.rows && glance.rows(limit: 0).isEmpty)
        let done = TodayGlance(snapshot(Self.sample, done: ["Teeth", "Floss", "Stretch", "Read"]), now: now, cal: Self.cal)
        #expect(done.rows(limit: 3).map(\.id) == ["Teeth", "Floss", "Vitamins"], "a done one is passed over last, and keeps its place")
    }

    /// Its members in its own order, counted alone.
    @Test func anArea() {
        let held = snapshot(Self.sample, done: ["Teeth", "Posts"], areas: [("Body", ["Stretch", "Posts", "Run", "gone", "Teeth", "House"]), ("Empty", ["gone"]),
                                                                          ("Plans", ["House"]), ("Feeds", ["Posts", "House"])])
        let body = TodayGlance(held, areas: ["Body"], now: now, cal: Self.cal)
        #expect(body.area?.name == "Body" && body.rows.map(\.id) == ["Stretch", "Teeth", "Run"])
        #expect(body.done == 2 && body.total == 4, "one that fills itself in counts once it has")
        for unknown in ["at://someone/else", "Empty", "Plans", "Feeds", nil] as [String?] {
            let every = TodayGlance(held, areas: [unknown], now: now, cal: Self.cal)
            #expect(every.area == nil && every.rows == TodayGlance(held, now: now, cal: Self.cal).rows)
            #expect(TodayGlance(held, areas: [unknown, "Body"], now: now, cal: Self.cal) == body, "then the Focus's")
        }
    }

    @Test func theDayAfter() {
        let held = snapshot(Self.sample, done: ["Teeth", "Posts"], areas: [("Body", ["Teeth", "Posts", "Run"])])
        let next = HomeBench.at("2026-10-19T00:00")
        let every = TodayGlance(held, now: next, cal: Self.cal), body = TodayGlance(held, areas: ["Body"], now: next, cal: Self.cal)
        #expect(every.done == 0 && every.total == 7 && every.rows.allSatisfy { !$0.isDone })
        #expect(body.done == 0 && body.total == 2 && body.rows.map(\.id) == ["Teeth", "Run"])
    }

    @Test func nobody() {
        let glance = TodayGlance(WidgetSnapshot(did: nil, writtenAt: "2026-10-18T19:00:00.000Z"), areas: ["Body"], now: now, cal: Self.cal)
        #expect(glance == TodayGlance(done: 0, total: 0, rows: []))
    }
}
