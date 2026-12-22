// Readings: `src/utils/readings.js` (docs/ios/port/04-utils-core.md §2.11,
// §3.8, vectors §5.11; check-tracker-models "readings" and P8.1's measured
// rows). Europe/London, en_US, the bench's Saturday 19 September 2026, 14:32.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

/// `check-tracker-models.mjs`' fixture: every substrate, some entries each.
enum BenchFixtures {
    static let did = "did:plc:test"
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let en = Locale(identifier: "en_US")
    static let words = DateWords(locale: en, cal: london)
    static let metric = UnitsViewer(system: .metric, did: did)
    static let engine = GoalEngine(cal: london, viewer: metric)

    static func D(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date { london.make(y, m0, d, h, mi) }
    static let now = D(2026, 8, 19, 14, 32)

    /// `day(n)`: n days from NOW.
    static func day(_ n: Int) -> String { london.dayKey(london.addingDays(n, to: now)) }
    /// `at(n, h, m)`: that day at that time, as stored.
    static func at(_ n: Int, _ h: Int, _ m: Int = 0) -> String { ISOTime.string(D(2026, 8, 19 + n, h, m)) }

    static func tracker(_ substrate: String, _ rkey: String, _ value: JSONObject) -> TrackerRef {
        let base: JSONObject = ["$type": .string("to.atpota.tracker.\(substrate)"), "visibility": "public",
                                "createdAt": .string(at(-90, 9))]
        return TrackerRef(uri: "at://\(did)/to.atpota.tracker.\(substrate)/\(rkey)", rkey: rkey,
                          collection: "to.atpota.tracker.\(substrate)", value: base.merging(value) { $1 })
    }
    static func entry(_ t: TrackerRef, _ n: Int, _ value: JSONObject, rkey: String? = nil) -> EntryRef {
        let base: JSONObject = [
            "$type": "to.atpota.tracker.entry", "tracker": .string(t.uri),
            "trackerKind": .string(t.substrate?.rawValue ?? "number"), "visibility": "public",
            "createdAt": .string("\(day(n))T12:00:00.000Z"), "date": .string(day(n)),
        ]
        let key = rkey ?? "tid\(n)-\(value["createdAt"]?.stringValue ?? "")-\(value["choice"]?.stringValue ?? "")"
        return EntryRef(uri: "at://\(did)/to.atpota.tracker.entry/\(key)", rkey: key, collection: "to.atpota.tracker.entry",
                        value: base.merging(value) { $1 })
    }
    static func e(_ t: TrackerRef, _ n: Int, _ value: Int, _ h: Int = 12, _ m: Int = 0, _ extra: JSONObject = [:]) -> EntryRef {
        entry(t, n, extra.merging(["value": .int(value), "createdAt": .string(at(n, h, m))]) { $1 })
    }

    static let daily: JSONValue = ["frequency": "daily"]
    static let run = tracker("number", "run", [
        "name": "Run", "inputMethod": "value", "unit": "km", "scale": 1, "color": "brick",
        "presets": [["id": "p1", "label": "Easy", "value": 30, "op": "set"], ["id": "p2", "value": 50, "op": "add"]],
        "goal": ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 200,
                 "cadence": ["frequency": "weekly"]],
    ])
    static let water = tracker("number", "water", [
        "name": "Water", "inputMethod": "counter", "unit": "gl", "scale": 0, "color": "mustard",
        "goal": ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 8,
                 "cadence": daily],
    ])
    static let floss = tracker("number", "floss", [
        "name": "Floss", "inputMethod": "toggle", "scale": 0, "color": "moss",
        "goal": ["type": "streak", "basis": "count", "cadence": ["frequency": "daily", "timesPerPeriod": 1]],
    ])
    static let mood = tracker("number", "mood", [
        "name": "Mood", "inputMethod": "rating", "scale": 0,
        "rating": ["min": 1, "max": 5, "labels": ["low", "flat", "okay", "good", "high"]],
    ])
    static let weight = tracker("number", "weight", [
        "name": "Weight", "inputMethod": "value", "unit": "kg", "scale": 1, "entry": ["min": 400, "max": 1200, "step": 1],
    ])
    static let coffee = tracker("number", "coffee", [
        "name": "Coffee", "inputMethod": "counter", "scale": 0,
        "goal": ["type": "limit", "targetValue": 2, "direction": "decrease", "cadence": daily],
    ])
    static let sleep = tracker("number", "sleep", [
        "name": "Sleep", "inputMethod": "value", "unit": "h", "scale": 1, "goal": ["type": "range", "min": 70, "max": 90],
    ])
    static let posts = tracker("number", "posts", [
        "name": "Posts", "inputMethod": "counter", "scale": 0,
        "connection": ["collection": "app.bsky.feed.post", "metric": "count", "connectedAt": .string(at(-30, 9))],
    ])
    static let reading = tracker("time", "reading", [
        "name": "Reading", "inputMethod": "clock", "categories": ["Fiction", "Papers", "With kid"], "color": "slate",
        "goal": ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 1800,
                 "cadence": daily],
    ])
    static let garden = tracker("list", "garden", [
        "name": "Garden", "inputMethod": "note", "color": "moss", "description": "Beds and the greenhouse",
    ])
    static let meals = tracker("list", "meals", [
        "name": "Meals", "inputMethod": "choice", "vocabulary": ["Pasta", "Curry", "Soup", "Salad", "Stew"],
    ])
    static let strength = tracker("dataset", "strength", [
        "name": "Strength", "inputMethod": "form", "color": "plum",
        "fields": [
            ["key": "lift", "label": "Lift", "type": "text"],
            ["key": "reps", "label": "Reps", "type": "number", "scale": 0],
            ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 1, "required": true],
        ],
        "rollups": [["key": "volume", "label": "Volume", "expr": "reps * weight"]],
    ])
    static let darts = tracker("game", "darts", [
        "name": "Darts", "inputMethod": "scorecard", "format": "versus",
        "roundFields": [["key": "score", "label": "Score", "type": "number", "scale": 0]],
        "scoring": ["key": "score", "aggregation": "sum", "direction": "high"], "resultMode": "manual",
    ])
    static let kitchen = tracker("project", "kitchen", [
        "name": "Kitchen", "color": "kraft", "startDate": .string(at(-100, 9)), "targetDate": .string(at(40, 9)),
        "milestones": [
            ["id": "m1", "title": "Demo", "order": 0, "done": true, "doneAt": .string(at(-40, 11))],
            ["id": "m2", "title": "Worktop", "order": 1, "done": true, "doneAt": .string(at(-3, 15))],
            ["id": "m3", "title": "Splashback", "order": 2, "dueDate": .string(at(9, 9))],
            ["id": "m4", "title": "Paint", "order": 3, "dueDate": .string(at(20, 9)), "trackerUri": .string(water.uri)],
        ],
    ])
    static let old = tracker("number", "old", [
        "name": "Old", "inputMethod": "value", "scale": 0, "archivedAt": .string(at(-30, 9)),
    ])
    static let older = tracker("number", "older", [
        "name": "Older", "inputMethod": "value", "scale": 0, "archivedAt": .string(at(-60, 9)),
    ])
    static let trackers = [run, water, floss, mood, weight, coffee, sleep, posts, reading, garden, meals, strength,
                           darts, kitchen, old, older]

    static func set(_ lift: String, _ reps: Int, _ weight: Int?) -> JSONObject {
        var fields: [JSONValue] = [["key": "lift", "text": .string(lift)], ["key": "reps", "value": .int(reps)]]
        if let weight { fields.append(["key": "weight", "value": .int(weight)]) }
        return ["fields": .array(fields)]
    }
    static func round(_ i: Int, _ mine: Int, _ theirs: Int) -> JSONValue {
        ["index": .int(i), "fields": [["key": "score", "value": .int(mine)]],
         "oppFields": [["key": "score", "value": .int(theirs)]]]
    }
    static func match(_ n: Int, _ over: JSONObject, end: String?, rkey: String? = nil) -> EntryRef {
        var v: JSONObject = ["createdAt": .string(at(n, end == nil ? 13 : 20)), "startedAt": .string(at(n, end == nil ? 13 : 20))]
        if let end { v["endedAt"] = .string(end) }
        return entry(darts, n, v.merging(over) { $1 }, rkey: rkey)
    }

    static let entries: [String: [EntryRef]] = [
        run.uri: [
            e(run, -200, 52, 7, 10, ["backfill": true, "auto": true]), e(run, -9, 75, 7), e(run, -4, 80, 7, 20),
            e(run, -2, 61, 7, 31),
        ],
        water.uri: [e(water, -2, 8, 21), e(water, -1, 8, 21), e(water, 0, 3, 7, 5)],
        floss.uri: [e(floss, -2, 1, 22), e(floss, -1, 0, 22), e(floss, 0, 1, 8)],
        mood.uri: [e(mood, -1, 3, 19, 40), e(mood, 0, 4, 9, 40)],
        weight.uri: [e(weight, -3, 712, 7)],
        coffee.uri: [e(coffee, -1, 3, 15), e(coffee, 0, 1, 8)],
        sleep.uri: [e(sleep, -1, 75, 7), e(sleep, 0, 62, 7)],
        posts.uri: [entry(posts, 0, ["value": 4, "auto": true])],
        reading.uri: [
            entry(reading, -1, ["value": 2100, "choice": "Papers", "startedAt": .string(at(-1, 12, 10)),
                                "endedAt": .string(at(-1, 12, 45))]),
            entry(reading, 0, ["value": 1500, "choice": "Fiction", "startedAt": .string(at(0, 7, 20)),
                               "endedAt": .string(at(0, 7, 45))]),
            entry(reading, 0, ["value": 3960, "startedAt": .string(at(0, 9)), "endedAt": .string(at(0, 10, 6))]),
        ],
        garden.uri: [
            e(garden, -3, 1, 16, 10, ["note": "Mulched the beds"]),
            e(garden, -1, 1, 18, 40, ["note": "Staked tomatoes along the south fence before the rain"]),
        ],
        meals.uri: [
            entry(meals, -2, ["value": 1, "choice": "Curry"]), entry(meals, -1, ["value": 1, "choice": "Curry"]),
            entry(meals, 0, ["value": 1, "choice": "Soup"]),
        ],
        strength.uri: [
            entry(strength, -11, set("Squat", 5, 750), rkey: "s1"), entry(strength, -4, set("Squat", 5, 800), rkey: "s2"),
            entry(strength, -4, set("Press", 5, 450), rkey: "s3"), entry(strength, -2, set("Bench", 5, 700), rkey: "s4"),
            entry(strength, -2, set("Chin-up", 8, nil), rkey: "s5"),
        ],
        darts.uri: [
            match(-2, ["result": "win", "opponent": "Sam", "value": 301, "rounds": [round(0, 140, 100), round(1, 161, 120)]],
                  end: at(-2, 21)),
            match(-1, ["result": "loss", "opponent": "Sam", "rounds": [round(0, 90, 130)]], end: at(-1, 21)),
            match(0, ["opponent": "Ana", "rounds": [round(0, 121, 98)]], end: nil, rkey: "live1"),
        ],
    ]
    static func of(_ t: TrackerRef) -> [EntryRef] { entries[t.uri] ?? [] }
    static let ctx = ProjectContext(trackers: trackers, entriesByTracker: entries)

    /// A sink that keeps what it hears.
    final class Heard: Sendable {
        private let lines = Mutex<[String]>([])
        var sink: LogSink { LogSink { [self] _, m in lines.withLock { $0.append(m) } } }
        var said: [String] { lines.withLock { $0 } }
    }
}

