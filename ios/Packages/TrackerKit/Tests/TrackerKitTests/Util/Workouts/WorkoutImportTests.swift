// WorkoutImport: `src/utils/workoutImport.js`
// (docs/ios/port/09-utils-workouts-routes.md §2.6, §3.7, vectors §5.6;
// check-workout-import.mjs). The previews are S0.8's `workout-import.json`:
// the bench's files as the web's reader read them. The trackers are the
// bench's. Rows marked Node were computed by Node 22 with `TZ=Europe/London`
// from the web module.

import Foundation
import Testing
@testable import TrackerKit

enum ImportFixtures {
    static let me = "did:plc:me"
    static let dataset = "to.atpota.tracker.dataset"
    static let running = "at://did:plc:me/to.atpota.tracker.dataset/running"
    static let cycling = "at://did:plc:me/to.atpota.tracker.dataset/cycling"
    static let spaceRun = "at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.dataset/sr"

    static let runKey = "3my2je6ub22oy"
    static let fitRunKey = "3mxvgqpd4k2pe"
    static let rideKey = "3mxvipbzzs2pe"

    /// The bench's `workout(uri, sport, keys, routes, extra)`.
    static func workout(_ uri: String, _ sport: String, _ keys: [String], _ routes: RouteVisibility?,
                        name: String? = nil) -> TrackerRef {
        var value: JSONObject = [
            "$type": .string(dataset), "name": .string(name ?? Workout.getSport(sport)?.name ?? "Workout"),
            "entryMode": "workout", "sport": .string(sport),
            "fields": .array(Workout.workoutColumns(Workout.sportEntry(sport), keys: keys).map(JSONValue.object)),
            "visibility": "public",
        ]
        if let routes { value["routes"] = ["visibility": .string(routes.rawValue)] }
        return TrackerRef(uri: uri, rkey: uri.split(separator: "/").last.map(String.init) ?? "", collection: dataset,
                          value: value)
    }

    static func run(_ routes: RouteVisibility? = .public, _ keys: [String] = ["distance", "moving", "hr"]) -> TrackerRef {
        workout(running, "run", keys, routes)
    }

    static let ride = workout(cycling, "ride", ["distance", "moving", "elevation", "hr"], .private, name: "Cycling")
    static let kayak = workout(running, "kayak", ["distance"], nil)

    static func row(_ rkey: String, _ value: JSONObject) -> EntryRef {
        EntryRef(uri: "at://did:plc:me/to.atpota.tracker.entry/\(rkey)", rkey: rkey,
                 collection: "to.atpota.tracker.entry", value: value)
    }

    static func distance(_ metres: Double) -> JSONValue {
        [["key": "distance", "value": .int(Int(jsRound(metres * 1000)))]]
    }

    // MARK: workout-import.json

    private static let results: JSONObject = {
        let top = (try? TrackerJSON.decode(Fixtures.data("workout-import.json")))?.objectValue
        return top?["results"]?.objectValue ?? [:]
    }()

    private static func number(_ v: JSONValue?) -> Double? { v.flatMap(WorkoutFileJSON.number) }

    static func preview(_ v: JSONValue) -> WorkoutPreview {
        let o = v.objectValue ?? [:]
        let s = o["summary"]?.objectValue ?? [:]
        let summary = WorkoutSummary(
            sport: s["sport"]?.stringValue.flatMap(SportID.init(rawValue:)), sportNamed: s["sportNamed"] == .bool(true),
            startedAt: s["startedAt"]?.stringValue, endedAt: s["endedAt"]?.stringValue, distance: number(s["distance"]),
            moving: number(s["moving"]), elevation: number(s["elevation"]), hr: number(s["hr"]),
            hrMax: number(s["hrMax"]), cadence: number(s["cadence"]),
            cadenceUnit: s["cadenceUnit"]?.stringValue.flatMap(CadenceUnit.init(rawValue:)),
            calories: number(s["calories"]), points: number(s["points"]).map { Int($0) } ?? 0)
        return WorkoutPreview(index: number(o["index"]).map { Int($0) } ?? 0, summary: summary,
                              sourceId: o["sourceId"]?.stringValue, rkey: o["rkey"]?.stringValue,
                              problem: o["problem"]?.stringValue.flatMap(ImportProblem.init(rawValue:)),
                              route: o["route"]?.objectValue.map(RouteValue.init(raw:)))
    }

    /// run.gpx, rides.fit, broken.gpx and plan.gpx, read for a sport and a routes setting.
    static func all(_ routes: RouteVisibility?, sport: String = "run") -> [WorkoutFileResult] {
        (results[sport]?.objectValue?[routes?.rawValue ?? "off"]?.arrayValue ?? []).map { item in
            let o = item.objectValue ?? [:]
            let problem = o["problem"]?.stringValue.flatMap(FileProblem.init(rawValue:))
            return WorkoutFileResult(name: o["name"]?.stringValue ?? "",
                                     outcome: problem.map { .problem($0) }
                                         ?? .workouts((o["workouts"]?.arrayValue ?? []).map(preview)))
        }
    }

    /// The bench's `filesFor`: all but plan.gpx.
    static func files(_ routes: RouteVisibility?, sport: String = "run") -> [WorkoutFileResult] {
        Array(all(routes, sport: sport).prefix(3))
    }

    static func previews(_ file: WorkoutFileResult) -> [WorkoutPreview] {
        if case .workouts(let previews) = file.outcome { previews } else { [] }
    }

    /// The file under another name, its workouts changed.
    static func changed(_ file: WorkoutFileResult, name: String, _ change: (inout WorkoutPreview) -> Void)
        -> WorkoutFileResult {
        WorkoutFileResult(name: name, outcome: .workouts(previews(file).map { p in
            var p = p
            change(&p)
            return p
        }))
    }
}

@Suite struct WorkoutImportTests {
    typealias F = ImportFixtures
    typealias I = WorkoutImport

    let cal = WorkoutFileJSON.london
    let now = Date(timeIntervalSince1970: 1_792_260_000)   // 2026-10-17T18:00:00Z
    let metric = UnitsViewer(system: .metric, did: "did:plc:me")
    let imperial = UnitsViewer(system: .imperial, did: nil)
    var dates: Dates { Dates(cal: cal, words: DateWords(locale: Locale(identifier: "en_US"), cal: cal)) }

    func list(_ t: TrackerRef?, _ files: [WorkoutFileResult], held: [String: String] = [:], rows: [EntryRef] = [],
              names: [String: String] = [:], viewer: UnitsViewer? = nil) -> ImportCandidates {
        I.importCandidates(t, files, held: held, rows: rows, trackerNames: names, now: now, dates: dates,
                           viewer: viewer ?? metric)
    }

    /// `fileName | label | note | already | checked | disabled | elsewhereName` of each.
    func lines(_ c: ImportCandidates) -> [String] {
        c.found.map { f in
            [f.fileName, f.label, f.note ?? "nil", f.already?.rawValue ?? "nil", f.checked ? "checked" : "unchecked",
             f.disabled ? "disabled" : "open", f.elsewhereName ?? "nil"].joined(separator: " | ")
        }
    }

