// What an intent says of a tracker's streak, and that everything a widget is
// told reads back as it was written (docs/ios/port/21-appintents-siri.md §3.5,
// §7.8; 00-conventions.md §3.17).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct IntentFacadeTests {
    typealias V = StoreVectors

    private func streak(_ goal: JSONObject, _ days: [(String, Int)], _ collection: String = "number") -> StreakReading {
        let t = V.row(collection, "a", ["name": "Read", "goal": .object(goal)])
        let entries = days.enumerated().map { i, day in
            V.row("entry", "e\(i)", ["tracker": .string(t.uri), "date": .string(day.0), "value": .int(day.1), "createdAt": .string("\(day.0)T12:00:00.000Z")])
        }
        return StreakReading(t, entries: entries, now: HomeBench.at("2026-10-18T20:20"), cal: V.london)
    }

    @Test func aStreak() {
        let run = [("2026-10-15", 1), ("2026-10-16", 1), ("2026-10-17", 1)]
        #expect(streak(["type": "streak"], run).words == "3 days", "today isn't lost yet")
        #expect(streak(["type": "streak"], run + [("2026-10-18", 1)]).words == "4 days")
        #expect(streak(["type": "streak"], [("2026-10-18", 1)]).words == "1 day")
        #expect(streak(["type": "streak"], [("2026-10-10", 1)]).words == nil)
        let weekly: JSONObject = ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 1]]
        #expect(streak(weekly, [("2026-10-06", 1), ("2026-10-14", 1)]) == StreakReading(count: 2, period: "week"))
        // A session a day, however long.
        #expect(streak(["type": "streak"], [("2026-10-17", 3600), ("2026-10-18", 60)], "time").count == 2)
        #expect(streak(["type": "reach", "targetValue": 5], run).words == nil && streak([:], run).count == 0)
    }

    @Test func everythingAWidgetIsToldReadsBack() throws {
        func same<T: Codable & Equatable>(_ value: T) throws -> Bool { try JSONDecoder().decode(T.self, from: JSONEncoder().encode(value)) == value }
        let tracker = TrackerSnapshot(id: V.uri("number", "a"), name: "Mood", substrate: .number, inputMethod: "rating", ratingRange: 1 ... 5,
                                      labelID: .plum, inSpace: true, isMood: true, figuresInApp: true)
        let clock = RunningClockSnapshot(trackerID: V.uri("time", "a"), trackerName: "Reading", category: "Novel", startedAt: HomeBench.at("2026-10-18T20:20"),
                                         labelID: .moss)
        #expect(try same(tracker) && same(clock) && same(StreakReading(count: 2)))
        #expect(try same(DayProgressSnapshot(done: 1, total: 2, remaining: [tracker])))
        #expect(try same(ClockChange(started: clock, stoppedPrevious: SessionSnapshot(trackerName: "Work", seconds: 60, category: nil), accountDID: V.me)))
        #expect(try same(ChallengeStandingSnapshot(challenge: ChallengeSnapshot(id: "c", name: "C", ruleLine: "Most km"), rank: 1, of: 2, figure: "3 km",
                                                   endsAt: HomeBench.at("2026-10-31T12:00"))))
    }
}