@Suite struct ReadingsTests {
    typealias B = BenchFixtures
    static let now = B.now
    static let r = Readings(cal: B.london, locale: B.en, words: B.words, viewer: B.metric)

    static func reads(_ t: TrackerRef, _ entries: [EntryRef]? = nil) -> String {
        r.trackerReading(t, entries: entries ?? B.of(t), now: now, ctx: B.ctx)
    }

    // MARK: A tracker's reading

    @Test func everyTrackersReading() {
        let want: [(TrackerRef, String)] = [
            (B.reading, "2h 06m this week"), (B.garden, "2 notes this week"), (B.strength, "2 sessions this week"),
            (B.darts, "3 played · 1 won"), (B.water, "3 of 8 today"), (B.floss, "1 of 1 done today"),
            (B.mood, "good · 4"), (B.posts, "4 today · auto"), (B.weight, "71.2 kg this week"), (B.sleep, "6.2 h today"),
            // Node 22, the bench's others.
            (B.run, "26.8 of 20 km"), (B.coffee, "1 of 2 today"), (B.meals, "3 notes this week"), (B.old, "0 this week"),
        ]
        for (t, words) in want { #expect(Self.reads(t) == words) }
    }

    /// Water has 3 of its 8 glasses today, but its goal has no scope: its sum
    /// over all time is 19, so the linked step is done.
    @Test func aProjectCountsItsLinkedSteps() {
        #expect(B.engine.deriveGoalStatus(B.water, entries: B.of(B.water), now: Self.now).met == true)
        #expect(Self.reads(B.kitchen) == "3 of 4 steps")
        for n in -5...0 {
            #expect(Self.r.runningTotal(B.kitchen, entries: [], date: B.day(n), now: Self.now, ctx: B.ctx)
                == RunningTotal(text: "3 of 4 steps", cadence: "day"))
        }
        let linked = B.tracker("project", "all-linked", [
            "name": "All linked", "milestones": [["id": "a", "title": "A", "trackerUri": .string(B.water.uri)]],
        ])
        #expect(Self.r.soloFigure(linked, entries: [], now: Self.now, ctx: B.ctx)?.fig == "1 of 1")
    }