    let runLine = "run.gpx | Today | nil | nil | checked | open | nil"
    let hereLine = "run.gpx | Today | Already here. | here | unchecked | open | nil"
    let rideLine = "rides.fit | Thu 15, 08:05 | This is a ride. | nil | unchecked | open | nil"
    let fitRunLine = "rides.fit | Thu 15, 07:30 | nil | nil | checked | open | nil"

    // MARK: 5.6.1 the previews

    @Test func fixtures() throws {
        #expect(now == JSDate.parse("2026-10-17T18:00:00Z", cal: cal))
        let files = F.all(.public)
        #expect(files.map(\.name) == ["run.gpx", "rides.fit", "broken.gpx", "plan.gpx"])
        let run = try #require(F.previews(files[0]).first)
        #expect(run.rkey == F.runKey && run.sourceId == "gpx:aba02873")
        #expect(run.summary == WorkoutSummary(
            sport: .run, sportNamed: true, startedAt: "2026-10-17T07:00:00.000Z", endedAt: "2026-10-17T07:52:10.000Z",
            distance: 10199.95741026328, moving: 3130, elevation: 28.599999999999998, hr: 149.4274322169059,
            hrMax: 159, cadence: 170, cadenceUnit: .spm, calories: nil, points: 627))
        let fit = F.previews(files[1])
        #expect(fit.map(\.rkey) == [F.fitRunKey, F.rideKey] && fit.map(\.sourceId) == ["fit:c4ef3342", "fit:c4ef3342"])
        #expect(fit[0].summary == WorkoutSummary(
            sport: .run, sportNamed: true, startedAt: "2026-10-15T06:30:00.000Z", endedAt: "2026-10-15T07:00:00.000Z",
            distance: 5012.34, moving: 1795.5, elevation: 42, hr: 151, hrMax: 178, cadence: 169, cadenceUnit: .spm,
            calories: 412, points: 361))
        #expect(fit[1].summary == WorkoutSummary(
            sport: .ride, sportNamed: true, startedAt: "2026-10-15T07:05:00.000Z", endedAt: "2026-10-15T08:05:00.000Z",
            distance: 25123.45, moving: 3540, elevation: 210, hr: 132, hrMax: 160, cadence: 88, cadenceUnit: .rpm,
            calories: 650, points: 361))
        #expect(files[2].outcome == .problem(.damaged))
        #expect(F.previews(files[3]).map(\.problem) == [.noStart])
    }

    // MARK: 5.6.2 the list

    @Test func theList() throws {
        let files = F.files(.public)
        let c = list(F.run(), files)
        #expect(lines(c) == [runLine, rideLine, fitRunLine])
        #expect(c.found.map(\.id) == [F.runKey, F.rideKey, F.fitRunKey])
        #expect(c.found.map(\.date) == ["2026-10-17", "2026-10-15", "2026-10-15"])
        #expect(c.found.map(\.day) == ["Today", "Thu 15", "Thu 15"])
        #expect(c.found.map(\.time) == ["08:00", "08:05", "07:30"])
        #expect(c.found.map(\.figure) == ["10.2 km · 52:10 · 5:07 /km", "25.12 km · 59:00 · 25.5 km/h",
                                          "5.01 km · 29:56 · 5:58 /km"])
        #expect(c.found.map(\.routeLabel) == ["Route of the run today, 10.2 km",
                                              "Route of the ride on Thursday, 25.12 km",
                                              "Route of the run on Thursday, 5.01 km"])
        #expect(c.found.map { $0.route?.polyline?.utf16.count } == [487, 13, 12])
        #expect(c.found.map { $0.route?.trimmed } == [500, 500, 500])
        #expect(c.found.map(\.route) == [F.previews(files[0])[0].route, F.previews(files[1])[1].route,
                                         F.previews(files[1])[0].route])
        #expect(c.found.map(\.startedAt) == ["2026-10-17T07:00:00.000Z", "2026-10-15T07:05:00.000Z",
                                             "2026-10-15T06:30:00.000Z"])
        #expect(c.found.map(\.endedAt) == ["2026-10-17T07:52:10.000Z", "2026-10-15T08:05:00.000Z",
                                           "2026-10-15T07:00:00.000Z"])
        #expect(c.found[0].summary == F.previews(files[0])[0].summary)
        #expect(c.problems == ["Couldn’t read broken.gpx: it’s damaged or incomplete."])
        // The JS item's keys, in order; its `route` holds the label, a field of its own here.
        #expect(Mirror(reflecting: c.found[0]).children.compactMap(\.label)
            == ["id", "fileName", "date", "day", "time", "label", "figure", "note", "already", "checked", "disabled",
                "summary", "startedAt", "endedAt", "elsewhereName", "route", "routeLabel"])
    }

    @Test func onCycling() {
        let c = list(F.ride, [F.all(.private, sport: "ride")[1]])
        #expect(c.found.map(\.note) == [nil, "This is a run."])
        #expect(c.found.map(\.checked) == [true, false])
        #expect(c.found.map(\.figure) == ["25.12 km · 59:00 · 25.5 km/h", "5.01 km · 29:56 · 5:58 /km"])
        #expect(c.found.allSatisfy { $0.route?.polyline != nil && $0.route?.raw["trimmed"] == nil })
    }

    @Test func anImperialReader() {
        let files = F.files(.public)
        let c = list(F.run(), files, viewer: imperial)
        #expect(c.found.map(\.figure) == ["6.34 mi · 52:10 · 8:14 /mi", "15.61 mi · 59:00 · 15.9 mph",
                                          "3.11 mi · 29:56 · 9:37 /mi"])
        #expect(c.found.map(\.routeLabel) == ["Route of the run today, 6.34 mi", "Route of the ride on Thursday, 15.61 mi",
                                              "Route of the run on Thursday, 3.11 mi"])
        // The stored figures are the same in either system.
        #expect(I.importRows(F.run(), c.found, cal: cal) == I.importRows(F.run(), list(F.run(), files).found, cal: cal))
    }

    /// A column the tracker has off is missing from the figure: it reads what would be stored.
    @Test func theFigureIsWhatWouldBeStored() {
        #expect(list(F.run(.public, ["moving"]), F.files(.public)).found.map(\.figure) == ["52:10", "59:00", "29:56"])
        #expect(list(F.run(.public, ["cadence"]), F.files(.public)).found.map(\.figure)
            == ["Cadence 170 spm", "", "Cadence 169 spm"])   // Node: a ride's rpm fills no spm column
    }

    @Test func routesOff() {
        let c = list(F.run(nil), F.files(nil))
        #expect(c.found.count == 3)
        #expect(c.found.allSatisfy { $0.route == nil && $0.routeLabel == nil })
    }

    /// A route the lexicon wouldn't take draws nothing.
    @Test func aBadRouteIsNotDrawn() {
        let bad = F.changed(F.files(.public)[0], name: "run.gpx") { $0.route = RouteValue(raw: ["polyline": "abc"]) }
        #expect(list(F.run(), [bad]).found.map(\.route) == [nil])
    }

    // MARK: 5.6.3 days

    @Test func days() {
        let run = F.files(.public)[0]
        let rows: [(String, String, String, String, String)] = [
            ("2026-10-16T07:00:00Z", "Yesterday", "2026-10-16", "08:00", "Route of the run yesterday, 10.2 km"),
            ("2026-09-26T07:00:00Z", "Sat 26 Sep", "2026-09-26", "08:00", "Route of the run on 26 Sep, 10.2 km"),
            ("2025-12-31T09:00:00Z", "Wed 31 Dec 2025", "2025-12-31", "09:00", "Route of the run on 31 Dec 2025, 10.2 km"),
            ("2026-10-16T23:30:00Z", "Today", "2026-10-17", "00:30", "Route of the run today, 10.2 km"),
            ("2026-10-17T22:59:00Z", "Today", "2026-10-17", "23:59", "Route of the run today, 10.2 km"),
            ("2026-10-17T23:30:00Z", "Sun 18", "2026-10-18", "00:30", "Route of the run on 18 Oct, 10.2 km"),
            ("2026-10-12T07:00:00Z", "Mon 12", "2026-10-12", "08:00", "Route of the run on Monday, 10.2 km"),
            ("2026-10-11T07:00:00Z", "Sun 11", "2026-10-11", "08:00", "Route of the run on Sunday, 10.2 km"),
            ("2026-10-01T06:00:00Z", "Thu 1", "2026-10-01", "07:00", "Route of the run on 1 Oct, 10.2 km"),
        ]
        for (start, day, date, time, label) in rows {
            let c = list(F.run(), [F.changed(run, name: "x.gpx") {
                $0.summary.startedAt = start
                $0.summary.endedAt = nil
            }])
            #expect(c.found.map(\.day) == [day] && c.found.map(\.label) == [day], "\(start)")
            #expect(c.found.map(\.date) == [date] && c.found.map(\.time) == [time], "\(start)")
            #expect(c.found.map(\.routeLabel) == [label], "\(start)")
        }
    }

    @Test func severalInOneFile() {
        let one = F.previews(F.files(.public)[0])[0]
        let three = [("06:00", "a"), ("07:00", "b"), ("08:00", "c")].map { at, key in
            var p = one
            p.summary.startedAt = "2026-10-17T\(at):00Z"
            p.summary.endedAt = nil
            p.rkey = key
            return p
        }
        let c = list(F.run(), [WorkoutFileResult(name: "x.fit", outcome: .workouts(three))])
        #expect(c.found.map(\.label) == ["Today, 09:00", "Today, 08:00", "Today, 07:00"])
    }

    /// Two that start together, too far apart to be one workout, keep file order.
    @Test func aTieKeepsFileOrder() {
        let one = F.previews(F.files(.public)[0])[0]
        let ties = (0..<5).map { k in
            var p = one
            p.summary.distance = 1000 * Double(k + 1)
            p.rkey = "k\(k)"
            return p
        }
        let c = list(F.run(), [WorkoutFileResult(name: "x.fit", outcome: .workouts(ties))])
        #expect(c.found.map(\.id) == ["k0", "k1", "k2", "k3", "k4"])
        #expect(c.found.allSatisfy { $0.checked && $0.label == "Today, 08:00" })
    }

    // MARK: 5.6.4 problems

    @Test func problems() {
        func preview(_ problem: ImportProblem?, start: String? = nil, rkey: String? = nil) -> WorkoutPreview {
            WorkoutPreview(index: 0, summary: WorkoutSummary(startedAt: start, distance: 5000), sourceId: "fit:1",
                           rkey: rkey, problem: problem, route: nil)
        }
        let c = list(F.run(), [
            F.all(.public)[3],
            WorkoutFileResult(name: "still.fit", outcome: .workouts([
                preview(.noFigures, start: "2026-10-17T07:00:00Z", rkey: "3m3eb5xzzzzz2"), preview(.noFigures),
            ])),
            WorkoutFileResult(name: "nokey.gpx", outcome: .workouts([
                preview(nil, start: "2026-10-17T07:00:00Z"), preview(nil, start: "nope", rkey: "3m3eb5xzzzzz2"),
            ])),
            WorkoutFileResult(name: "notes.txt", outcome: .problem(.unknown)),
            WorkoutFileResult(name: "empty.gpx", outcome: .problem(.empty)),
            WorkoutFileResult(name: "", outcome: .problem(.unknown)),
            WorkoutFileResult(name: "  big.fit ", outcome: .problem(.tooBig)),
        ])
        #expect(c.found.isEmpty)
        #expect(c.problems == [
            "Couldn’t import a workout in plan.gpx: it has no start time.",
            "Couldn’t import 2 workouts in still.fit: they have no distance or time.",
            "Couldn’t import 2 workouts in nokey.gpx: they have no start time.",
            "Couldn’t read notes.txt: it isn’t a GPX or FIT file.",
            "Couldn’t read empty.gpx: it holds no workouts.",
            "Couldn’t read this file: it isn’t a GPX or FIT file.",
            "Couldn’t read big.fit: it’s too big to read in this browser.",
        ])
        // Each reason has a line, where the file first met it.
        let both = list(F.run(), [WorkoutFileResult(name: "mixed.fit", outcome: .workouts([
            preview(.noFigures), preview(.noStart), preview(.noFigures), F.previews(F.files(.public)[0])[0],
        ]))])
        #expect(both.found.map(\.id) == [F.runKey])
        #expect(both.problems == ["Couldn’t import 2 workouts in mixed.fit: they have no distance or time.",
                                  "Couldn’t import a workout in mixed.fit: it has no start time."])
    }

    @Test func notAWorkout() {
        var form = F.run()
        form.value.removeValue(forKey: "entryMode")
        #expect(list(form, F.all(.public)) == ImportCandidates())
        #expect(list(nil, F.all(.public)) == ImportCandidates())
        #expect(list(F.run(), []) == ImportCandidates())
    }

    @Test func problemLines() {
        let rows: [(String?, ImportProblem?, Int, String)] = [
            ("a.gpx", .noStart, 1, "Couldn’t import a workout in a.gpx: it has no start time."),
            ("a.gpx", .noFigures, 3, "Couldn’t import 3 workouts in a.gpx: they have no distance or time."),
            ("", .noStart, 2, "Couldn’t import 2 workouts in this file: they have no start time."),
            (nil, nil, 1, "Couldn’t import a workout in this file: it has no distance or time."),
            (" b.fit ", .noStart, 0, "Couldn’t import a workout in b.fit: it has no start time."),
            ("c.fit", .noStart, 1, "Couldn’t import a workout in c.fit: it has no start time."),
            ("c.fit", .noStart, 2, "Couldn’t import 2 workouts in c.fit: they have no start time."),
            ("c.fit", .noFigures, -2, "Couldn’t import a workout in c.fit: it has no distance or time."),
            // The JS's `constructor`, `__proto__`, `toString` and `what` (C-179).
            ("a.gpx", nil, 1, "Couldn’t import a workout in a.gpx: it has no distance or time."),
        ]
        for (name, problem, count, want) in rows {
            #expect(I.workoutProblemLine(name: name, problem: problem, count: count) == want)
        }
        #expect(I.workoutProblemLine(name: "a.gpx", problem: .noStart) == rows[0].3)
    }

    // MARK: 5.6.5 already here, twins, elsewhere

    @Test func alreadyHereByItsKey() {
        let files = F.files(.public)
        #expect(lines(list(F.run(), files, held: [F.runKey: F.running])) == [hereLine, rideLine, fitRunLine])
        // The sport's line wins the note.
        #expect(lines(list(F.run(), files, held: [F.rideKey: F.running]))
            == [runLine, "rides.fit | Thu 15, 08:05 | This is a ride. | here | unchecked | open | nil", fitRunLine])
        // A row under its rkey, whatever the row holds.
        let row = F.row(F.runKey, ["date": "2026-10-17", "fields": []])
        #expect(lines(list(F.run(), files, rows: [row])) == [hereLine, rideLine, fitRunLine])
    }

    @Test func alreadyHereByTheSameWorkout() {
        let files = F.files(.public)
        func first(_ value: JSONObject...) -> String {
            let c = list(F.run(), files, rows: value.enumerated().map { F.row("r\($0.offset)", $0.element) })
            #expect(Array(lines(c).dropFirst()) == [rideLine, fitRunLine])
            return lines(c)[0]
        }
        // From another source: 40 s and 0.5 % off; 60 s and 1.97 %; the start alone.
        #expect(first(["date": "2026-10-17", "startedAt": "2026-10-17T07:00:40.000Z", "fields": F.distance(10150)]) == hereLine)
        #expect(first(["startedAt": "2026-10-17T07:01:00.000Z", "fields": F.distance(9999)]) == hereLine)
        #expect(first(["startedAt": "2026-10-17T06:59:30.000Z", "fields": [["key": "moving", "value": 3130]]]) == hereLine)
        #expect(first(["startedAt": "2026-10-17T06:59:00.000Z", "fields": F.distance(10200)]) == hereLine)
        // 90 s off, or 3.9 %.
        #expect(first(["startedAt": "2026-10-17T07:01:30.000Z", "fields": F.distance(10200)],
                      ["startedAt": "2026-10-17T07:00:10.000Z", "fields": F.distance(9800)]) == runLine)
        // Logged by hand.
        #expect(first(["date": "2026-10-17", "fields": F.distance(10200)]) == hereLine)
        #expect(first(["date": "2026-10-17", "fields": F.distance(9800)],
                      ["date": "2026-10-16", "fields": F.distance(10200)],
                      ["date": "2026-10-17", "fields": [["key": "moving", "value": 3130]]]) == runLine)
        // One with a start is never matched as one logged by hand is, though its start doesn't read.
        #expect(first(["date": "2026-10-17", "startedAt": "nope", "fields": F.distance(10200)],
                      ["date": "2026-10-17", "startedAt": "2026-10-17T12:00:00.000Z", "fields": F.distance(10200)]) == runLine)
    }

    /// The bench's re-export: the run under another key, 20 s later, 1 % longer.
    func reexport(name: String = "run-reexport.gpx", start: String = "2026-10-17T07:00:20.000Z", by: Double = 1.01)
        -> WorkoutFileResult {
        F.changed(F.files(.public)[0], name: name) {
            $0.rkey = "3mzzzzzzzzzz2"
            $0.sourceId = "gpx:deadbeef"
            $0.summary.startedAt = start
            $0.summary.distance = ($0.summary.distance ?? 0) * by
        }
    }

    @Test func twins() {
        let run = F.files(.public)[0]
        let newer = "run-reexport.gpx | Today, 08:00 | nil | nil | checked | open | nil"
        let older = "run.gpx | Today, 08:00 | Also in run-reexport.gpx. | listed | unchecked | open | nil"
        #expect(lines(list(F.run(), [run, reexport()])) == [newer, older])
        #expect(lines(list(F.run(), [reexport(), run])) == [newer, older])
        // The same start: file order.
        #expect(lines(list(F.run(), [run, reexport(start: "2026-10-17T07:00:00.000Z")])) == [
            "run.gpx | Today, 08:00 | nil | nil | checked | open | nil",
            "run-reexport.gpx | Today, 08:00 | Also in run.gpx. | listed | unchecked | open | nil",
        ])
        // A further 5 % on: two workouts.
        #expect(lines(list(F.run(), [run, reexport(by: 1.01 * 1.05)])) == [
            newer, "run.gpx | Today, 08:00 | nil | nil | checked | open | nil",
        ])
        #expect(list(F.run(), [reexport(name: ""), run]).found.map(\.note) == [nil, "Also in another file."])
        #expect(list(F.run(), [reexport(name: "a\n\nb.gpx"), run]).found.map(\.note) == [nil, "Also in a b.gpx."])
        // What starts ticked writes it once.
        let ticked = list(F.run(), [run, reexport()]).found.filter(\.checked)
        #expect(I.importRows(F.run(), ticked, cal: cal).map(\.rkey) == ["3mzzzzzzzzzz2"])
        // The pass only looks up: the newer copy of one already here keeps its tick.
        #expect(lines(list(F.run(), [run, reexport()], held: [F.runKey: F.running])) == [
            newer, "run.gpx | Today, 08:00 | Already here. | here | unchecked | open | nil",
        ])
    }

    /// Of several above it, the note names the first listed.
    @Test func threeCopies() {
        let run = F.files(.public)[0]
        func copy(_ name: String, _ start: String) -> WorkoutFileResult {
            F.changed(run, name: name) {
                $0.rkey = name
                $0.summary.startedAt = start
            }
        }
        let c = list(F.run(), [run, copy("b.gpx", "2026-10-17T07:00:30Z"), copy("c.gpx", "2026-10-17T07:00:50Z")])
        #expect(c.found.map(\.fileName) == ["c.gpx", "b.gpx", "run.gpx"])
        #expect(c.found.map(\.note) == [nil, "Also in c.gpx.", "Also in c.gpx."])
        // Out of the first's reach, within the second's.
        let far = list(F.run(), [run, copy("b.gpx", "2026-10-17T07:00:30Z"), copy("c.gpx", "2026-10-17T07:01:20Z")])
        #expect(far.found.map(\.note) == [nil, "Also in c.gpx.", "Also in b.gpx."])
    }

    @Test func aRidesTwin() {
        let ride = F.previews(F.files(.public)[1])[1]
        var again = ride
        again.rkey = "3mzzzzzzzzzz3"
        again.summary.startedAt = "2026-10-15T07:05:05.000Z"
        let c = list(F.run(), [F.files(.public)[1], WorkoutFileResult(name: "ride2.fit", outcome: .workouts([again]))])
        #expect(lines(c) == [
            "ride2.fit | Thu 15, 08:05 | This is a ride. | nil | unchecked | open | nil",
            "rides.fit | Thu 15, 08:05 | This is a ride. | listed | unchecked | open | nil",
            fitRunLine,
        ])
    }

    @Test func elsewhere() {
        let files = F.files(.public)
        let held = [F.rideKey: F.cycling, F.fitRunKey: F.running]
        #expect(lines(list(F.run(), files, held: held, names: [F.cycling: "Cycling"])) == [
            runLine,
            "rides.fit | Thu 15, 08:05 | Already in Cycling. | elsewhere | unchecked | disabled | Cycling",
            "rides.fit | Thu 15, 07:30 | Already here. | here | unchecked | open | nil",
        ])
        for names in [[:], [F.cycling: "  "]] {
            let ride = list(F.run(), files, held: [F.rideKey: F.cycling], names: names).found[1]
            #expect(ride.note == "Already in another tracker." && ride.elsewhereName == "another tracker")
        }
        // Another tracker's hold wins over this one's row of the same workout.
        let row = F.row("x", ["startedAt": "2026-10-15T07:05:00Z", "fields": F.distance(25123.45)])
        #expect(list(F.run(), files, held: held, rows: [row]).found[1].already == .elsewhere)
    }

    @Test func theSameFileTwice() {
        let run = F.files(.public)[0]
        let c = list(F.run(), F.files(.public) + [WorkoutFileResult(name: "run copy.gpx", outcome: run.outcome)])
        #expect(lines(c) == [runLine, rideLine, fitRunLine])
    }

    /// The rows are looked up by start and by day: the answers are those of
    /// asking every row, a clock change's days included.
    @Test func theLookupAsksWhatEveryRowWould() {
        var seed: UInt64 = 7
        func roll(_ n: Int) -> Int {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Int((seed >> 33) % UInt64(n))
        }
        // Starts 20 s apart over two hours of the night the clocks go back.
        let base = 1_792_886_400_000.0   // 2026-10-25T00:00:00Z
        func start() -> String { ISOTime.string(ms: base + Double(roll(360) * 20_000)) ?? "" }
        let run = F.previews(F.files(.public)[0])[0]
        var here = 0
        for _ in 0..<40 {
            let rows = (0..<roll(12)).map { k -> EntryRef in
                var value: JSONObject = ["fields": F.distance(Double(4900 + roll(5) * 50))]
                if roll(4) > 0 { value["startedAt"] = .string(start()) }
                if roll(4) > 0 { value["date"] = .string(roll(2) == 0 ? "2026-10-25" : "2026-10-24") }
                if roll(6) == 0 { value["fields"] = [] }
                return F.row("row\(k)", value)
            }
            let previews = (0..<8).map { k -> WorkoutPreview in
                var p = run
                p.rkey = "w\(k)"
                p.summary.startedAt = start()
                p.summary.endedAt = nil
                p.summary.distance = roll(6) == 0 ? nil : Double(4900 + roll(5) * 50)
                return p
            }
            let c = list(F.run(), [WorkoutFileResult(name: "x.fit", outcome: .workouts(previews))], rows: rows)
            #expect(c.found.count == 8)
            for f in c.found {
                let want = rows.contains {
                    I.rowIsWorkout(I.rowShape($0), startedAt: f.startedAt, date: f.date, distance: f.summary.distance, cal: cal)
                }
                #expect((f.already == .here) == want, "\(f.startedAt) \(rows)")
                here += want ? 1 : 0
            }
            // And each twin is the first above it that is the same workout.
            for (i, f) in c.found.enumerated() where f.already != .here {
                let twin = c.found[..<i].first {
                    WorkoutRoute.sameWorkout(startedAtA: $0.startedAt, distanceA: $0.summary.distance,
                                             startedAtB: f.startedAt, distanceB: f.summary.distance, cal: cal)
                }
                #expect((f.already == .listed) == (twin != nil))
            }
        }
        #expect(here > 20 && here < 300)
    }

    // MARK: 5.6.6 importRows

    func fields(_ row: ImportWorkout?) -> [String] {
        (row?.fields ?? []).map { f in
            let o = f.objectValue ?? [:]
            #expect(Set(o.keys) == ["key", "value"])
            return "\(o["key"]?.stringValue ?? "?") \(o["value"]?.intValue.map(String.init) ?? "?")"
        }
    }

    @Test func rows() throws {
        let found = list(F.run(), F.files(.public)).found
        let rows = I.importRows(F.run(), found, cal: cal)
        #expect(rows.map(\.rkey) == [F.runKey, F.rideKey, F.fitRunKey])
        #expect(rows.map(\.startedAt) == ["2026-10-17T07:00:00.000Z", "2026-10-15T07:05:00.000Z", "2026-10-15T06:30:00.000Z"])
        #expect(rows.map(\.endedAt) == ["2026-10-17T07:52:10.000Z", "2026-10-15T08:05:00.000Z", "2026-10-15T07:00:00.000Z"])
        #expect(rows.map(fields) == [["distance 10199957", "moving 3130", "hr 149"],
                                     ["distance 25123450", "moving 3540", "hr 132"],
                                     ["distance 5012340", "moving 1796", "hr 151"]])
        #expect(rows.map { $0.route?["polyline"]?.stringValue?.utf16.count } == [487, 13, 12])
        #expect(rows.allSatisfy { $0.route?.count == 2 && $0.route?["trimmed"] == .int(500) && $0.backfill == nil })
        #expect(rows[0].route == F.previews(F.files(.public)[0])[0].route?.raw)
        // No point of the public route is within 500 m of either end of the track.
        let track = try WorkoutFile.parse(text: WorkoutFile.gpxText(WorkoutFileJSON.bytes("import/run.gpx")), cal: cal)
        let points = WorkoutRoute.positions(try #require(track.workouts.first).points)
        let line = WorkoutRoute.decodePolyline(rows[0].route?["polyline"]?.stringValue)
        let ends = [try #require(points.first), try #require(points.last)]
        #expect(line.count >= 2)
        #expect(line.allSatisfy { p in ends.allSatisfy { WorkoutRoute.haversine(p, $0) >= 500 } })
        // A private one is whole: it starts and ends at the door.
        let whole = I.importRows(F.run(.private), list(F.run(.private), F.files(.private)).found, cal: cal)
        let all = WorkoutRoute.decodePolyline(whole[0].route?["polyline"]?.stringValue)
        #expect(WorkoutRoute.haversine(try #require(all.first), ends[0]) < 2)
        #expect(WorkoutRoute.haversine(try #require(all.last), ends[1]) < 2)
    }

    @Test func theRouteIsTheTrackersNow() {
        let trimmed = list(F.run(), F.files(.public)).found
        let whole = list(F.run(.private), F.files(.private)).found
        func routes(_ t: TrackerRef, _ picked: [ImportCandidate]) -> [[String]?] {
            let rows = I.importRows(t, picked, cal: cal)
            #expect(rows.count == 3)
            return rows.map { $0.route.map { $0.keys.sorted() } }
        }
        let line = [["polyline"], ["polyline"], ["polyline"]]
        #expect(routes(F.run(.private), whole) == line)
        // Read for one setting, written under another.
        #expect(routes(F.run(.public), whole) == [nil, nil, nil])
        #expect(routes(F.run(.private), trimmed) == line)
        #expect(routes(F.run(nil), trimmed) == [nil, nil, nil])
        // In a space none is written.
        #expect(routes(F.workout(F.spaceRun, "run", ["distance", "moving", "hr"], .public), trimmed) == [nil, nil, nil])
        #expect(routes(F.workout(F.spaceRun, "run", ["distance", "moving", "hr"], .private), whole) == [nil, nil, nil])
        // One that isn't a route, and one with more than a route's keys.
        var bad = trimmed[0]
        bad.route = RouteValue(raw: ["polyline": "abc", "trimmed": 500])
        #expect(I.importRows(F.run(), [bad], cal: cal).map(\.route) == [nil])
        var labelled = trimmed[0]
        labelled.route?.raw["label"] = "Route of the run"
        #expect(I.importRows(F.run(.private), [labelled], cal: cal)[0].route?.keys.sorted() == ["polyline"])
        #expect(I.importRows(F.run(), [labelled], cal: cal)[0].route?.keys.sorted() == ["polyline", "trimmed"])
    }

    @Test func whatIsLeftOut() {
        let found = list(F.run(), F.files(.public)).found
        func one(_ change: (inout ImportCandidate) -> Void) -> [ImportWorkout] {
            var c = found[0]
            change(&c)
            return I.importRows(F.run(), [c], cal: cal)
        }
        var disabled = found[0]
        disabled.disabled = true
        #expect(I.importRows(F.run(), [disabled, found[1]], cal: cal).map(\.rkey) == [F.rideKey])
        #expect(I.importRows(F.run(.public, ["cadence"]), [found[1]], cal: cal).isEmpty)
        #expect(fields(I.importRows(F.run(.public, ["distance", "moving", "cadence"]), [found[2]], cal: cal).first)
            == ["distance 5012340", "moving 1796", "cadence 169"])
        var form = F.run()
        form.value.removeValue(forKey: "entryMode")
        #expect(I.importRows(form, found, cal: cal).isEmpty && I.importRows(nil, found, cal: cal).isEmpty)
        #expect(I.importRows(F.run(), [ImportCandidate](), cal: cal).isEmpty)
        // The rkey is the store's to refuse; an empty one is no key.
        #expect(one { $0.id = "notatid" }.map(\.rkey) == ["notatid"])
        #expect(one { $0.id = "" }.isEmpty)
        #expect(one { $0.summary = WorkoutSummary() }.isEmpty)
        #expect(one { $0.summary.startedAt = nil }.isEmpty)
        let backwards = one {
            $0.summary = WorkoutSummary(startedAt: "2026-10-17T07:00:00Z", endedAt: "2026-10-17T06:00:00Z", distance: 5000)
        }
        #expect(backwards.map(\.endedAt) == [nil] && fields(backwards.first) == ["distance 5000000"])
        #expect(one { $0.summary.startedAt = "2026-10-17T08:00:00" }.map(\.startedAt) == ["2026-10-17T07:00:00.000Z"])
    }

    @Test func rowsFromPreviews() {
        let files = F.files(.public)
        let picked = I.importRows(F.run(), list(F.run(), files).found, cal: cal)
        #expect(I.importRows(F.run(), previews: F.previews(files[0]), cal: cal) == [picked[0]])
        // File order: this form never sorts.
        #expect(I.importRows(F.run(), previews: F.previews(files[1]), cal: cal) == [picked[2], picked[1]])
        #expect(I.importRows(nil, previews: F.previews(files[0]), cal: cal).isEmpty)
    }

    /// A preview's problem is its caller's to read: the list turns it into a
    /// line, and the previews form writes what fills a column.
    @Test func aPreviewsProblemIsNotRead() {
        let summary = WorkoutSummary(sport: .run, sportNamed: true, startedAt: "2026-10-17T07:00:00.000Z",
                                     endedAt: "2026-10-17T07:30:00.000Z", hr: 150, hrMax: 170, calories: 300)
        let rkey = WorkoutRoute.importRkey("gpx:00000001", startedAt: summary.startedAt, cal: cal)
        #expect(rkey == "3my2je6ub22pj" && WorkoutFile.importProblem(summary, cal: cal) == .noFigures)
        let preview = WorkoutPreview(index: 0, summary: summary, sourceId: "gpx:00000001", rkey: rkey,
                                     problem: .noFigures, route: nil)
        let t = F.run(.public, ["distance", "moving", "hr", "calories"])
        let rows = I.importRows(t, previews: [preview], cal: cal)
        #expect(rows.map(fields) == [["hr 150", "calories 300"]] && rows.map(\.route) == [nil])
        #expect(rows.map(\.startedAt) == [summary.startedAt] && rows.map(\.endedAt) == [summary.endedAt])
        let c = list(t, [WorkoutFileResult(name: "h.gpx", outcome: .workouts([preview]))])
        #expect(c == ImportCandidates(found: [], problems: [
            "Couldn’t import a workout in h.gpx: it has no distance or time.",
        ]))
    }

    /// A workout from Apple Health goes through the same calls (09 §2.6.6).
    @Test func aHealthWorkout() throws {
        let summary = WorkoutSummary(sport: .run, sportNamed: true, startedAt: "2026-12-12T08:30:00.000Z",
                                     endedAt: "2026-12-12T09:02:10.500Z", distance: 5012.34, moving: 1930.4,
                                     elevation: 12, calories: 310)
        let source = "healthkit:8F4A2C1E-3B5D-4E6F-9A0B-1C2D3E4F5A6B"
        #expect(WorkoutFile.importProblem(summary, cal: cal) == nil)
        let rkey = WorkoutRoute.importRkey(source, startedAt: summary.startedAt, cal: cal)
        #expect(rkey == "3n4hiioj6k23w")
        func times(_ now: String?) throws -> ImportTimes {
            try #require(WorkoutRoute.importTimes(startedAt: summary.startedAt, endedAt: summary.endedAt,
                                                  nowMs: JSDate.parseMs(now, cal: cal), cal: cal))
        }
        #expect(try times(nil) == ImportTimes(
            date: "2026-12-12", startedAt: "2026-12-12T08:30:00.000Z", endedAt: "2026-12-12T09:02:10.500Z",
            createdAt: "2026-12-12T08:30:00.000Z", backfill: true))
        #expect(try times("2026-12-17T12:00:00Z").backfill && !(try times("2026-12-12T10:00:00Z").backfill))

        // The bench's run, moved to start then.
        let track = try WorkoutFile.parse(text: WorkoutFile.gpxText(WorkoutFileJSON.bytes("import/run.gpx")), cal: cal)
        let shift = 1_797_064_200_000.0 - 1_792_220_400_000.0
        let points = try #require(track.workouts.first).points.map { p in
            var p = p
            p.t = p.t.map { $0 + shift }
            return p
        }
        let keys = ["distance", "moving", "elevation", "hr", "calories"]
        let t = F.run(.public, keys)
        let route = WorkoutRoute.storedRoute(points, visibility: I.readerRoutes(t, writeState: .public))
        #expect(route?.polyline?.utf16.count == 487 && route?.trimmed == 500)
        let preview = WorkoutPreview(index: 0, summary: summary, sourceId: source, rkey: rkey, problem: nil, route: route)
        let rows = I.importRows(t, previews: [preview], cal: cal)
        #expect(rows.map(fields) == [["distance 5012340", "moving 1930", "elevation 12000", "calories 310"]])
        // The three calls by hand give the same row.
        #expect(rows == [ImportWorkout(rkey: rkey, startedAt: try times(nil).startedAt, endedAt: try times(nil).endedAt,
                                       fields: Workout.importFields(t, summary), route: route?.raw)])
        var kept = preview
        kept.route = WorkoutRoute.storedRoute(points, visibility: .private)
        #expect(I.importRows(F.run(.private, keys), previews: [kept], cal: cal)[0].route?.keys.sorted() == ["polyline"])
        #expect(WorkoutRoute.sameWorkout(startedAtA: summary.startedAt, distanceA: summary.distance,
                                         startedAtB: "2026-12-12T08:29:40.000Z", distanceB: 5050, cal: cal))
    }

    // MARK: 5.6.7 the words and the privacy note

    @Test func words() {
        #expect([F.run(), F.ride, F.kayak, nil].map(I.importTitle)
            == ["Import runs", "Import rides", "Import workouts", "Import workouts"])
        #expect([3, 1, 0].map { I.foundWords(count: $0, F.run(), locale: Units.enUS) } == ["3 runs found", "1 run found", "0 runs found"])
        #expect(I.foundWords(count: 2, F.ride, locale: Units.enUS) == "2 rides found" && I.foundWords(count: 2, nil, locale: Units.enUS) == "2 workouts found")
        #expect(I.foundWords(count: nil, F.run(), locale: Units.enUS) == "0 runs found")
        #expect(I.foundWords(count: 1234, F.run(), locale: Units.enUS) == "1,234 runs found")   // Node
        let found = list(F.run(), F.files(.public)).found
        #expect(I.foundWords(found, F.run(), locale: Units.enUS) == "3 workouts found")
        #expect(I.foundWords(found.filter { $0.note == nil }, F.run(), locale: Units.enUS) == "2 runs found")
        #expect(I.foundWords([], F.run(), locale: Units.enUS) == "0 runs found")
        var other = found[0]
        other.summary = WorkoutSummary(sport: nil, sportNamed: true)
        #expect(I.foundWords([other], F.run(), locale: Units.enUS) == "1 workout found")
        other.summary.sportNamed = false
        #expect(I.foundWords([other], F.run(), locale: Units.enUS) == "1 run found")
        #expect(I.foundWords(list(F.ride, [F.all(.private, sport: "ride")[1]]).found, F.ride, locale: Units.enUS) == "2 workouts found")

        #expect(I.commitWords(2, F.run(), locale: Units.enUS) == "Import 2 runs" && I.commitWords(1, F.ride, locale: Units.enUS) == "Import 1 ride")
        #expect(I.commitWords(0, F.run(), locale: Units.enUS) == "Import runs" && I.commitWords(-1, F.run(), locale: Units.enUS) == "Import runs")
        #expect([1, 3, 0].map(I.readingWords) == ["Reading 1 file", "Reading 3 files", "Reading 1 file"])
        #expect(I.importedWords(2, F.run(), locale: Units.enUS) == "Imported 2 runs" && I.importedWords(1, F.ride, locale: Units.enUS) == "Imported 1 ride")
        #expect(I.importedWords(0, F.run(), locale: Units.enUS) == "Imported 0 runs")
        #expect([false, true].map(I.chooseWords) == ["Choose files", "Choose more files"])
        #expect(I.description == "GPX or FIT files, several at once.")
        #expect(I.waitingWords == "Waiting for your private space.")
        #expect(I.nothingWords == "Nothing was imported. Try again.")
    }

    @Test func thePrivacyNote() {
        func note(_ s: RouteWriteState?) -> ImportPrivacyNote? { I.importPrivacyNote(s, viewer: UnitsViewer(system: .metric, did: nil)) }
        #expect(note(.public) == ImportPrivacyNote(kind: .public, text: "Routes are public for good once saved. The first and last 500 m are cut off before saving."))
        #expect(I.importPrivacyLine(.public, viewer: UnitsViewer(system: .metric, did: nil)) == note(.public)?.text)
        #expect(I.importPrivacyLine(.public, viewer: UnitsViewer(system: .imperial, did: nil))
            == "Routes are public for good once saved. The first and last 0.3 mi are cut off before saving.")
        #expect(note(.private) == ImportPrivacyNote(kind: .space, text: "Routes are kept in your private space.",
                                                    notEncrypted: SpaceCopy.notEncrypted))
        #expect(I.importPrivacyLine(.private, viewer: UnitsViewer(system: .metric, did: nil)) == "Routes are kept in your private space. A space limits who can ask for the data. It isn’t encrypted: the server that hosts your account, and any app you sign in to, can still read it.")
        #expect(note(.unavailable) == ImportPrivacyNote(kind: .note, text: "Private spaces aren’t available here, so no route is saved on this device."))
        #expect(I.importPrivacyLine(.unavailable, viewer: UnitsViewer(system: .metric, did: nil)) == note(.unavailable)?.text)
        #expect(note(.loading) == ImportPrivacyNote(kind: .note, text: "Waiting for your private space."))
        #expect(I.importPrivacyLine(.loading, viewer: UnitsViewer(system: .metric, did: nil)) == "Waiting for your private space.")
        #expect(note(nil) == nil && I.importPrivacyLine(nil, viewer: UnitsViewer(system: .metric, did: nil)) == nil)
    }

    @Test func readerRoutes() {
        #expect(I.readerRoutes(F.run(.public), writeState: .public) == .public)
        #expect(I.readerRoutes(F.run(.public), writeState: .unavailable) == nil)
        #expect(I.readerRoutes(F.run(.private), writeState: .private) == .private)
        #expect(I.readerRoutes(F.run(.private), writeState: .loading) == .private)
        #expect(I.readerRoutes(F.run(.private), writeState: .unavailable) == nil)
        #expect(I.readerRoutes(F.run(nil), writeState: nil) == nil)
        for routes in [RouteVisibility.public, .private] {
            #expect(I.readerRoutes(F.workout(F.spaceRun, "run", ["distance"], routes), writeState: nil) == nil)
        }
        #expect(I.readerRoutes(nil, writeState: nil) == nil)
    }

    /// No word the sheet prints has an em or en dash.
    @Test func noDashes() {
        let found = list(F.run(), F.files(.public)).found
        var words = [I.importTitle(F.run()), I.foundWords(found, F.run(), locale: Units.enUS), I.commitWords(2, F.run(), locale: Units.enUS), I.readingWords(2),
                     I.importedWords(2, F.run(), locale: Units.enUS), I.chooseWords(true), I.description, I.waitingWords, I.nothingWords,
                     I.workoutProblemLine(name: "a.gpx", problem: .noStart),
                     I.workoutProblemLine(name: "a.gpx", problem: .noFigures, count: 3)]
        words += RouteWriteState.allCases.compactMap { I.importPrivacyLine($0, viewer: UnitsViewer(system: .metric, did: nil)) }
        words += found.map { "\($0.label) \($0.figure) \($0.note ?? "") \($0.routeLabel ?? "")" }
        #expect(words.allSatisfy { !$0.contains("—") && !$0.contains("–") })
    }

    /// Nothing listed or written holds a point, a point's time or a name from
    /// the file: the only times are the workouts' own starts and ends.
    @Test func nothingLeaks() throws {
        let text = try WorkoutFile.gpxText(WorkoutFileJSON.bytes("import/run.gpx"))
        #expect(text.contains("Morning run by the river"))
        var times: [Double] = []
        for file in [try WorkoutFile.parse(text: text, cal: cal),
                     try WorkoutFile.parse(bytes: WorkoutFileJSON.bytes("import/rides.fit"), cal: cal)] {
            times += file.workouts.flatMap { $0.points.compactMap(\.t) }
        }
        #expect(times.count > 1300)
        for routes in [nil, RouteVisibility.public, .private] {
            let c = list(F.run(routes), F.files(routes))
            let rows = I.importRows(F.run(routes), c.found, cal: cal)
            let own = Set(c.found.flatMap { [$0.startedAt, $0.endedAt ?? ""] })
            let printed = try String(decoding: TrackerJSON.encode(.object([
                "found": .array(c.found.map(json)), "problems": .array(c.problems.map(JSONValue.string)),
                "rows": .array(rows.map(json)),
            ])), as: UTF8.self)
            for key in ["lat", "lon", "ele", "t", "cad", "seg", "dist", "hrs"] { #expect(!printed.contains("\"\(key)\":")) }
            #expect(!printed.contains("\"points\":[") && !printed.contains("river"))
            for t in times {
                let iso = ISOTime.string(ms: t) ?? ""
                if !own.contains(iso) { #expect(!printed.contains(iso)) }
                #expect(!printed.contains(String(Int(t))))
            }
        }
    }

    /// A candidate as the JS item: every field it has.
    private func json(_ f: ImportCandidate) -> JSONValue {
        typealias J = WorkoutFileJSON
        var route = f.route?.raw
        route?["label"] = J.str(f.routeLabel)
        return .object([
            "id": .string(f.id), "fileName": .string(f.fileName), "date": .string(f.date), "day": .string(f.day),
            "time": .string(f.time), "label": .string(f.label), "figure": .string(f.figure), "note": J.str(f.note),
            "already": J.str(f.already?.rawValue), "checked": .bool(f.checked), "disabled": .bool(f.disabled),
            "summary": J.summary(f.summary), "startedAt": .string(f.startedAt), "endedAt": J.str(f.endedAt),
            "elsewhereName": J.str(f.elsewhereName), "route": route.map(JSONValue.object) ?? .null,
        ])
    }

    private func json(_ r: ImportWorkout) -> JSONValue {
        typealias J = WorkoutFileJSON
        #expect(Mirror(reflecting: r).children.compactMap(\.label)
            == ["rkey", "startedAt", "endedAt", "fields", "route", "backfill"])
        return .object(["rkey": J.str(r.rkey), "startedAt": J.str(r.startedAt), "endedAt": J.str(r.endedAt),
                        "fields": .array(r.fields), "route": r.route.map(JSONValue.object) ?? .null])
    }

    // MARK: 5.6.8 rowShape and rowIsWorkout

    @Test func rowShape() {
        func shape(_ value: JSONObject) -> ImportRowShape { I.rowShape(F.row("x", value)) }
        #expect(shape(["date": "2026-10-17", "startedAt": "2026-10-17T07:00:40.000Z", "fields": F.distance(10150)])
            == ImportRowShape(startedAt: "2026-10-17T07:00:40.000Z", date: "2026-10-17", distance: 10150))
        #expect(shape(["date": "2026-10-17", "fields": [["key": "moving", "value": 3130]]])
            == ImportRowShape(startedAt: nil, date: "2026-10-17", distance: nil))
        let none = ImportRowShape(startedAt: nil, date: nil, distance: nil)
        #expect(shape(["date": "", "startedAt": "", "fields": []]) == none && shape([:]) == none)
    }

    @Test func rowIsWorkout() {
        func same(_ startedAt: String?, _ date: String?, _ distance: Double?) -> Bool {
            I.rowIsWorkout(ImportRowShape(startedAt: startedAt, date: date, distance: distance),
                           startedAt: "2026-10-17T07:00:00.000Z", date: "2026-10-17", distance: 10199.95741026328, cal: cal)
        }
        let started: [(String, Double?, Bool)] = [
            ("2026-10-17T07:00:40.000Z", 10150, true), ("2026-10-17T07:01:30.000Z", 10200, false),
            ("2026-10-17T07:00:10.000Z", 9800, false), ("2026-10-17T07:01:00.000Z", 9999, true),
            ("2026-10-17T06:59:30.000Z", nil, true), ("2026-10-17T06:59:00.000Z", nil, true),
            ("2026-10-17T06:58:59.999Z", nil, false), ("2026-10-17T08:00:00+01:00", 10200, true), ("nope", 10200, false),
        ]
        for (start, distance, want) in started { #expect(same(start, "2026-10-17", distance) == want, "\(start)") }
        let byHand: [(String?, Double?, Bool)] = [
            ("2026-10-17", 10200, true), ("2026-10-17", 9800, false), ("2026-10-16", 10200, false),
            ("2026-10-17", nil, false), (nil, 10200, false), ("2026-10-17", 10000, true), ("2026-10-17", 9995.95, false),
        ]
        for (day, distance, want) in byHand {
            #expect(same(nil, day, distance) == want && same("", day, distance) == want, "\(day ?? "nil")")
        }
        #expect(WorkoutRoute.sameDistance(10000, 10204.0816) && !WorkoutRoute.sameDistance(10000, 10204.0817))
        #expect(!WorkoutRoute.sameDistance(0, 0) && !WorkoutRoute.sameDistance(-1, -1))
    }
}
