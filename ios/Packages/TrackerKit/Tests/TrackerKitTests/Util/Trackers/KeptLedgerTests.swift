// The week kept (docs/ios/port/05-utils-trackers.md §2.16 and §5.17's
// "kept.js" vectors; check-tracker-models "project and kept", check-home's
// measured and workout weeks). `paceFor` and `keptOnDate` are `KeptTests`'.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct KeptLedgerTests {
    typealias B = BenchFixtures
    static let me = "did:plc:me"
    /// Sunday 18 October 2026: the ledger's artboard at 20:12, the measured
    /// table at 20:20.
    static let sunday = B.D(2026, 9, 18, 20, 12)
    static let evening = B.D(2026, 9, 18, 20, 20)

    static func window(_ now: Date) -> WeekWindow { Dates(cal: B.london, words: B.words).weekWindow(anchor: now, now: now) }

    static func week(_ t: TrackerRef, _ entries: [EntryRef], now: Date = sunday, system: UnitSystem = .metric,
                     ctx: ProjectContext? = nil, log: LogSink = .silent) -> String {
        Kept.weekSummary(t, entries: entries, window: window(now), now: now, cal: B.london, locale: B.en,
                         viewer: UnitsViewer(system: system, did: me), ctx: ctx, log: log)
    }

    static func rows(_ trackers: [TrackerRef], _ entries: [String: [EntryRef]], now: Date, system: UnitSystem = .metric,
                     ctx: ProjectContext? = nil) -> [LedgerRow] {
        Kept.ledgerRows(trackers, entriesByTracker: entries, window: window(now), now: now, cal: B.london, locale: B.en,
                        viewer: UnitsViewer(system: system, did: me), ctx: ctx)
    }

    static func days(_ trackers: [TrackerRef], _ entries: [String: [EntryRef]], now: Date) -> [LedgerDay] {
        Kept.ledgerDays(trackers, entriesByTracker: entries, window: window(now), now: now, cal: B.london, locale: B.en,
                        viewer: B.metric)
    }

    /// An entry on day `i` of the week of 12 October 2026.
    static func on(_ i: Int, _ value: JSONObject) -> EntryRef {
        let day = "2026-10-\(12 + i)"
        return RepoRecord(uri: "at://did:plc:me/to.atpota.tracker.entry/\(i)-\(value.count)", rkey: "\(i)",
                          collection: TrackerCollection.entry.nsid, value: (["date": .string(day)] as JSONObject).merging(value) { $1 })
    }
    static func on(_ values: [(Int, Int)]) -> [EntryRef] { values.map { on($0.0, ["value": .int($0.1)]) } }

    // MARK: The day's count

    @Test func aDayCountsTheGoalsMet() {
        let water = B.tracker("number", "w2", B.water.value)
        let entries = [water.uri: [B.e(water, 0, 9)]]
        let project = B.tracker("project", "p2", [
            "name": "Linked", "goal": ["type": "reach", "targetValue": 1],
            "milestones": [["id": "a", "title": "A", "order": 0, "done": true],
                           ["id": "b", "title": "B", "order": 1, "trackerUri": .string(water.uri)]],
        ])
        func kept(_ trackers: [TrackerRef]) -> KeptCount {
            Kept.keptOn(trackers, entriesByTracker: entries, date: B.day(0), now: B.now, cal: B.london, viewer: B.metric)
        }
        #expect(kept([project, water]) == KeptCount(kept: 2, total: 2))
        // An archived tracker, and one with no goal, are never asked.
        let archived = B.tracker("number", "a", water.value.merging(["archivedAt": "2026-09-01T00:00:00.000Z"]) { $1 })
        #expect(kept([water, archived, B.mood]) == KeptCount(kept: 1, total: 1))
        #expect(kept([]) == KeptCount(kept: 0, total: 0))
    }

    // MARK: The bench's week

    @Test func theLedgersDays() {
        let days = Self.days(B.trackers, B.entries, now: B.now)
        #expect(days.count == 7)
        #expect(days[6].future && days[6].text.isEmpty && days[6].total == 0)
        #expect(days[5].today && days[5].text.hasSuffix("so far"))
        #expect(days[0].text.contains(" of ") && days[0].label == "Mon 14" && days[0].key == "2026-09-14")
        #expect(Self.days([B.mood], B.entries, now: B.now).allSatisfy { $0.text.isEmpty })
    }

    @Test func theLedgersRows() throws {
        let rows = Self.rows(B.trackers, B.entries, now: B.now)
        #expect(rows.count == B.trackers.count && rows.allSatisfy { $0.cells.count == 7 })
        #expect(rows.map(\.id) == B.trackers.map(\.uri))
        func row(_ t: TrackerRef) throws -> LedgerRow { try #require(rows.first { $0.trackerUri == t.uri }) }

        let sunday = rows[0].cells[6]
        #expect(sunday.future && sunday.text.isEmpty && !sunday.blank && sunday.mark == .future && sunday.sr.isEmpty)
        #expect(sunday.aria == "Sun 20, Run: Not yet")

        let read = try row(B.reading).cells[5]
        #expect(read.text == "1h 31m" && read.figure == "1h 31m" && read.sr == ", so far")
        #expect(read.aria.hasSuffix("1h 31m, so far"))

        let run = try row(B.run).cells
        #expect(run[0].mark == .nothing && run[0].sr == "Nothing" && run[0].aria == "Mon 14, Run: Nothing")
        #expect(run[5].mark == .pending && run[5].blank && run[5].sr == "Still to come tonight")
        #expect(run[1].figure == "8.0" && run[1].text == "8.0 km" && run[1].sr.isEmpty)

        let floss = try row(B.floss).cells
        #expect(floss[3].mark == .done && floss[3].sr == "Done")
        #expect(floss[4].mark == .notDone && floss[4].sr == "Not done")
        let garden = try row(B.garden).cells[2]
        #expect(garden.mark == .note && garden.sr == "A note")
        let strength = try row(B.strength).cells[1]
        #expect(strength.mark == .done && strength.text == "Done, 2 rows")

        for cell in rows.flatMap(\.cells) {
            #expect(!cell.text.contains(":") && !cell.aria.contains("nothing"))
        }
    }

    /// The mark's stored name is the web's.
    @Test func theMarks() {
        #expect(LedgerMark.allCases.map(\.rawValue)
            == ["figure", "done", "not-done", "note", "pending", "nothing", "future"])
    }

    // MARK: This week

    static func daily(_ target: Int) -> JSONValue {
        ["type": "reach", "basis": "value", "aggregation": "sum", "targetValue": .int(target), "cadence": ["frequency": "daily"]]
    }
    static let water = B.tracker("number", "dd1water", ["name": "Water", "inputMethod": "counter", "scale": 0, "goal": daily(8)])
    static let stretch = B.tracker("number", "dd1stretch", [
        "name": "Stretch", "inputMethod": "toggle", "scale": 0,
        "goal": ["type": "streak", "cadence": ["frequency": "daily", "timesPerPeriod": 1]],
    ])
    static let mood = B.tracker("number", "dd1mood", ["name": "Mood", "inputMethod": "rating", "scale": 0, "rating": ["min": 1, "max": 5]])
    static let garden = B.tracker("list", "dd1garden", ["name": "Garden log", "inputMethod": "note"])
    static let weight = B.tracker("number", "dd1weight", ["name": "Weight", "inputMethod": "value", "unit": "kg", "scale": 1])
    static let reading = B.tracker("time", "dd1reading", ["name": "Reading", "inputMethod": "clock"])
    /// One step done, one linked to a goal that is met, one open.
    static let done = B.tracker("number", "dd1done", [
        "name": "Done", "inputMethod": "value", "scale": 0, "goal": ["type": "reach", "aggregation": "latest", "targetValue": 1],
    ])
    static let shed = B.tracker("project", "dd1shed", [
        "name": "Shed",
        "milestones": [["id": "a", "title": "A", "done": true], ["id": "b", "title": "B", "trackerUri": .string(done.uri)],
                       ["id": "c", "title": "C"]],
    ])

    /// The week the ledger's artboard draws.
    @Test func theArtboardsWeek() throws {
        let run = B.tracker("number", "dd1run", [
            "name": "Run", "inputMethod": "value", "unit": "km", "scale": 1,
            "goal": ["type": "reach", "aggregation": "sum", "targetValue": 200, "cadence": ["frequency": "weekly"]],
        ])
        let strength = B.tracker("dataset", "dd1strength", [
            "name": "Strength", "inputMethod": "form", "fields": [["key": "lift", "type": "text"]],
            "goal": ["type": "reach", "basis": "count", "aggregation": "sum", "targetValue": 3, "cadence": ["frequency": "weekly"]],
        ])
        let meditate = B.tracker("number", "dd1meditate", [
            "name": "Meditate", "inputMethod": "toggle", "scale": 0, "goal": ["type": "streak", "cadence": ["frequency": "daily"]],
        ])
        let darts = B.tracker("game", "dd1darts", ["name": "Darts", "inputMethod": "scorecard"])
        let entries: [String: [EntryRef]] = [
            Self.water.uri: Self.on([(0, 8), (1, 7), (2, 8), (3, 6), (4, 8), (5, 8), (6, 5)]),
            Self.stretch.uri: Self.on([(1, 1), (2, 1), (3, 1), (4, 1), (5, 1)]),
            Self.mood.uri: Self.on([(0, 3), (1, 4), (2, 2), (3, 3), (4, 4), (5, 4)]),
            run.uri: Self.on([(3, 80), (5, 61)]),
            strength.uri: [Self.on(0, ["fields": [["key": "lift", "text": "Squat"]]]),
                           Self.on(3, ["fields": [["key": "lift", "text": "Bench"]]])],
            Self.garden.uri: [Self.on(1, ["value": 1, "note": "Beds"]), Self.on(3, ["value": 1, "note": "Seeds"])],
            // Thirteen days in a row, newest first.
            meditate.uri: (0 ..< 13).map { n in
                RepoRecord(uri: "at://did:plc:me/e/m\(n)", rkey: "m\(n)", collection: TrackerCollection.entry.nsid,
                           value: ["date": .string(B.london.dayKey(B.london.addingDays(-n, to: Self.sunday))), "value": 1])
            },
            Self.weight.uri: Self.on([(0, 718), (1, 719), (2, 717), (3, 716), (4, 716), (5, 715), (6, 714)]),
            Self.reading.uri: Self.on([(0, 2400), (2, 3300), (3, 1800), (5, 4800), (6, 3960)]),
            darts.uri: [Self.on(2, ["result": "win"]), Self.on(4, ["result": "loss"]), Self.on(5, ["result": "draw"])],
            Self.done.uri: Self.on([(0, 1)]),
        ]
        let trackers = [Self.water, Self.stretch, Self.mood, run, strength, Self.garden, meditate, Self.weight, Self.reading,
                        darts, Self.shed]
        let rows = Self.rows(trackers, entries, now: Self.sunday,
                             ctx: ProjectContext(trackers: trackers + [Self.done], entriesByTracker: entries))
        #expect(rows.map { [$0.name, $0.week] } == [
            ["Water", "4 days at 8"], ["Stretch", "5-day streak"], ["Mood", "Average 3.3"], ["Run", "14.1 of 20 km"],
            ["Strength", "2 of 3"], ["Garden log", "2 notes"], ["Meditate", "13-day streak"], ["Weight", "\u{2212}0.4 kg"],
            ["Reading", "4h 31m"], ["Darts", "3 played · 1 won"], ["Shed", "2 of 3 steps"],
        ])
        let by = Dictionary(uniqueKeysWithValues: rows.map { ($0.name, $0.cells) })
        #expect(by["Reading"]?.map(\.figure).joined(separator: "|") == "40m||55m|30m||1h 20m|1h 06m")
        #expect(by["Water"]?[6].figure == "5" && by["Water"]?[6].sr == ", so far")
        #expect(by["Stretch"]?[0].sr == "Nothing" && by["Stretch"]?[6].sr == "Still to come tonight")
        #expect(by["Mood"]?[0].figure == "3" && by["Garden log"]?[1].sr == "A note" && by["Strength"]?[0].sr == "Done")

        let days = Self.days(trackers, entries, now: Self.sunday)
        #expect(days[6].text.hasSuffix("so far") && days[0].text.contains(" of "))
    }

    /// Without the trackers a linked step reads as not done, and says so.
    @Test func aProjectWithoutItsTrackers() {
        let heard = B.Heard()
        #expect(Self.week(Self.shed, [], log: heard.sink) == "1 of 3 steps")
        #expect(heard.said.count == 1)
        #expect(Self.week(B.tracker("project", "p", ["name": "Empty", "milestones": []]), []) == "")
    }

    @Test func theSmallerRules() {
        #expect(Self.week(Self.garden, []) == "No notes")
        #expect(Self.week(Self.weight, []) == "" && Self.week(Self.reading, []) == "")
        #expect(Self.week(Self.weight, Self.on([(2, 712)])) == "71.2 kg")
        #expect(Self.week(Self.weight, Self.on([(1, 712), (3, 712)])) == "No change")
        #expect(Self.week(Self.weight, Self.on([(1, 700), (3, 712)])) == "+1.2 kg")
        #expect(Self.week(Self.water, []) == "No days at 8")
        #expect(Self.week(Self.stretch, Self.on([(1, 1), (3, 1)])) == "2 of 7 days")
        let hours = B.tracker("time", "tw", [
            "name": "TW", "inputMethod": "clock",
            "goal": ["type": "reach", "aggregation": "sum", "targetValue": 10800, "cadence": ["frequency": "weekly"]],
        ])
        #expect(Self.week(hours, Self.on([(1, 3960), (2, 3600)])) == "2h 06m of 3h")
        let cups = B.tracker("number", "cups", ["name": "Cups", "inputMethod": "counter", "unit": "cups", "scale": 0])
        #expect(Self.week(cups, Self.on([(1, 2), (2, 3)])) == "5 cups")
        #expect(Self.week(B.coffee, Self.on([(1, 1), (2, 3)])) == "6 of 7 days")
        let rows = B.tracker("dataset", "dsn", ["name": "DS", "inputMethod": "form", "fields": []])
        #expect(Self.week(rows, [Self.on(1, [:]), Self.on(1, [:]), Self.on(3, [:])]) == "2 sessions")
    }

    // MARK: Measured weeks and a workout's

    @Test func aMeasuredWeek() throws {
        let grams = B.tracker("number", "wg", [
            "name": "Weight", "inputMethod": "value", "unit": "g", "scale": 1, "dimension": "mass",
        ])
        func weight(_ values: [(Int, Int)]) -> [String] {
            [.metric, .imperial].map { Self.week(grams, Self.on(values), now: Self.evening, system: $0) }
        }
        #expect(weight([(6, 712_000)]) == ["71.2 kg", "157.0 lb"])
        #expect(weight([(2, 712_000), (6, 708_000)]) == ["\u{2212}0.4 kg", "\u{2212}0.9 lb"])
        // 20 g prints as nothing in either unit.
        #expect(weight([(2, 712_000), (6, 712_200)]) == ["No change", "No change"])
        #expect(weight([(2, 700_000), (6, 712_000)]) == ["+1.2 kg", "+2.6 lb"])

        let metres: JSONObject = ["name": "Run", "inputMethod": "value", "unit": "m", "scale": 3, "dimension": "distance"]
        func run(_ goal: JSONObject?) -> TrackerRef {
            B.tracker("number", "rm", goal.map { g in metres.merging(["goal": .object(g)]) { $1 } } ?? metres)
        }
        let weekly = run(["type": "reach", "aggregation": "sum", "targetValue": 20_000_000, "cadence": ["frequency": "weekly"]])
        let two = Self.on([(3, 5_230_000), (5, 8_870_000)])
        func both(_ t: TrackerRef, _ e: [EntryRef]) -> [String] {
            [.metric, .imperial].map { Self.week(t, e, now: Self.evening, system: $0) }
        }
        #expect(both(weekly, two) == ["14.10 of 20 km", "8.76 of 12.43 mi"])
        #expect(both(run(nil), two) == ["+3.64 km", "+2.26 mi"])
        let latest = run(["type": "reach", "aggregation": "latest", "targetValue": 5_000_000, "cadence": ["frequency": "daily"]])
        let days = Self.on([(2, 4_000_000), (3, 5_230_000), (4, 5_000_000)])
        #expect(both(latest, days)[0] == "2 days at 5 km")
        let cell = try #require(Self.rows([latest], [latest.uri: days], now: Self.evening).first?.cells[2])
        #expect(cell.mark == .figure && cell.figure == "4.00" && cell.text == "4.00 km")
        let miles = try #require(Self.rows([latest], [latest.uri: days], now: Self.evening, system: .imperial).first?.cells[2])
        #expect(miles.figure == "2.49" && miles.text == "2.49 mi")
    }

    @Test func aWorkoutsWeek() throws {
        func workout(_ sport: String, _ goal: JSONObject? = nil) -> TrackerRef {
            var v: JSONObject = ["name": "Running", "inputMethod": "form", "entryMode": "workout", "sport": .string(sport), "fields": []]
            v["goal"] = goal.map(JSONValue.object)
            return B.tracker("dataset", sport, v)
        }
        let run = workout("run")
        let rows = [Self.on(1, [:]), Self.on(3, [:]), Self.on(3, ["note": "again"]), Self.on(5, [:])]
        let row = try #require(Self.rows([run], [run.uri: rows], now: Self.evening).first)
        #expect(row.cells.map(\.text) == ["", "Done", "", "Done, 2 runs", "", "Done", ""])
        #expect(row.week == "4 runs")
        #expect(Self.week(run, []) == "")
        #expect(Self.week(workout("ride"), [Self.on(2, [:])]) == "1 ride")
        let counted = workout("run", ["type": "reach", "basis": "count", "aggregation": "count", "targetValue": 3,
                                      "cadence": ["frequency": "weekly"]])
        #expect(Self.week(counted, Array(rows.prefix(3))) == "3 of 3")
    }
}
