// The figure an accountability post carries (docs/ios/port/06-utils-social.md
// §5.17; scripts/check-sharing.mjs, en-GB at 20:20 on Sunday 18 October 2026).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ShareLogTests {
    typealias B = SharingBench
    typealias L = ShareLog

    static let account = B.account
    static func figure(_ t: TrackerRef?, _ entries: [EntryRef], _ scaled: Int? = nil, viewer: UnitsViewer = B.metric, locale: Locale = B.gb,
                       now: Date = B.NOW) -> ShareFigure {
        L.logShareFigure(t, entries: entries, valueScaled: scaled, now: now, engine: GoalEngine(cal: B.cal, viewer: viewer),
                         metrics: Metrics(cal: B.cal), locale: locale, cal: B.cal, viewer: viewer)
    }
    static func post(_ name: String, _ substrate: String, _ f: ShareFigure, _ event: ShareEvent = .log)
        -> (message: String, embed: ExternalEmbed?, link: String, ogImageUrl: String) {
        ShareText.accountabilityPost(name: name, substrate: substrate, event: event, figure: f, handle: B.session.handle, ref: B.session.handle,
                                     links: B.links)
    }
    static func F(_ valueText: String = "", _ period: String = "", total: Bool = false, streak: Int = 0) -> ShareFigure {
        ShareFigure(valueText: valueText, period: period, total: total, streak: streak)
    }
    /// A record with its goal's keys changed, and some taken out.
    static func goal(_ t: TrackerRef, _ changes: JSONObject = [:], without: [String] = []) -> TrackerRef {
        var out = t, goal = (t.value["goal"]?.objectValue ?? [:]).merging(changes) { $1 }
        for key in without { goal[key] = nil }
        out.value["goal"] = .object(goal)
        return out
    }
    static let run = try! account.tracker("Run"), runs = try! account.entries("Run")
    /// Run with no window.
    static let open = goal(run, without: ["scope", "period"])
    static func since(_ start: JSONValue?) -> TrackerRef {
        goal(goal(open, ["countFrom": "start"], without: ["startDate"]), start.map { ["startDate": $0] } ?? [:])
    }
    static func noon(_ day: String) -> JSONValue { .string("\(day)T12:00:00.000Z") }

    @Test("a weekly summed goal posts its week, never the all-time total") func weekly() {
        let f = Self.figure(Self.run, Self.runs), post = Self.post("Run", "number", f)
        #expect(f == Self.F("14.1 of 20 km", "this week"))
        #expect(post.message == "Run this week: 14.1 of 20 km")
        #expect(!post.message.contains("163") && post.embed?.description.contains("163") == false)
        #expect(post.embed?.title == "Run · [App name]")
        #expect(post.embed?.description == "14.1 of 20 km this week · \(B.tagline)")
        #expect(B.params(post.link)["value"] == "14.1 of 20 km this week")
        #expect(Self.post("Run", "number", Self.F("20.3 of 20 km", "this week"), .goal).message == "Hit my goal on Run this week: 20.3 of 20 km.")
        let total = Self.figure(Self.open, Self.runs)
        #expect(total == Self.F("163.4 of 20 km", total: true))
        #expect(Self.post("Run", "number", total).message == "Run so far: 163.4 of 20 km")
        #expect(Self.figure(Self.goal(Self.open, ["countFrom": "all"]), Self.runs) == total)
    }

    @Test("a start that is no day isn't said") func noStart() {
        #expect(Self.figure(Self.since("2026-13-45"), Self.runs).period.isEmpty)
        #expect(Self.figure(Self.since(Self.noon("2026-10-01")), Self.runs).period.hasPrefix("since "))
    }

    @Test("a goal's window in words") func periods() {
        func words(_ raw: JSONObject) -> String { L.goalPeriodWords(Goal(raw: raw)) }
        #expect(words(["scope": "current", "period": "day"]) == "today")
        #expect(words(["scope": "current", "period": "week"]) == "this week")
        #expect(words(["scope": "current", "period": "month"]) == "this month")
        #expect(words(["scope": "current", "period": "rolling", "rollingWindowDays": 14]) == "in the last 14 days")
        #expect(words(["scope": "current", "period": "rolling"]) == "in the last 7 days")
        #expect(words(["scope": "current", "period": "year"]) == "")
        #expect(words(["scope": "all", "period": "week"]) == "")
        #expect(words(["period": "week"]) == "")
        #expect(L.goalPeriodWords(nil) == "")
    }

    @Test("a streak, a reading, a new best and a journal") func others() throws {
        let stretch = Self.figure(try Self.account.tracker("Stretch"), try Self.account.entries("Stretch"))
        #expect(stretch.streak > 0 && stretch.valueText.isEmpty)
        #expect(Self.post("Stretch", "number", stretch).message == "Logged Stretch · \(stretch.streak)-day streak")
        let weight = Self.figure(try Self.account.tracker("Weight"), try Self.account.entries("Weight"))
        #expect(weight.valueText == "71.4 kg")
        #expect(Self.post("Weight", "number", weight).message == "Logged Weight: 71.4 kg")
        #expect(Self.figure(Self.run, [], 102).valueText == "10.2 km")
        #expect(Self.figure(try Self.account.tracker("Garden log"), []) == Self.F())
        #expect(Self.figure(nil, []) == Self.F())
        // Computed: an hour and a half read today, then a single session's value.
        let reading = try Self.account.tracker("Reading")
        #expect(Self.figure(reading, [], 5400).valueText == "1h 30m")
        #expect(Self.figure(reading, []) == Self.F())
    }

    /// The fixture's Run in metres.
    static func measured(_ t: TrackerRef = run) -> (TrackerRef, [EntryRef]) {
        var m = t, goal = t.value["goal"]?.objectValue ?? [:]
        m.value.merge(["dimension": "distance", "unit": "m", "scale": 3]) { $1 }
        if let target = goal["targetValue"]?.intValue { goal["targetValue"] = .int(target * 100_000) }
        m.value["goal"] = .object(goal)
        return (m, runs.map { e in
            var e = e
            e.value["value"] = .int((e.value["value"]?.intValue ?? 0) * 100_000)
            return e
        })
    }

    @Test("a measured Run posts in the composer's units") func units() throws {
        let (run, entries) = Self.measured()
        let f = Self.figure(run, entries), post = Self.post("Run", "number", f)
        #expect(f == Self.F("14.10 of 20 km", "this week"))
        #expect(Self.figure(run, [], 10_200_000).valueText == "10.20 km")
        #expect(post.message == "Run this week: 14.10 of 20 km" && B.params(post.link)["value"] == "14.10 of 20 km this week")
        func imperial(_ t: TrackerRef, _ rows: [EntryRef], _ scaled: Int? = nil) -> String { Self.figure(t, rows, scaled, viewer: B.imperial).valueText }
        #expect(imperial(run, entries) == "8.76 of 12.43 mi")
        #expect(imperial(run, [], 10_200_000) == "6.34 mi")
        #expect(imperial(Self.goal(run, ["aggregation": "mean"]), entries).wholeMatch(of: /[\d.]+ mi avg/) != nil)
        var open = run
        open.value["goal"] = nil
        #expect(imperial(open, entries).wholeMatch(of: /[\d.]+ mi/) != nil)
        #expect(imperial(Self.goal(run, ["targetValue": 0], without: ["scope", "period"]), entries).wholeMatch(of: /[\d.,]+ mi/) != nil)
        var clean = run
        clean.value["goal"] = ["type": "limit", "targetValue": 0, "cadence": ["frequency": "daily"]]
        #expect(imperial(clean, entries).wholeMatch(of: /\d+ days/) != nil)
        var pinned = run
        pinned.value["unitOverride"] = "mi"
        #expect(Self.figure(pinned, entries).valueText == "8.76 of 12.43 mi")
        let weight = try Self.account.tracker("Weight"), weights = try Self.account.entries("Weight")
        for viewer in [B.metric, B.imperial] {
            #expect(Self.figure(Self.run, Self.runs, viewer: viewer).valueText == "14.1 of 20 km")
            #expect(Self.figure(weight, weights, viewer: viewer).valueText == "71.4 kg")
            #expect(Self.figure(Self.run, [], 102, viewer: viewer).valueText == "10.2 km")
        }
    }

    @Test("a workout posts no figure") func workout() throws {
        var run = try ShareTextTests.workout()
        run.value["goal"] = .object(Workout.weeklyDistanceGoal(try #require(Workout.sports.first { $0.id == .run }), system: .metric))
        let f = Self.figure(run, [ShareTextTests.row(run, "3kw1")])
        #expect(f == Self.F())
        #expect(Self.post("Running", "dataset", f).message == "Logged Running")
    }

    // MARK: A total counting from its start

    @Test("a total from its start says from when") func fromItsStart() {
        func said(_ t: TrackerRef, _ value: String, _ gb: String, _ us: String, _ rows: [EntryRef] = Self.runs, viewer: UnitsViewer = B.metric,
                  _ at: SourceLocation = #_sourceLocation) {
            #expect(Self.figure(t, rows, viewer: viewer) == Self.F(value, gb), sourceLocation: at)
            #expect(Self.figure(t, rows, viewer: viewer, locale: B.us) == Self.F(value, us), sourceLocation: at)
        }
        let october = Self.since(Self.noon("2026-10-12"))
        said(october, "14.1 of 20 km", "since 12 Oct", "since Oct 12")
        let f = Self.figure(october, Self.runs), post = Self.post("Run", "number", f)
        #expect(post.message == "Run since 12 Oct: 14.1 of 20 km")
        #expect(Self.post("Run", "number", Self.figure(october, Self.runs, locale: B.us)).message == "Run since Oct 12: 14.1 of 20 km")
        #expect(B.params(post.link)["value"] == "14.1 of 20 km since 12 Oct")
        #expect(post.embed?.description == "14.1 of 20 km since 12 Oct · \(B.tagline)")
        said(Self.since(Self.noon("2026-01-01")), "163.4 of 20 km", "since 1 Jan", "since Jan 1")
        said(Self.since(Self.noon("2025-12-01")), "163.4 of 20 km", "since 1 Dec 2025", "since Dec 1, 2025")
        said(Self.since(nil), "163.4 of 20 km", "since 20 Jul", "since Jul 20")
        // Written at local midnight in London's summer: the day it was there.
        said(Self.since("2026-10-11T23:00:00.000Z"), "14.1 of 20 km", "since 12 Oct", "since Oct 12")
        said(Self.since(Self.noon("2026-10-18")), "0 of 20 km", "since 18 Oct", "since Oct 18")
        said(Self.since(Self.noon("2026-10-19")), "0 of 20 km", "since 19 Oct", "since Oct 19")
        said(Self.goal(october, ["targetValue": 0]), "14.1 km", "since 12 Oct", "since Oct 12")
        let (measured, entries) = Self.measured(october)
        said(measured, "14.10 of 20 km", "since 12 Oct", "since Oct 12", entries)
        said(measured, "8.76 of 12.43 mi", "since 12 Oct", "since Oct 12", entries, viewer: B.imperial)
    }

    @Test("a window wins over the start, and a mean has none") func windowWins() {
        let october = Self.since(Self.noon("2026-10-12"))
        func windowed(_ period: String, _ more: JSONObject = [:]) -> TrackerRef {
            Self.goal(Self.goal(october, ["scope": "current", "period": .string(period)]), more)
        }
        #expect(Self.figure(windowed("week"), Self.runs) == Self.F("14.1 of 20 km", "this week"))
        #expect(Self.figure(windowed("month"), Self.runs) == Self.F("47.6 of 20 km", "this month"))
        let year = Self.figure(windowed("year"), Self.runs)
        #expect(year == Self.F("163.4 of 20 km", total: true))
        #expect(Self.post("Run", "number", year).message == "Run so far: 163.4 of 20 km")
        let mean = Self.figure(Self.goal(october, ["aggregation": "mean"]), Self.runs)
        #expect(mean == Self.F("7.104 km avg"))
        #expect(Self.post("Run", "number", mean).message == "Logged Run: 7.104 km avg")
        let weekly = Self.figure(windowed("week", ["aggregation": "mean"]), Self.runs)
        #expect(weekly == Self.F("7.05 km avg", "this week"))
        #expect(Self.post("Run", "number", weekly).message == "Run this week: 7.05 km avg")
    }

    static func rows(_ list: [(String, Int)]) -> [EntryRef] {
        list.map { day, value in
            FriendsBench.record("entry", day, ["date": .string(day), "value": .int(value), "createdAt": .string("\(day)T12:00:00.000Z")])
        }
    }
    static func counted(_ name: String, unit: String?, created: String, goal: JSONObject) -> TrackerRef {
        var value: JSONObject = ["name": .string(name), "inputMethod": "value", "scale": 0, "createdAt": .string(created), "goal": .object(goal)]
        if let unit { value["unit"] = .string(unit) }
        return FriendsBench.record("number", name.lowercased(), value)
    }

    @Test("books since the start of the year") func books() {
        let books = Self.counted("Books", unit: "books", created: "2025-06-01T09:00:00.000Z",
                                 goal: ["type": "reach", "aggregation": "sum", "targetValue": 24, "countFrom": "start",
                                        "startDate": Self.noon("2026-01-01"), "deadline": Self.noon("2026-12-31")])
        let rows = Self.rows([("2025-12-20", 3), ("2026-02-10", 2), ("2026-06-01", 4), ("2026-10-17", 1)])
        #expect(Self.figure(books, rows) == Self.F("7 of 24 books", "since 1 Jan"))
        #expect(Self.figure(books, rows, locale: B.us) == Self.F("7 of 24 books", "since Jan 1"))
        #expect(Self.post("Books", "number", Self.figure(books, rows)).message == "Books since 1 Jan: 7 of 24 books")
        let undated = Self.goal(books, without: ["startDate"])
        #expect(Self.figure(undated, rows) == Self.F("10 of 24 books", "since 1 Jun 2025"))
        #expect(Self.figure(undated, rows, locale: B.us) == Self.F("10 of 24 books", "since Jun 1, 2025"))
    }

    @Test("a start no valid write makes") func oddStarts() {
        // No such month: a stamp that reads as no day, and rows before it.
        let nowhere = Self.figure(Self.since(Self.noon("2026-13-45")), Self.runs)
        #expect(nowhere == Self.F("0 of 20 km", "since "))
        #expect(Self.post("Run", "number", nowhere).message == "Run since : 0 of 20 km")
        #expect(Self.figure(Self.since(Self.noon("2026-02-30")), Self.runs) == Self.F("163.4 of 20 km", "since 2 Mar"))
        #expect(Self.figure(Self.since(Self.noon("2026-02-30")), Self.runs, locale: B.us).period == "since Mar 2")
        // Forms this app's date reader refuses count from when the tracker was
        // made; the web reads each its own way (§2.19).
        for start: JSONValue in ["2026-02-30T00:00:00.000Z", 5, "5", "2026-10", "2026/10/18"] {
            let f = Self.figure(Self.since(start), Self.runs)
            #expect(f == Self.F("163.4 of 20 km", "since 20 Jul"))
            #expect(Self.post("Run", "number", f).message == "Run since 20 Jul: 163.4 of 20 km")
        }
    }

    @Test("a goal reached: the same figure, and never \"so far\"") func goalReached() {
        func reached(_ t: TrackerRef, _ rows: [EntryRef] = Self.runs, locale: Locale = B.gb, now: Date = B.NOW, _ name: String = "Run")
            -> (message: String, embed: ExternalEmbed?, link: String, ogImageUrl: String) {
            Self.post(name, "number", Self.figure(t, rows, locale: locale, now: now), .goal)
        }
        let october = Self.since(Self.noon("2026-10-12")), p = reached(october)
        #expect(p.message == "Hit my goal on Run since 12 Oct: 14.1 of 20 km.")
        #expect(reached(october, locale: B.us).message == "Hit my goal on Run since Oct 12: 14.1 of 20 km.")
        #expect(B.params(p.link)["value"] == "14.1 of 20 km since 12 Oct")
        #expect(p.embed?.title == "Goal reached: Run" && p.embed?.description == "14.1 of 20 km since 12 Oct · \(B.tagline)")
        #expect(reached(Self.since(Self.noon("2025-12-01"))).message == "Hit my goal on Run since 1 Dec 2025: 163.4 of 20 km.")
        #expect(reached(Self.open).message == "Hit my goal on Run: 163.4 of 20 km.")
        #expect(reached(Self.goal(october, ["scope": "current", "period": "week"])).message == "Hit my goal on Run this week: 14.1 of 20 km.")
        #expect(reached(Self.goal(october, ["targetValue": 0])).message == "Hit my goal on Run since 12 Oct: 14.1 km.")
        let best = Self.post("Run", "number", Self.figure(october, Self.runs, 102), .record)
        #expect(best.message == "New best on Run: 10.2 km.")
        #expect(best.embed?.title == "Personal record: Run" && best.embed?.description == "10.2 km · \(B.tagline)")

        // The store's goal trigger (02 §5.15), in December.
        let december = JSEpoch.date(ms: Int(JSDate.parseMs("2026-12-17T12:00:00Z", cal: B.cal)!))
        func three(_ name: String, created: String = "2026-01-05T09:00:00.000Z", _ more: JSONObject) -> TrackerRef {
            Self.counted(name, unit: nil, created: created, goal: ["type": "reach", "aggregation": "sum", "targetValue": 3].merging(more) { $1 })
        }
        let pages = three("Pages", ["countFrom": "start", "startDate": Self.noon("2026-12-01")])
        let read = Self.rows([("2026-11-20", 5), ("2026-12-02", 1), ("2026-12-03", 2)])
        #expect(Self.figure(pages, read, now: december) == Self.F("3 of 3", "since 1 Dec"))
        let ofPages = reached(pages, read, now: december, "Pages")
        #expect(ofPages.message == "Hit my goal on Pages since 1 Dec: 3 of 3.")
        #expect(ofPages.embed?.description == "3 of 3 since 1 Dec · \(B.tagline)")
        #expect(reached(pages, read, locale: B.us, now: december, "Pages").message == "Hit my goal on Pages since Dec 1: 3 of 3.")
        let later = Self.goal(pages, ["startDate": Self.noon("2026-12-05")]), more = read + Self.rows([("2026-12-04", 1), ("2026-12-06", 1), ("2026-12-07", 2)])
        #expect(reached(later, more, now: december, "Pages").message == "Hit my goal on Pages since 5 Dec: 3 of 3.")
        #expect(reached(later, more, locale: B.us, now: december, "Pages").message == "Hit my goal on Pages since Dec 5: 3 of 3.")
        let steps = three("Steps", ["startDate": Self.noon("2026-12-01"), "deadline": Self.noon("2026-12-31")]), stepped = Self.rows([("2026-11-20", 5)])
        #expect(Self.figure(steps, stepped, now: december) == Self.F("5 of 3", total: true))
        #expect(reached(steps, stepped, now: december, "Steps").message == "Hit my goal on Steps: 5 of 3.")
        let laps = three("Laps", created: "2026-12-17T09:00:00.000Z", ["countFrom": "start"]), lapped = Self.rows([("2026-12-16", 5), ("2026-12-17", 3)])
        #expect(reached(laps, lapped, now: december, "Laps").message == "Hit my goal on Laps since 17 Dec: 3 of 3.")
        #expect(reached(laps, lapped, locale: B.us, now: december, "Laps").message == "Hit my goal on Laps since Dec 17: 3 of 3.")
    }
}
