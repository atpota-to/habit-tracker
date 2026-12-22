// Kept, the two functions 04's Readings reads (docs/ios/port/
// 05-utils-trackers.md §2.16 and its "kept.js" vectors; check-tracker-models
// "project and kept", check-home's P9.2 group). The week's counts and the
// ledger's rows are tested with the rest of the file.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct KeptTests {
    typealias B = BenchFixtures

    static func pace(_ substrate: String, _ value: JSONObject, _ goal: JSONObject) -> Double? {
        Kept.paceFor(B.tracker(substrate, "t", value.merging(["goal": .object(goal)]) { $1 }))
    }

    @Test func aGoalsDailyBenchmark() throws {
        let week = try #require(Kept.paceFor(B.run))
        #expect(week == 20.0 / 7)
        #expect(Kept.paceFor(B.mood) == nil && Kept.paceFor(B.kitchen) == nil)
        #expect([B.water, B.coffee, B.sleep, B.floss].map(Kept.paceFor) == [8, 2, 9, 1])
    }

    /// A total or a count in all sets no day's benchmark (D-30).
    @Test func aTotalInAllSetsNoDay() {
        let km: JSONObject = ["inputMethod": "value", "unit": "km", "scale": 1]
        let sum = { (target: Int, more: JSONObject) -> JSONObject in
            (["type": "reach", "aggregation": "sum", "targetValue": .int(target)] as JSONObject).merging(more) { $1 }
        }
        let weekly: JSONObject = ["cadence": ["frequency": "weekly"]]
        #expect(Self.pace("number", km, sum(240, [:])) == nil)
        #expect(Self.pace("number", km, sum(240, ["deadline": "2026-12-31T12:00:00.000Z"])) == nil)
        #expect(Self.pace("number", ["inputMethod": "counter", "scale": 0], sum(3000, [:])) == nil)
        #expect(Self.pace("time", ["inputMethod": "clock"], sum(360_000, [:])) == nil)
        #expect(Self.pace("number", km, sum(140, ["period": "week"])) == 2)
        #expect(Self.pace("number", km, sum(140, weekly)) == 2)
        #expect(Self.pace("time", ["inputMethod": "clock"], sum(25200, ["period": "week"])) == 3600)
        #expect(Self.pace("number", km, sum(300, ["period": "month"])) == 1)
        #expect(Self.pace("number", km, sum(3650, ["period": "year"])) == 1)
        let count = { (target: Int, more: JSONObject) -> JSONObject in
            (["type": "reach", "basis": "count", "targetValue": .int(target)] as JSONObject).merging(more) { $1 }
        }
        #expect(Self.pace("list", ["inputMethod": "note"], count(30, ["deadline": "2026-12-31T12:00:00.000Z"])) == nil)
        #expect(Self.pace("list", ["inputMethod": "note"], count(7, weekly)) == 1)
        #expect(Self.pace("game", ["inputMethod": "scorecard"], count(50, [:])) == nil)
    }

    @Test func aProjectsLinkedStep() {
        let water = B.tracker("number", "w2", B.water.value)
        let entries = [water.uri: [B.e(water, 0, 9)]]
        let project = B.tracker("project", "p2", [
            "name": "Linked", "goal": ["type": "reach", "targetValue": 1],
            "milestones": [["id": "a", "title": "A", "order": 0, "done": true],
                           ["id": "b", "title": "B", "order": 1, "trackerUri": .string(water.uri)]],
        ])
        let heard = B.Heard()
        func kept(_ ctx: ProjectContext?) -> Bool? {
            Kept.keptOnDate(project, entries: [], date: B.day(0), now: B.now, cal: B.london, viewer: B.metric, ctx: ctx,
                            log: heard.sink)
        }
        #expect(kept(ProjectContext(trackers: [water], entriesByTracker: entries)) == true)
        #expect(heard.said.isEmpty)
        #expect(kept(nil) == false)
        #expect(heard.said.count == 1 && heard.said[0].hasPrefix("kept.keptOnDate:"))
        #expect(Kept.keptOnDate(water, entries: entries[water.uri]!, date: B.day(0), now: B.now, cal: B.london,
                                viewer: B.metric) == true)
    }

    /// The bench's days as Node 22 read them, oldest first (six days to
    /// today), `-` for no goal.
    @Test func theBenchsDays() {
        func days(_ t: TrackerRef) -> String {
            (-5...0).map { n in
                Kept.keptOnDate(t, entries: B.of(t), date: B.day(n), now: B.now, cal: B.london, viewer: B.metric, ctx: B.ctx)
                    .map { $0 ? "1" : "0" } ?? "-"
            }.joined()
        }
        let want: [(TrackerRef, String)] = [
            (B.run, "010100"), (B.water, "000110"), (B.floss, "000101"), (B.mood, "------"), (B.coffee, "111101"),
            (B.sleep, "000010"), (B.reading, "000011"), (B.garden, "------"), (B.kitchen, "------"),
        ]
        for (t, words) in want { #expect(days(t) == words) }
    }
}
