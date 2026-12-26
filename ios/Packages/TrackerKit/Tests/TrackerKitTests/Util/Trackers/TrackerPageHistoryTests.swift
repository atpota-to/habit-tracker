// A tracker's history, its newest route and its foot (docs/ios/port/
// 05-utils-trackers.md §2.5.6, §5.5, §5.5.1, §5.5.3 and 12-screens-trackers.md
// §7.4, §7.5; check-trackers.mjs). UTC, Sunday 18 October 2026, 20:20.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerPageHistoryTests {
    typealias B = PageBench
    private let bench = PageBench.metric

    // MARK: Lines

    @Test func aRunsHistory() throws {
        let a = try PageAccount.load("default")
        let two = try bench.history(a.t("Run"), a.e("Run"), 2)
        #expect(two.map { "\($0.day) \($0.reading)" + ($0.text.isEmpty ? "" : " \($0.text)") }
            == ["Yesterday 6.1 km", "Thu 15 8.0 km Hill repeats. Legs gone."])
        #expect(two.allSatisfy { $0.at.isEmpty && $0.time.isEmpty }, "a number has one entry a day: no time")
        let all = try bench.history(a.t("Run"), a.e("Run"))
        #expect(all.first { $0.date < "2026-10-01" }?.day.contains("Sep") == true, "an earlier month carries its month")
        #expect(try bench.history(a.t("Run"), a.e("Run"), 0).isEmpty)
    }

    @Test func howManyLines() throws {
        let a = try PageAccount.load("default")
        for name in ["Run", "Reading", "Strength", "Garden log", "Water"] {
            #expect(try TrackerPage.historyCount(a.e(name)) == bench.history(a.t(name), a.e(name)).count, "\(name)")
        }
        let undated = [B.entry(["value": 1]), B.entry(["value": 1, "date": ""]), B.entry(["value": 1, "date": "2026-10-18"])]
        #expect(try TrackerPage.historyCount(undated) == 1 && bench.history(a.t("Run"), undated).count == 1)
    }

    @Test func whenEachWas() throws {
        let a = try PageAccount.load("default")
        func when(_ name: String) throws -> [[String]] {
            try bench.history(a.t(name), a.e(name), 4).map { [$0.day, $0.time, $0.at] }
        }
        #expect(try when("Reading") == [["Today", "", "17:30"], ["Today", "", "12:35"], ["Yesterday", "", "22:00"],
                                        ["Yesterday", "", "15:10"]])
        #expect(try bench.history(a.t("Reading"), a.e("Reading"), 1)[0].reading.hasSuffix("17:30 to 18:07"))
        #expect(try when("Strength") == [["Thu 15", "20:41", "20:41"], ["Thu 15", "20:40", "20:40"], ["Mon 12", "20:42", "20:42"],
                                         ["Mon 12", "20:41", "20:41"]])
        #expect(try when("Garden log").first == ["Thu 15", "20:43", "20:43"])
        for name in ["Reading", "Strength"] {
            // Two entries of a day differ by their time in a control's name.
            let names = try bench.history(a.t(name), a.e(name)).map { "\($0.day), \($0.at)" }
            #expect(Set(names).count == names.count && names.allSatisfy { $0.suffix(5).firstIndex(of: ":") != nil })
        }
    }

    @Test func aFormsRow() throws {
        let a = try PageAccount.load("default")
        let strength = try a.t("Strength")
        #expect(try bench.history(strength, a.e("Strength"), 1)[0].reading == "Bench 5×5 · 55 kg")
        #expect(try PageBench.imperial.history(strength, a.e("Strength"), 1)[0].reading == "Bench 5×5 · 55 kg", "free text never converts")
        let columns = (strength.value["fields"]?.arrayValue ?? []).compactMap(FieldDef.init(json:))
        func words(_ values: [JSONValue]) -> String {
            TrackerPage.rowWords(columns, B.entry(["fields": .array(values)]), tracker: strength, cal: B.utc, locale: B.en, viewer: bench.viewer)
        }
        #expect(words([]) == "A row")
        #expect(words([["key": "sets", "value": 5]]) == "5", "a lone count of sets is a figure of its own")
    }

    @Test func aDaysWords() {
        func words(_ key: String?) -> String { TrackerPage.dayWords(key, now: bench.now, cal: B.utc) }
        #expect(words(nil) == "" && words("") == "")
        #expect(words("2026-10-18") == "Today" && words("2026-10-17") == "Yesterday")
        #expect(words("2026-10-15") == "Thu 15" && words("2026-09-29") == "Tue 29 Sep")
        #expect(words("2025-12-31") == "Wed 31 Dec 2025" && words("2024-02-29") == "Thu 29 Feb 2024")
        #expect(words("2026-10-01") == "Thu 1" && words("2027-01-02") == "Sat 2 Jan 2027")
        #expect(words("2026-10-19") == "Mon 19" && words("2026-11-01") == "Sun 1 Nov")
        // On the 1st, yesterday is still Yesterday.
        #expect(TrackerPage.dayWords("2026-09-30", now: B.utc.make(2026, 9, 1, 9, 0), cal: B.utc) == "Yesterday")
        #expect(words("soon") == "soon", "a day that can't be read, as it is stored")
    }

    @Test func aMeasuredHistory() throws {
        let a = try PageAccount.load("default")
        let runs = try B.scaled(a.e("Run"), by: 100_000)
        #expect(bench.history(B.mRun(), runs, 2).map { "\($0.day) \($0.reading)" } == ["Yesterday 6.10 km", "Thu 15 8.00 km"])
        #expect(PageBench.imperial.history(B.mRun(), runs, 1)[0].reading == "3.79 mi")
        let c = try PageAccount.load("connected")
        let one = B.entry(["date": "2026-10-18", "value": 1, "auto": true])
        #expect(try bench.history(c.t("Posts"), [one])[0].reading == "1 post")
    }

    @Test func aWorkoutsHistory() throws {
        let run = B.workout(), items = bench.history(run, B.runs)
        #expect(items[0].reading == "10 km · 50:00 · 5:00 /km" && items[0].time == "07:11")
        #expect(items.first { $0.date == "2026-10-13" }?.reading == "10.2 km · 52:10 · 5:07 /km")
        var started = B.runs[10]
        started.value["startedAt"] = "2026-10-17T06:30:00.000Z"
        #expect(bench.history(run, [started])[0].time == "06:30", "an import's start")
        #expect(bench.history(run, [B.row(1, "2026-10-16", nil, nil, ["hr": 140])])[0].reading == "Average heart rate 140 bpm")
        #expect(bench.history(B.workout("ride", "Cycling"), B.rides)[1].reading == "31.2 km · 1:00:00 · 31.2 km/h")
        let swim = B.workout("swim", "Pool swims")
        #expect(bench.history(swim, B.swims)[1].reading == "1,500 m · 28:00 · 1:52 /100 m")
        let imperial = PageBench.imperial
        #expect(imperial.history(run, B.runs)[0].reading == "6.21 mi · 50:00 · 8:03 /mi")
        #expect(imperial.history(swim, Array(B.swims.prefix(1)))[0].reading == "1,640 yd · 28:00 · 1:42 /100 yd")
        #expect(imperial.history(B.workout("ride", "Cycling"), Array(B.rides.prefix(1)))[0].reading == "19.39 mi · 1:00:00 · 19.4 mph")
    }

    // MARK: Routes

    /// 400 points round a circle `km` long.
    private static func loop(_ km: Double) -> [GeoPoint] {
        (0 ..< 400).map { i in
            let a = 2 * Double.pi * Double(i) / 399, r = km * 1000 / (2 * Double.pi)
            return GeoPoint(lat: 10 + r * sin(a) / 111_320, lon: 20 + r * (1 - cos(a)) / (111_320 * cos(10 * Double.pi / 180)))
        }
    }
    private static let pub = WorkoutRoute.storedRoute(loop(10), visibility: .public)
    private static let priv = WorkoutRoute.storedRoute(loop(24), visibility: .private)

    private static func routed(_ rkey: String, _ date: String, _ km: Double, _ secs: Int, route: RouteValue? = nil,
                               _ more: JSONObject = [:]) -> EntryRef {
        var value: JSONObject = [
            "trackerKind": "dataset", "date": .string(date), "startedAt": .string("\(date)T07:00:00.000Z"),
            "createdAt": .string("\(date)T07:00:00.000Z"),
            "fields": [["key": "distance", "value": .int(Int(jsRound(km * 1e6)))], ["key": "moving", "value": .int(secs)]],
        ]
        if let route { value["route"] = .object(route.raw) }
        return B.entry(value.merging(more) { $1 }, rkey: rkey)
    }
    private static let run = B.workout("run", "Running", ["routes": ["visibility": "public"]])
    private static let rows = [
        routed("3m6aaaaaaaa22", "2026-10-13", 10.2, 3130, route: pub, ["auto": true, "backfill": true]),
        routed("3m6aaaaaaab22", "2026-10-15", 7.3, 2190),
        routed("3m6aaaaaaac22", "2026-10-17", 10, 3000, route: pub, ["auto": true]),
        routed("3m6aaaaaaad22", "2026-10-18", 5, 1500),
    ]

    @Test func aRoutedHistory() throws {
        let pub = try #require(Self.pub?.polyline)
        let items = bench.history(Self.run, Self.rows)
        #expect(items.map { $0.route != nil } == [false, true, false, true])
        #expect(items[1].route == RouteDrawing(polyline: pub, label: "Route of the run yesterday, 10 km", isPrivate: false))
        #expect(items[3].route?.label == "Route of the run on Tuesday, 10.2 km" && items[3].route?.polyline == pub)
        let older = Self.routed("3m69aaaaaaa22", "2026-10-09", 10.2, 3130, route: Self.pub, ["auto": true, "backfill": true])
        #expect(bench.history(Self.run, [older])[0].route?.label == "Route of the run on 9 Oct, 10.2 km")
        #expect(items.map(\.flag) == [.none, .imported, .none, .imported])
        // Every line is otherwise as it was without its route.
        let plain = bench.history(Self.run, Self.rows.map { var e = $0; e.value["route"] = nil; return e })
        #expect(zip(items, plain).allSatisfy { $0.reading == $1.reading && $0.day == $1.day && $0.at == $1.at && $0.flag == $1.flag })
        #expect(plain.allSatisfy { $0.route == nil })
        // Routes turned off later: the rows already written still draw theirs.
        #expect(bench.history(B.workout(), Self.rows).map { $0.route != nil } == [false, true, false, true])
    }

    @Test func whereAFlagComesFrom() throws {
        let a = try PageAccount.load("default")
        var form = B.entry(["date": "2026-10-17", "fields": [["key": "reps", "value": 5]], "auto": true,
                            "createdAt": "2026-10-17T07:00:00.000Z"], rkey: "f1")
        #expect(try bench.history(a.t("Strength"), [form])[0].flag == .automatic)
        form.value["route"] = Self.pub.map { .object($0.raw) }
        #expect(try bench.history(a.t("Strength"), [form])[0].route == nil, "a plain form never gains a route")
        var glass = B.entry(["date": "2026-10-17", "value": 3, "auto": true], rkey: "2026-10-17")
        #expect(try bench.history(a.t("Water"), [glass])[0].flag == .automatic)
        glass.value["backfill"] = true
        #expect(try bench.history(a.t("Water"), [glass])[0].flag == .imported)
        #expect(HistoryFlag.imported.rawValue == "Imported" && HistoryFlag.automatic.rawValue == "Automatic")
    }

    @Test func theNewestRoute() throws {
        let latest = try #require(bench.latest(Self.run, Self.rows))
        #expect(latest.entry.rkey == "3m6aaaaaaac22", "the newest row has none")
        #expect(latest.route == RouteDrawing(polyline: Self.pub?.polyline ?? "", label: "Route of the run yesterday, 10 km", isPrivate: false))
        #expect(bench.latest(B.workout(), Self.rows) == nil, "routes off")
        #expect(bench.latest(Self.run, Self.rows.filter { $0.value["route"] == nil }) == nil && bench.latest(Self.run, []) == nil)
        let a = try PageAccount.load("default")
        #expect(try bench.latest(a.t("Strength"), Self.rows) == nil && bench.latest(a.t("Run"), a.e("Run")) == nil)
    }

    @Test func aPrivateRouteIsItsOwners() throws {
        let ride = B.workout("ride", "Cycling", ["routes": ["visibility": "private"]])
        let whole = try #require(Self.priv)
        let bare = [Self.routed("3m6bbbbbbbb22", "2026-10-16", 24.3, 3600, ["auto": true]),
                    Self.routed("3m6bbbbbbbc22", "2026-10-11", 30, 4300, ["auto": true])]
        let rows = [B.joined(bare[0], part: ["fields": [], "route": .object(whole.raw)]), bare[1]]
        let latest = try #require(bench.latest(ride, rows))
        let drawing = RouteDrawing(polyline: whole.polyline ?? "", label: "Route of the ride on Friday, 24.3 km", isPrivate: true)
        #expect(latest.entry.rkey == "3m6bbbbbbbb22" && latest.route == drawing)
        let items = bench.history(ride, rows)
        #expect(items[0].route == drawing && items[1].route == nil && items[0].entry.value["route"] == nil)
        #expect(bench.latest(ride, bare) == nil, "the parts not read: no private route to draw")
        // A part without a route: the entry's own.
        let mixed = B.joined(Self.routed("3m6ccccccccc2", "2026-10-17", 10, 3000, route: Self.pub, ["auto": true]),
                             part: ["fields": [["key": "hr", "value": 150]]])
        #expect(bench.latest(Self.run, [mixed])?.route.isPrivate == false)
    }

    // MARK: The foot

    @Test func theFixturesFeet() throws {
        let a = try PageAccount.load("default")
        func foot(_ name: String, _ running: RunningClock? = nil) throws -> PageFoot {
            try bench.foot(a.t(name), a.e(name), running: running, a.context)
        }
        let run = try foot("Run")
        #expect(run.main == FootAction(kind: .sheet, label: "Log Run") && run.reason.isEmpty)
        #expect(run.quick?.kind == .preset && run.quick?.label == "5 km" && run.quick?.ariaLabel == "Add 5 km to Run today")
        let pick = try #require(run.quick?.preset)
        #expect(try TrackerPageLog.presetWrite(a.t("Run"), pick, viewer: bench.viewer) == (50, .add, nil), "a summed goal's pick adds")
        #expect(try TrackerPageLog.presetWrite(a.t("Weight"), Preset(raw: ["value": 714, "op": "set"]), viewer: bench.viewer) == (714, .set, nil))
        let past = FootAction(kind: .sheet, label: "Add past", ariaLabel: "Add past session for Reading")
        #expect(try foot("Reading") == PageFoot(main: FootAction(kind: .start, label: "Start"), quick: past))
        let clock = try RunningClock(trackerUri: a.t("Reading").uri, startedAt: "2026-10-18T20:00:00Z")
        #expect(try foot("Reading", clock) == PageFoot(main: FootAction(kind: .stop, label: "Stop"), quick: past))
        let other = RunningClock(trackerUri: "at://did:plc:x/to.atpota.tracker.time/other", startedAt: "2026-10-18T20:00:00Z")
        #expect(try foot("Reading", other).main?.kind == .start)
        #expect(try foot("Strength") == PageFoot(
            main: FootAction(kind: .sheet, label: "Log Strength"),
            quick: FootAction(kind: .repeat, label: "Same again", ariaLabel: "Same again: Thursday’s session")))
        #expect(try foot("Mood") == PageFoot(main: FootAction(kind: .sheet, label: "Rate Mood")))
        #expect(try foot("Garden log").main?.label == "Add a note")
        let reno = try foot("Kitchen reno")
        #expect(reno.main?.kind == .milestone && reno.main?.label == "Mark Splashback done" && reno.main?.milestoneId != nil)
        #expect(reno.quick == nil)
        #expect(try foot("Water").quick == FootAction(kind: .step, label: "+1", ariaLabel: "Add 1 to Water", step: 1))
    }

    @Test func aProjectWithNothingLeftHasNoFoot() throws {
        let a = try PageAccount.load("default")
        var reno = try a.t("Kitchen reno")
        reno.value["milestones"] = [["id": "a", "title": "One", "done": true], ["id": "b", "done": true]]
        #expect(bench.foot(reno, [], a.context) == PageFoot())
        reno.value["milestones"] = []
        #expect(bench.foot(reno, [], a.context) == PageFoot())
        reno.value["milestones"] = [["id": "a", "title": "One", "done": true], ["id": "b"]]
        #expect(bench.foot(reno, []).main == FootAction(kind: .milestone, label: "Mark the next step done", milestoneId: "b"))
    }

    @Test func aYesNosFoot() throws {
        let a = try PageAccount.load("default")
        let stretch = try a.t("Stretch")
        #expect(bench.foot(stretch, []).quick
            == FootAction(kind: .toggle, label: "Mark done", ariaLabel: "Mark done: Stretch today", pressed: false))
        #expect(bench.foot(stretch, [B.day("2026-10-18", 1)]).quick
            == FootAction(kind: .toggle, label: "Done", ariaLabel: "Done: Stretch today. Undo", pressed: true))
    }

    @Test func aMeasuredPick() {
        func label(_ pick: JSONValue, _ bench: PageBench = .metric) -> String? {
            bench.foot(B.mRun(["presets": [pick]]), []).quick?.label
        }
        #expect(label(["id": "a", "value": 5_000_000, "op": "set"]) == "5 km")
        #expect(label(["id": "b", "value": 500_000, "op": "add"]) == "+0.5 km")
        #expect(label(["id": "c", "label": "5 km loop", "value": 5_000_000, "op": "set"]) == "5 km loop", "a written label stays")
        #expect(label(["id": "a", "value": 5_000_000, "op": "set"], .imperial) == "3.11 mi")
        // The first pick that has a value.
        let foot = bench.foot(B.mRun(["presets": [["id": "a", "label": "x"], ["id": "b", "value": 3_000_000]]]), [])
        #expect(foot.quick?.label == "3 km" && foot.quick?.preset?.id == "b")
        #expect(bench.foot(B.mRun(), []).quick == nil)
    }

    @Test func aWorkoutsFoot() {
        #expect(bench.foot(B.workout(), B.runs) == PageFoot(
            main: FootAction(kind: .sheet, label: "Log a run"),
            quick: FootAction(kind: .repeat, label: "Same again", ariaLabel: "Same again: Saturday’s run")))
        #expect(bench.foot(B.workout(), []).quick == nil)
        #expect(bench.foot(B.workout("ride", "Cycling"), B.rides).main?.label == "Log a ride")
        // The repeat carries the columns, never the last run's route.
        let routed = [Self.routed("3m6dddddddd22", "2026-10-18", 10, 3000, route: Self.pub, ["auto": true])]
        #expect(bench.foot(Self.run, routed).quick?.kind == .repeat)
    }

    @Test func whatIsNotLoggedByHand() throws {
        let itself = PageFoot(reason: "It logs itself, so there’s nothing to log by hand.")
        let a = try PageAccount.load("default")
        for source in ["app.bsky.feed.post", "com.example.scale.reading"] {
            var weight = try a.t("Weight")
            weight.value["connection"] = ["collection": .string(source)]
            #expect(bench.foot(weight, []) == itself, "never the NSID")
        }
        // Apple Health fills it in on this device, and nowhere else.
        let steps = TrackerPageWordsTests.healthTracker
        #expect(bench.foot(steps.tracker, [], device: steps.device) == itself)
        #expect(bench.foot(steps.tracker, []).main?.label == "Log Steps")
        var archived = try a.t("Run")
        archived.value["archivedAt"] = "2026-10-01T00:00:00Z"
        #expect(bench.foot(archived, []) == PageFoot(main: FootAction(kind: .unarchive, label: "Unarchive"),
                                                     reason: "Archived. Unarchive it to log again."))
    }

    @Test(arguments: ["America/Los_Angeles", "Europe/London"])
    func aLibrarysFoot(_ zone: String) throws {
        let cal = JSCalendar(timeZone: try #require(TimeZone(identifier: zone)))
        let page = PageBench(now: cal.make(2026, 11, 17, 18, 30), cal: cal)
        func add(_ label: String) -> PageFoot { PageFoot(main: FootAction(kind: .library, label: label)) }
        #expect(try page.foot(B.library("books", "Books"), []) == add("Add a book"))
        #expect(try page.foot(B.library("films", "Films"), []) == add("Log a film"))
        let goal: JSONObject = ["goal": ["type": "reach", "aggregation": "sum", "targetValue": 24]]
        #expect(try page.foot(B.library("books", "Books", goal), []) == add("Add a book"))
        var kept = try B.library("books", "Books")
        kept.uri = "\(TrackerPageWordsTests.personal)/did:plc:t/to.atpota.tracker.number/books"
        #expect(page.foot(kept, []) == add("Add a book"))
        #expect(try page.foot(B.library("books", "Books", ["archivedAt": "2026-12-01T00:00:00Z"]), []).main?.kind == .unarchive)
        let c = try PageAccount.load("connected")
        #expect(try page.foot(c.t("Posts"), []) == PageFoot(reason: "It logs itself, so there’s nothing to log by hand."))
    }
}