    @Test func withoutItsTrackersAProjectWarnsOncePerReader() {
        let heard = B.Heard()
        let r = Readings(cal: B.london, locale: B.en, words: B.words, viewer: B.metric, log: heard.sink)
        #expect(r.trackerReading(B.kitchen, entries: [], now: Self.now) == "2 of 4 steps")
        #expect(r.runningTotal(B.kitchen, entries: [], date: B.day(0), now: Self.now).text == "2 of 4 steps")
        #expect(r.soloFigure(B.kitchen, entries: [], now: Self.now)?.fig == "2 of 4")
        let starts = ["readings.trackerReading", "readings.runningTotal", "readings.soloFigure"]
        #expect(heard.said.count == 3)
        for (line, start) in zip(heard.said, starts) { #expect(line.hasPrefix(start)) }
    }

    @Test func nothingToday() {
        #expect(Self.reads(B.mood, []) == "Not rated today")
        #expect(Self.reads(B.old, []) == "0 this week")
        #expect(Self.reads(B.floss, []) == "0 of 1 done today")
        let open = B.tracker("number", "floss-open", ["name": "Floss open", "inputMethod": "toggle", "scale": 0])
        #expect(Self.reads(open, []) == "Not done yet today")
        #expect(Self.reads(open, [B.e(open, 0, 0)]) == "0 of 1 done today")
        #expect(Self.reads(open, [B.e(open, 0, 1)]) == "1 of 1 done today")
        #expect(Self.reads(open, B.of(B.floss)) == "1 of 1 done today")
        let connected = B.tracker("number", "floss-open", [
            "name": "Floss open", "inputMethod": "toggle", "scale": 0, "connection": ["collection": "app.bsky.feed.post"],
        ])
        #expect(Self.reads(connected, []) == "Not done yet today · auto")
    }

    @Test func aWeeklyStreaksReading() {
        let gym = B.tracker("number", "gym", [
            "name": "Gym", "inputMethod": "toggle",
            "goal": ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]],
        ])
        #expect(Self.reads(gym, []) == "0 of 3 done this week")
        #expect(Self.reads(gym, [B.e(gym, 0, 1)]) == "1 of 3 done this week")
        #expect(Self.reads(gym, (-3...0).map { B.e(gym, $0, 1) }) == "4 done this week")
        #expect(Self.reads(gym, [B.e(gym, -1, 0)]) == "0 of 3 done this week")
    }

    @Test func noEmDashAndNoLogbookWords() {
        for t in B.trackers {
            let texts = [Self.reads(t)] + (-5...0).map {
                Self.r.runningTotal(t, entries: B.of(t), date: B.day($0), now: Self.now, ctx: B.ctx).text
            }
            for s in texts {
                #expect(!s.contains("\u{2014}"))
                #expect(!s.split(separator: " ").contains { $0 == "wk" || $0 == "sess" })
            }
        }
    }

    // MARK: A period's running figure

    @Test func runningTotals() {
        func total(_ t: TrackerRef, _ n: Int) -> RunningTotal {
            Self.r.runningTotal(t, entries: B.of(t), date: B.day(n), now: Self.now)
        }
        #expect(total(B.water, 0) == RunningTotal(text: "3 of 8 today", cadence: "day"))
        #expect(total(B.water, -2).text == "8 of 8 that day")
        #expect(total(B.run, -2).text == "14.1 of 20 this week")
        #expect(total(B.run, -9).text == "7.5 of 20 that week")
        #expect(total(B.run, 0).cadence == "week")
        #expect(total(B.strength, -2).text == "2 rows that day")
        #expect(total(B.reading, 0).text == "1h 31m today")
    }

    // MARK: Words for one entry

    @Test func entryAndFigureWords() {
        let session = FeedItem(id: "s", substrate: "time", value: 3960)
        #expect(Self.r.entryText(B.reading, item: session) == "1h 06m")
        let floss = B.of(B.floss), mood = B.of(B.mood), run = B.of(B.run)
        #expect(Self.r.figureFor(B.floss, entry: floss[0]) == "Done")
        #expect(Self.r.figureFor(B.floss, entry: floss[1]) == "Not done")
        #expect(Self.r.figureFor(B.mood, entry: mood[1]) == "good · 4")
        #expect(Self.r.figureFor(B.run, entry: run[2]) == "8.0 km")
        #expect(Self.r.itemReading(nil) == "")
    }

    // MARK: The head's figure

    @Test func soloFigures() {
        func solo(_ t: TrackerRef) -> SoloFigure? {
            Self.r.soloFigure(t, entries: B.of(t), now: Self.now, liveSeconds: 0, ctx: B.ctx)
        }
        #expect(solo(B.reading) == SoloFigure(fig: "1h 31m", sub: "today"))
        // An all-time sum: the goal has no scope.
        #expect(solo(B.run) == SoloFigure(fig: "26.8 of 20", sub: "km this week"))
        #expect(solo(B.water) == SoloFigure(fig: "19 of 8", sub: "gl today"))
        #expect(solo(B.coffee) == SoloFigure(fig: "1 of 2", sub: "today"))
        #expect(solo(B.sleep) == SoloFigure(fig: "6.2", sub: "h"))
        #expect(solo(B.weight) == nil)
        // Node 22, the bench's others.
        let rest: [(TrackerRef, String, String)] = [
            (B.floss, "1", "today"), (B.mood, "4", "today"), (B.posts, "4", "today"), (B.garden, "2", "notes this week"),
            (B.meals, "3", "notes this week"), (B.strength, "4", "rows this week"), (B.darts, "3", "played this week"),
            (B.kitchen, "3 of 4", "steps"),
        ]
        for (t, fig, sub) in rest { #expect(solo(t) == SoloFigure(fig: fig, sub: sub)) }
        #expect(solo(B.old) == nil)
        var weekly = B.run
        var goal = weekly.value["goal"]?.objectValue ?? [:]
        goal["period"] = "week"
        goal["scope"] = "current"
        weekly.value["goal"] = .object(goal)
        #expect(solo(weekly) == SoloFigure(fig: "14.1 of 20", sub: "km this week"))
    }

    // MARK: The amount picker

    @Test func quickInputs() {
        var timer = B.weight
        timer.value["inputMethod"] = "timer"
        #expect(Readings.quickInputFor(timer) == .value)
        #expect(Readings.quickInputFor(nil) == nil)
        #expect([B.water, B.floss, B.mood, B.run].map(Readings.quickInputFor) == [.counter, .toggle, .rating, .value])
        #expect(Readings.quickInputFor(B.reading) == nil)
    }

    @Test func pickerSpans() throws {
        func bounds(_ t: TrackerRef, _ ceiling: Double = 0) throws -> PickerBounds {
            try #require(Self.r.pickerBounds(t, entries: B.of(t), ceiling: ceiling, now: Self.now))
        }
        let water = try bounds(B.water)
        #expect(water.target == 8 && water.value == 3 && water.logged && water.step == 1)
        let run = try bounds(B.run)
        #expect(run.target == 29 && run.min == 0 && run.max == 150 && run.step == 2 && !run.logged)
        #expect(try bounds(B.run, 500).max == 500)
        #expect(try bounds(B.weight, 5000).max == 1200)
        let weight = try bounds(B.weight)
        #expect(weight.min == 400 && !weight.logged)
        #expect(try bounds(B.mood)
            == PickerBounds(input: .rating, value: 4, logged: true, min: 1, max: 5, step: 1, target: nil, scale: 0))
        #expect(Self.r.pickerBounds(B.garden, entries: [], now: Self.now) == nil)
    }

    @Test func typedFiguresAndWrites() {
        #expect(Readings.typedStored("5.25 km", scale: 2) == 525)
        #expect(Readings.typedStored("", scale: 1) == nil)
        #expect(Readings.typedStored("abc", scale: 0) == nil)
        #expect(Readings.nextCeiling(900, max: 600) == 1125)
        #expect(Readings.nextCeiling(500, max: 600) == 0)
        func write(_ t: TrackerRef, _ v: Double) -> NumberWrite {
            Self.r.numberWrite(t, entries: B.of(t), value: v, now: Self.now)
        }
        #expect(write(B.run, 50) == NumberWrite(value: 50, op: .add))
        #expect(write(B.water, 5) == NumberWrite(value: 2, op: .add))
        #expect(write(B.weight, 700) == NumberWrite(value: 700, op: .set))
    }

    // MARK: The number voices

    @Test func numberVoices() {
        #expect(Self.r.fmtReal(nil) == "")
        // JS reads 'x' as NaN.
        #expect(Self.r.fmtReal(.nan) == "")
        let rows: [(Double, Int, String, String)] = [
            (14.1, 1, "14.1", "14.1"), (20, 1, "20.0", "20"), (5.9, 1, "5.9", "5.9"), (1250, 0, "1,250", "1,250"),
            (0.1 + 0.2, 1, "0.3", "0.3"), (71.4, 2, "71.40", "71.4"), (2.345, 2, "2.35", "2.35"),
            (1.005, 2, "1.00", "1"), (19.999, 1, "20.0", "20"), (1234.5, 1, "1234.5", "1234.5"), (7, 3, "7.000", "7"),
            (7, 4, "7.000", "7"),
        ]
        for (n, scale, real, short) in rows {
            #expect(Self.r.fmtReal(n, scale: scale) == real)
            #expect(Self.r.fmtShort(n, scale: scale) == short)
        }
    }

    /// I-28: only decimals are dropped, never a German grouping "." (the web
    /// reads 1,000 as "1" there).
    @Test func shortKeepsItsGrouping() {
        let de = Locale(identifier: "de_DE")
        let rows: [(Double, Double, String)] = [
            (1000, 0, "1.000"), (20_000, 0, "20.000"), (1_234_567, 0, "1.234.567"), (12.5, 0, "12,5"),
            (20, 1, "20"), (1000, 1, "1000"), (1000.5, 2, "1000.5"),
        ]
        for (n, scale, short) in rows { #expect(Readings.fmtShort(n, scale: scale, locale: de) == short) }
    }

    // MARK: Not yet today

    /// Node 22 printed these from the web module over the bench.
    @Test func whatHasNothingToday() {
        let left = Self.r.notYetToday(B.trackers, B.entries, now: Self.now)
        #expect(left.map(\.name) == ["Run", "Weight", "Garden", "Strength"])
    }

    // MARK: Measured trackers (P8.1)

    static let sunday = B.D(2026, 9, 18, 20, 20)
    static let me = "did:plc:me"
    static let them = "did:plc:them"
    static func units(_ system: UnitSystem, _ did: String = me) -> Readings {
        Readings(cal: B.london, locale: B.en, words: B.words, viewer: UnitsViewer(system: system, did: did))
    }
    static func mRun(_ extra: JSONObject = [:], goal: Bool = true) -> TrackerRef {
        let holder = MeasureFixtures.run()
        var value = holder.value.merging(extra) { $1 }
        if !goal { value["goal"] = nil }
        return TrackerRef(uri: "at://\(me)/to.atpota.tracker.number/run", rkey: "run", collection: "to.atpota.tracker.number",
                          value: value)
    }
    /// 04 §5.8's measured entries: 3, 5 and 6.1 km.
    static let mEntries = [GoalEngineTests.e("2026-10-12", 3_000_000), GoalEngineTests.e("2026-10-14", 5_000_000),
                           GoalEngineTests.e("2026-10-17", 6_100_000)]

    @Test(arguments: [(UnitSystem.metric, me), (.imperial, me), (.metric, them)])
    func measuredReadings(_ system: UnitSystem, _ did: String) {
        let r = Self.units(system, did)
        let km = system == .metric
        let run = Self.mRun(), nog = Self.mRun(goal: false), e = Self.mEntries, now = Self.sunday
        #expect(r.trackerReading(run, entries: e, now: now) == (km ? "14.10 of 20 km" : "8.76 of 12.43 mi"))
        #expect(r.runningTotal(run, entries: e, date: "2026-10-17", now: now)
            == RunningTotal(text: km ? "14.10 of 20 this week" : "8.76 of 12.43 this week", cadence: "week"))
        #expect(r.soloFigure(run, entries: e, now: now)
            == (km ? SoloFigure(fig: "14.10 of 20", sub: "km this week") : SoloFigure(fig: "8.76 of 12.43", sub: "mi this week")))
        #expect(r.trackerReading(nog, entries: e, now: now) == (km ? "14.10 km this week" : "8.76 mi this week"))
        #expect(r.soloFigure(nog, entries: e, now: now) == nil)
        let today = e + [GoalEngineTests.e("2026-10-18", 3_000_000)]
        #expect(r.soloFigure(nog, entries: today, now: now)
            == (km ? SoloFigure(fig: "3.00", sub: "km") : SoloFigure(fig: "1.86", sub: "mi")))
        #expect(r.trackerReading(nog, entries: today, now: now) == (km ? "3.00 km today" : "1.86 mi today"))
        #expect(r.figureFor(run, entry: e[2]) == (km ? "6.10 km" : "3.79 mi"))
        #expect(r.entryText(run, item: FeedItem(id: "x", substrate: "number", value: 6_100_000)) == (km ? "6.10 km" : "3.79 mi"))
        let week = Dates(cal: B.london, words: B.words).weekWindow(anchor: now, now: now)
        #expect(r.weekNumberFigures(nog, entries: e, window: week, now: now)
            == WeekNumberFigures(kept: nil, short: nil, days: 7, total: km ? "14.10 km" : "8.76 mi",
                                 best: km ? "6.10 km" : "3.79 mi", mean: km ? "4.70 km" : "2.92 mi", unit: km ? "km" : "mi"))
        var item = FeedItem(id: "x", trackerUri: run.uri, substrate: "number", inputMethod: "value", unit: "m", scale: 3,
                            dimension: "distance", value: 6_100_000)
        #expect(r.itemReading(item) == (km ? "6.10 km" : "3.79 mi"))
        item.unitOverride = "mi"
        #expect(r.itemReading(item) == (did == Self.me ? "3.79 mi" : "6.10 km"), "a pin reads only for its owner")
    }

    @Test func aPinReadsForItsOwner() {
        let pinned = Self.mRun(["unitOverride": "mi"])
        #expect(Self.units(.metric).trackerReading(pinned, entries: Self.mEntries, now: Self.sunday) == "8.76 of 12.43 mi")
        #expect(Self.units(.metric, Self.them).trackerReading(pinned, entries: Self.mEntries, now: Self.sunday) == "14.10 of 20 km")
        func clause(_ did: String) -> String? {
            GoalText(cal: B.london, locale: B.en, words: B.words, viewer: UnitsViewer(system: .metric, did: did))
                .goalClause(pinned, now: Self.sunday)
        }
        #expect(clause(Self.me) == "goal 12.43 mi a week")
        #expect(clause(Self.them) == "goal 20 km a week")
    }

    @Test func freeTextReadsAsWritten() {
        let run = GoalEngineTests.t("number", [
            "name": "Run", "inputMethod": "value", "unit": "km", "scale": 1,
            "goal": ["type": "reach", "aggregation": "sum", "targetValue": 200, "period": "week", "scope": "current",
                     "cadence": ["frequency": "weekly"]],
        ])
        let e = [GoalEngineTests.e("2026-10-09", 75), GoalEngineTests.e("2026-10-15", 80), GoalEngineTests.e("2026-10-17", 61)]
        #expect(Self.units(.imperial).trackerReading(run, entries: e, now: Self.sunday) == "14.1 of 20 km")
    }
}
