// The outcome's figures (docs/ios/port/25-health-opt-in.md §4.7).

import Foundation
import Testing
@testable import TrackerKit

struct HealthFirstFiguresTests {
    typealias V = StoreVectors
    private static let cal = HealthCase.cal
    private static let now = HealthCase.now

    private func figures(_ kind: String, _ record: JSONObject, _ entries: [(String, JSONObject)], _ system: UnitSystem = .metric) -> HealthFirstFigures {
        let tracker = V.row(kind, "t", ["name": "Water"].merging(record) { $1 })
        let rows = entries.enumerated().map { i, entry in
            V.row("entry", "e\(i)", ["date": .string(entry.0), "auto": true].merging(entry.1) { $1 })
        }
        return HealthFirstFigures(tracker, entries: rows, now: Self.now, cal: Self.cal, locale: Locale(identifier: "en_US"),
                                  viewer: UnitsViewer(system: system, did: V.me))
    }

    @Test func aMeasuredAmount() {
        let water: JSONObject = ["inputMethod": "value", "dimension": "volume", "unit": "ml", "scale": 1]
        let days: [(String, JSONObject)] = [("2026-10-20", ["value": 12500]), ("2026-10-18", ["value": 5000]), ("2026-10-13", ["value": 9000])]
        let metric = figures("number", water, days)
        #expect(metric.figure == "1,250 ml")
        #expect(metric.week?.values == [nil, nil, nil, nil, 500, nil, 1250] && metric.week?.letters == ["W", "T", "F", "S", "S", "M", "T"])
        #expect(metric.week?.label == "Last 7 days: Wed 14: none, Thu 15: none, Fri 16: none, Sat 17: none, Sun 18: 500 ml, Mon 19: none, Tue 20: 1,250 ml")
        #expect(figures("number", water, days, .imperial).figure == "42.3 fl oz")
    }

    @Test func sessionsAddUp() {
        let day: [(String, JSONObject)] = [("2026-10-20", ["value": 600]), ("2026-10-20", ["value": 900])]
        let both = figures("time", ["inputMethod": "clock"], day)
        #expect(both.figure == "25m" && both.week?.values.last == 1500)
    }

    /// No bar stands for a run, or for a word.
    @Test func whatHasNoBars() {
        let run: JSONObject = ["inputMethod": "form", "entryMode": "workout", "sport": "run", "fields": .array([
            ["key": "distance", "label": "Distance", "type": "number", "dimension": "distance", "unit": "m", "scale": 3],
            ["key": "moving", "label": "Moving time", "type": "duration", "unit": "s", "scale": 0],
        ])]
        let row: JSONObject = ["startedAt": "2026-10-19T07:00:00.000Z", "fields": .array([["key": "distance", "value": 10_200_000], ["key": "moving", "value": 3130]])]
        let runs = figures("dataset", run, [("2026-10-19", row)])
        #expect(runs.figure == "10.2 km · 52:10 · 5:07 /km" && runs.week == nil)
        let mood = figures("list", ["inputMethod": "choice"], [("2026-10-20", ["choice": "light"])])
        #expect(mood.figure == "light" && mood.week == nil)
    }

    @Test func nothingYet() {
        #expect(figures("number", ["inputMethod": "value"], []) == figures("number", ["inputMethod": "value"], [("2026-10-01", ["value": 1])]))
        let old = figures("number", ["inputMethod": "value"], [("2026-10-19", ["value": 3])])
        #expect(old.figure == nil && old.week != nil)
    }
}
