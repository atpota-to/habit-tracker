// Workout: `src/utils/workout.js` (docs/ios/port/09-utils-workouts-routes.md
// §2.5, §3.6, vectors §5.5; check-workouts.mjs and check-routes.mjs's last
// four groups). The trackers and rows are check-workouts.mjs's `workout`
// and `row` builders. Rows marked Node were computed by Node 22 with
// `TZ=Europe/London` from the web module (K2.1b's differential run). 5.5.8's
// "With 07" rows wait for 07's `TrackerMetrics` and 04's goals.

import Foundation
import Testing
@testable import TrackerKit

enum WorkoutFixtures {
    static let me = "did:plc:me"
    static let them = "did:plc:them"
    static let datasetNSID = "to.atpota.tracker.dataset"

    /// check-workouts.mjs's `workout(sport, { did, keys, extra, fieldExtra })`.
    static func workout(_ sport: String?, did: String = me, keys: [String]? = nil, extra: JSONObject = [:],
                        fieldExtra: [String: JSONObject] = [:]) -> TrackerRef {
        let columns = Workout.workoutColumns(Workout.sportEntry(sport ?? "run"), keys: keys).map { f -> JSONValue in
            let key = f["key"]?.stringValue ?? ""
            return .object(f.merging(fieldExtra[key] ?? [:]) { $1 })
        }
        var value: JSONObject = [
            "name": .string(Workout.getSport(sport)?.name ?? "Training"), "inputMethod": "form", "entryMode": "workout",
            "fields": .array(columns), "visibility": "public", "createdAt": "2026-09-01T09:00:00Z",
        ]
        if let sport { value["sport"] = .string(sport) }
        value.merge(extra) { $1 }
        let rkey = "3kw\(sport ?? "x")"
        return TrackerRef(uri: "at://\(did)/\(datasetNSID)/\(rkey)", rkey: rkey, collection: datasetNSID, value: value)
    }

    /// A form with the run's columns and no `entryMode` or `sport`: never a workout.
    static func plain(_ sport: String = "run") -> TrackerRef {
        var t = workout(sport)
        t.value.removeValue(forKey: "entryMode")
        t.value.removeValue(forKey: "sport")
        return t
    }

    /// check-workouts.mjs's `row(date, metres, secs, other, at)`.
    static func row(_ date: String?, _ metres: Double?, _ secs: JSONValue?, _ other: KeyValuePairs<String, JSONValue> = [:],
                    at: String = "07:00") -> EntryRef {
        var fields: [JSONValue] = []
        if let metres { fields.append(["key": "distance", "value": .int(Int(jsRound(metres * 1000)))]) }
        if let secs { fields.append(["key": "moving", "value": secs]) }
        for (key, value) in other { fields.append(["key": .string(key), "value": value]) }
        var value: JSONObject = ["fields": .array(fields)]
        if let date {
            value["date"] = .string(date)
            value["createdAt"] = .string("\(date)T\(at):00Z")
        }
        let rkey = "\(date ?? "x")-\(metres.map { jsNumberString($0) } ?? "null")-\(at)"
        return EntryRef(uri: "at://\(me)/to.atpota.tracker.entry/\(rkey)", rkey: rkey,
                        collection: "to.atpota.tracker.entry", value: value)
    }

    static let runs: [EntryRef] = [
        row("2026-09-28", 8000, 2520),
        row("2026-10-05", 21100, 6900, ["hr": 151]),
        row("2026-10-11", 6000, 1860),
        row("2026-10-12", 10200, 3130, ["hr": 148, "elevation": 85000]),
        row("2026-10-14", 5000, 1500),
        row("2026-10-14", 3000, 960, [:], at: "18:00"),
        row("2026-10-17", 9300, 2950),
    ]

    static func fields(_ row: EntryRef) -> [JSONValue] { row.value["fields"]?.arrayValue ?? [] }
}

@Suite struct WorkoutTests {
    typealias F = WorkoutFixtures
    typealias W = Workout
    /// The viewer is not the owner unless a case says so.
    let metric = UnitsViewer(system: .metric, did: WorkoutFixtures.them)
    let imperial = UnitsViewer(system: .imperial, did: WorkoutFixtures.them)

    var run: Workout.Sport { W.sportEntry("run") }
    var ride: Workout.Sport { W.sportEntry("ride") }
    var swim: Workout.Sport { W.sportEntry("swim") }
    var walk: Workout.Sport { W.sportEntry("walk") }
    var hike: Workout.Sport { W.sportEntry("hike") }
    var rowing: Workout.Sport { W.sportEntry("row") }

    private func subject(_ o: JSONObject) -> WorkoutSubject { WorkoutSubject(jsObject: o) }

    // MARK: 5.5.1 The vocabulary

    @Test func lists() {
        #expect(W.entryModes == [.generic, .workout])
        #expect(W.keys == [.distance, .moving, .elevation, .hr, .hrMax, .cadence, .calories])
        #expect(W.keys == WorkoutKey.allCases)
        #expect(W.sportIds == ["run", "ride", "swim", "walk", "hike", "row"])
        #expect(W.sportIds == SportID.allCases.map(\.rawValue))
        #expect(W.entryModes == FormEntryMode.allCases)
        #expect(W.maxMoving == 359_999)
        #expect(W.routeVisibilities == [.public, .private])
        #expect(W.sports.map(\.id) == SportID.allCases.map { Optional($0) })
    }

    @Test(.enabled(if: LexiconSet.insideRepo(), "outside a repo checkout"))
    func lexiconKnownValues() throws {
        guard let set = try LexiconSet.load() else { return }
        func known(_ v: JSONValue?) -> [String]? { v?.objectValue?["knownValues"]?.arrayValue?.compactMap(\.stringValue) }
        let record = dig(set.doc("dataset"), "defs", "main", "record", "properties")
        #expect(known(dig(record, "entryMode")) == W.entryModes.map(\.rawValue))
        #expect(known(dig(record, "sport")) == W.sportIds)
        let template = dig(set.doc("challenge"), "defs", "template", "properties")
        #expect(known(dig(template, "entryMode")) == W.entryModes.map(\.rawValue))
        #expect(known(dig(template, "sport")) == W.sportIds)
    }

    @Test func sportsTable() {
        typealias PD = Workout.PaceDistance
        struct Row {
            let id: String, label: String, name: String, noun: String, plural: String, past: String
            let figure: WorkoutFigureKind, metric: PD, imperial: PD, display: (MeasureUnit, MeasureUnit)
            let cadence: CadenceUnit?, columns: [WorkoutKey], weekly: (Double, Double)
        }
        let km = PD(unit: .km, count: 1), mi = PD(unit: .mi, count: 1)
        let rows = [
            Row(id: "run", label: "Run", name: "Running", noun: "run", plural: "runs", past: "Ran", figure: .pace,
                metric: km, imperial: mi, display: (.km, .mi), cadence: .spm, columns: [.distance, .moving, .elevation, .hr],
                weekly: (20, 12)),
            Row(id: "ride", label: "Ride", name: "Cycling", noun: "ride", plural: "rides", past: "Rode", figure: .speed,
                metric: km, imperial: mi, display: (.km, .mi), cadence: .rpm,
                columns: [.distance, .moving, .elevation, .hr, .cadence], weekly: (100, 60)),
            Row(id: "swim", label: "Swim", name: "Swimming", noun: "swim", plural: "swims", past: "Swam", figure: .pace,
                metric: PD(unit: .m, count: 100), imperial: PD(unit: .yd, count: 100), display: (.m, .yd), cadence: nil,
                columns: [.distance, .moving], weekly: (5000, 5000)),
            Row(id: "walk", label: "Walk", name: "Walking", noun: "walk", plural: "walks", past: "Walked", figure: .pace,
                metric: km, imperial: mi, display: (.km, .mi), cadence: .spm, columns: [.distance, .moving], weekly: (20, 12)),
            Row(id: "hike", label: "Hike", name: "Hiking", noun: "hike", plural: "hikes", past: "Hiked", figure: .pace,
                metric: km, imperial: mi, display: (.km, .mi), cadence: .spm, columns: [.distance, .moving, .elevation],
                weekly: (20, 12)),
            Row(id: "row", label: "Row", name: "Rowing", noun: "row", plural: "rows", past: "Rowed", figure: .pace,
                metric: PD(unit: .m, count: 500), imperial: PD(unit: .m, count: 500), display: (.m, .yd), cadence: .spm,
                columns: [.distance, .moving, .hr], weekly: (20000, 20000)),
        ]
        #expect(W.sports.count == rows.count)
        for (s, r) in zip(W.sports, rows) {
            #expect(s.id?.rawValue == r.id)
            #expect(s.known)
            #expect([s.label, s.name, s.noun, s.plural, s.past] == [r.label, r.name, r.noun, r.plural, r.past], "\(r.id)")
            #expect(s.question == "Did you \(r.noun == "swim" ? "swim" : r.noun) today?")
            #expect(s.none == "No \(r.noun) today")
            #expect(s.figure == r.figure, "\(r.id)")
            #expect(s.paceDistance[.metric] == r.metric && s.paceDistance[.imperial] == r.imperial, "\(r.id)")
            #expect(s.distanceDisplay == SportUnits(metric: r.display.0, imperial: r.display.1), "\(r.id)")
            #expect(s.cadenceUnit == r.cadence, "\(r.id)")
            #expect(s.defaultColumns == r.columns, "\(r.id)")
            #expect(s.weekly[.metric] == r.weekly.0 && s.weekly[.imperial] == r.weekly.1, "\(r.id)")
        }
        // The questions verbatim.
        #expect(W.sports.map(\.question) == ["Did you run today?", "Did you ride today?", "Did you swim today?",
                                             "Did you walk today?", "Did you hike today?", "Did you row today?"])
        let f = W.fallback
        #expect(f.id == nil && !f.known)
        #expect([f.label, f.name, f.noun, f.plural] == ["Workout", "Workout", "workout", "workouts"])
        #expect(f.past == nil)
        #expect(f.question == "Did you work out today?")
        #expect(f.none == "No workout today")
        #expect(f.figure == .pace)
        #expect(f.paceDistance[.metric] == km && f.paceDistance[.imperial] == mi)
        #expect(f.distanceDisplay == SportUnits(metric: .km, imperial: .mi))
        #expect(f.cadenceUnit == .spm)
        #expect(f.defaultColumns == [.distance, .moving])
        #expect(f.weekly[.metric] == 20 && f.weekly[.imperial] == 12)
        // units.js's sport table is workout.js's (the bench's parity group).
        for id in ["swim", "row"] {
            #expect(Units.sportDistanceUnits[id] == W.sportEntry(id).distanceDisplay, "\(id)")
        }
        #expect(Set(Units.sportDistanceUnits.keys) == ["swim", "row"])
        for s in W.sports where !["swim", "row"].contains(s.id?.rawValue ?? "") {
            #expect(s.distanceDisplay == SportUnits(metric: .km, imperial: .mi))
        }
    }

    @Test func fieldsTable() {
        let want: [(WorkoutKey, String, FieldType, MeasureDimension?, String?, Int)] = [
            (.distance, "Distance", .number, .distance, "m", 3), (.moving, "Moving time", .duration, nil, "s", 0),
            (.elevation, "Elevation gain", .number, .elevation, "m", 3), (.hr, "Average heart rate", .number, nil, "bpm", 0),
            (.hrMax, "Maximum heart rate", .number, nil, "bpm", 0), (.cadence, "Cadence", .number, nil, nil, 0),
            (.calories, "Calories", .number, nil, "kcal", 0),
        ]
        #expect(W.fields.count == 7)
        for (f, w) in zip(W.fields, want) {
            #expect(f.key == w.0 && f.label == w.1 && f.type == w.2 && f.dimension == w.3 && f.unit == w.4 && f.scale == w.5)
        }
        #expect(W.fields[5].record == ["key": "cadence", "label": "Cadence", "type": "number", "unit": .null, "scale": 0])
        #expect(W.fields[0].record == ["key": "distance", "label": "Distance", "type": "number", "dimension": "distance",
                                       "unit": "m", "scale": 3])
    }

    @Test func isSportAndGetSport() {
        #expect(W.isSport("run"))
        for id: String? in ["Run", " run", "kayak", nil, "constructor", "__proto__", "toString", ""] {
            #expect(!W.isSport(id), "\(String(describing: id))")
        }
        #expect(W.getSport("row")?.id == .row)
        for id: String? in ["kayak", "constructor", "", nil] {
            #expect(W.getSport(id) == nil)
        }
        #expect(W.sportEntry("kayak") == W.fallback)
        #expect(W.sportEntry(nil) == W.fallback)
    }

    @Test func countWords() {
        #expect(W.countWords(3, run, locale: Units.enUS) == "3 runs")
        #expect(W.countWords(1, ride, locale: Units.enUS) == "1 ride")
        #expect(W.countWords(0, swim, locale: Units.enUS) == "0 swims")
        #expect(W.countWords(1200, rowing, locale: Units.enUS) == "1,200 rows")
        #expect(W.countWords(2, W.sportEntry("kayak"), locale: Units.enUS) == "2 workouts")
        #expect(W.countWords(1.5, run, locale: Units.enUS) == "2 runs")
        #expect(W.countWords(0.4, run, locale: Units.enUS) == "0 runs")
        #expect(W.countWords(-3, run, locale: Units.enUS) == "0 runs")
        #expect(W.countWords(jsNumber(string: "7"), hike, locale: Units.enUS) == "7 hikes")
        #expect(W.countWords(nil, run, locale: Units.enUS) == "0 runs")
        #expect(W.countWords(.nan, walk, locale: Units.enUS) == "0 walks")
        #expect(W.countWords(2.5, run, locale: Units.enUS) == "3 runs")
        #expect(W.countWords(1, W.fallback, locale: Units.enUS) == "1 workout")
        #expect(W.countWords(1e6, run, locale: Units.enUS) == "1,000,000 runs")
        // Node.
        #expect(W.countWords(-0.4, run, locale: Units.enUS) == "0 runs")
        #expect(W.countWords(.infinity, run, locale: Units.enUS) == "∞ runs")
        #expect(W.countWords(0.5, run, locale: Units.enUS) == "1 run")
        // As the reader writes a number.
        #expect(W.countWords(20_000, swim, locale: Locale(identifier: "de_DE")) == "20.000 swims")
    }

    // MARK: 5.5.2 The holder

    @Test func isWorkoutOverSubjects() {
        let rows: [(JSONObject, Bool)] = [
            (["uri": "at://x", "value": ["entryMode": "workout", "sport": "run"]], true),
            (["entryMode": "workout", "sport": "run"], true),
            (["substrate": "dataset", "config": ["entryMode": "workout", "sport": "swim"]], true),
            (["substrate": "dataset", "config": ["entryMode": "generic"], "entryMode": "workout"], false),
            (["substrate": "dataset", "config": ["sport": "run"], "entryMode": "workout"], true),
            (["substrate": "game", "value": ["entryMode": "workout"]], false),
            (["substrate": "number", "entryMode": "workout"], false),
            (["substrate": "dataset", "value": ["entryMode": "workout"]], true),
            (["substrate": "", "value": ["entryMode": "workout"]], true),
            (["value": ["entryMode": "generic"]], false),
            (["value": ["entryMode": "Workout"]], false),
            (["value": [], "entryMode": "workout"], true),
            (["value": .null, "entryMode": "workout"], true),
            (["config": ["entryMode": .null], "entryMode": "workout"], false),
            // Node: a substrate that isn't a string is said when truthy.
            (["substrate": 5, "entryMode": "workout"], false),
            (["substrate": ["dataset"], "entryMode": "workout"], false),
            (["substrate": [], "entryMode": "workout"], false),
            (["substrate": [:], "entryMode": "workout"], false),
            (["substrate": 0, "entryMode": "workout"], true),
            (["substrate": false, "entryMode": "workout"], true),
            (["substrate": .null, "entryMode": "workout"], true),
        ]
        for (o, want) in rows {
            #expect(W.isWorkout(subject(o)) == want, "\(o)")
        }
        #expect(!W.isWorkout(nil as WorkoutSubject?))
        #expect(!W.isWorkout(nil as TrackerRef?))
        #expect(W.isWorkout(F.workout("run")))
        #expect(!W.isWorkout(F.plain()))
        #expect(WorkoutSubject(F.workout("run")).substrate == "dataset")
        #expect(WorkoutSubject(F.workout("run")).uri == "at://did:plc:me/to.atpota.tracker.dataset/3kwrun")
        // A record in another collection says its substrate.
        let number = TrackerRef(uri: "at://x/to.atpota.tracker.number/1", rkey: "1", collection: "to.atpota.tracker.number",
                                value: ["entryMode": "workout"])
        #expect(!W.isWorkout(number))
        #expect(W.isWorkout(subject(["value": ["entryMode": "workout"]]).readingSport("ride")))
        #expect(W.sportOf(subject(["value": ["entryMode": "workout", "sport": "run"]]).readingSport("ride"))?.id == .ride)
    }

    @Test func sportOfAndStored() {
        func withSport(_ s: JSONValue?) -> TrackerRef {
            var t = F.workout("run")
            t.value["sport"] = s
            return t
        }
        #expect(W.sportOf(withSport("ride"))?.id == .ride)
        for s: JSONValue? in ["kayak", nil, "Run", " run "] {
            #expect(W.sportOf(withSport(s)) == W.fallback, "\(String(describing: s))")
        }
        #expect(W.sportOf(F.plain()) == nil)
        #expect(W.sportEntry(of: F.plain()) == W.fallback)
        #expect(W.sportEntry(of: withSport("swim")).id == .swim)
        #expect(W.storedSportOf(withSport("ride")) == "ride")
        #expect(W.storedSportOf(withSport(" kayak ")) == "kayak")
        #expect(W.storedSportOf(withSport("   ")) == nil)
        #expect(W.storedSportOf(withSport(5)) == nil)
        #expect(W.storedSportOf(withSport(nil)) == nil)
        var plain = F.plain()
        plain.value["sport"] = "run"
        #expect(W.storedSportOf(plain) == nil)
    }

    // MARK: 5.5.3 The columns

    @Test func columns() {
        #expect(W.isWorkoutKey("distance") && W.isWorkoutKey("hrMax"))
        for k: String? in ["HR", "value", nil, "constructor"] { #expect(!W.isWorkoutKey(k)) }
        for s in W.sports + [W.fallback] {
            #expect(W.columnsOffered(s) == (s.id == .swim ? W.keys.filter { $0 != .cadence } : W.keys), "\(s.label)")
        }
        let cadence = [run, ride, swim, walk, hike, rowing, W.fallback].map { W.workoutField("cadence", $0)?["unit"]?.stringValue }
        #expect(cadence == ["spm", "rpm", nil, "spm", "spm", "spm", "spm"])
        #expect(W.workoutField("cadence", swim) == nil)
        #expect(W.workoutField("nope", run) == nil)
        #expect(W.workoutField(nil, run) == nil)
        #expect(W.workoutColumns(run) == [
            ["key": "distance", "label": "Distance", "type": "number", "dimension": "distance", "unit": "m", "scale": 3],
            ["key": "moving", "label": "Moving time", "type": "duration", "unit": "s", "scale": 0],
            ["key": "elevation", "label": "Elevation gain", "type": "number", "dimension": "elevation", "unit": "m", "scale": 3],
            ["key": "hr", "label": "Average heart rate", "type": "number", "unit": "bpm", "scale": 0],
        ])
        #expect(W.workoutColumns(ride).last == ["key": "cadence", "label": "Cadence", "type": "number", "unit": "rpm", "scale": 0])
        let picked = W.workoutColumns(ride, keys: ["calories", "distance", "nope", "cadence"])
        #expect(picked.compactMap { $0["key"]?.stringValue } == ["distance", "cadence", "calories"])
        #expect(picked[1]["unit"] == "rpm")
        #expect(W.workoutColumns(run, keys: []) == [])
        #expect(W.workoutColumns(swim, keys: ["cadence", "hr"]).compactMap { $0["key"]?.stringValue } == ["hr"])
        #expect(W.workoutColumns(swim).compactMap { $0["key"]?.stringValue } == ["distance", "moving"])
    }

    @Test func orderedColumns() {
        let rideCols = W.workoutColumns(ride, keys: ["calories", "hr", "distance"]).reversed().map { JSONValue.object($0) }
        let fields: [JSONValue] = rideCols + [["key": "gear", "label": "Gear", "type": "text"], .null, "x",
                                              ["key": "distance", "label": "Dup", "type": "number"]]
        func keyLabels(_ cols: [JSONObject]) -> [String] {
            cols.map { "\($0["key"]?.stringValue ?? ""):\($0["label"]?.stringValue ?? "")" }
        }
        let workout = F.workout("ride", extra: ["fields": .array(fields)])
        #expect(keyLabels(W.orderedColumns(workout)) == ["distance:Distance", "hr:Average heart rate", "calories:Calories", "gear:Gear"])
        let plain = F.plain("ride")
        var plainWith = plain
        plainWith.value["fields"] = .array(fields)
        #expect(keyLabels(W.orderedColumns(plainWith)) == ["calories:Calories", "hr:Average heart rate", "distance:Distance",
                                                           "gear:Gear", "distance:Dup"])
        var none = F.workout("run")
        none.value.removeValue(forKey: "fields")
        #expect(W.orderedColumns(none) == [])
        #expect(W.orderedColumns(nil as TrackerRef?) == [])
    }

    @Test func movingField() {
        let t = F.workout("run")
        #expect(W.isMovingField(t, ["key": "moving", "type": "duration"]))
        #expect(!W.isMovingField(t, ["key": "moving"]))
        #expect(!W.isMovingField(t, ["key": "moving", "type": "number"]))
        #expect(!W.isMovingField(t, ["key": "moving", "type": ""]))
        #expect(!W.isMovingField(F.plain(), ["key": "moving", "type": "duration"]))
        #expect(!W.isMovingField(t, nil))
        #expect(!W.isMovingField(t, ["key": "distance", "type": "duration"]))
    }

    // MARK: 5.5.4 Moving time

    @Test func timeUnitSeconds() {
        for w in ["min", "m", " Mins ", "min."] { #expect(W.timeUnitSeconds(w) == 60, "\(w)") }
        #expect(W.timeUnitSeconds("MIN..") == nil)
        for w in ["hrs.", "h", "H", "hour", "hours", "h."] { #expect(W.timeUnitSeconds(w) == 3600, "\(w)") }
        for w in ["s", "sec", "secs", "second", "seconds"] { #expect(W.timeUnitSeconds(w) == 1, "\(w)") }
        for w: String? in ["ms", "", nil, "km", "laps", ".", "5"] { #expect(W.timeUnitSeconds(w) == nil, "\(String(describing: w))") }
        // Node: the Kelvin sign lowercases to "k", which is no unit.
        #expect(W.timeUnitSeconds("\u{212A}") == nil)
        func col(_ unit: JSONValue?) -> JSONObject {
            var c: JSONObject = ["key": "moving", "type": "duration"]
            c["unit"] = unit
            return c
        }
        #expect(W.movingUnitSeconds(col("s")) == 1)
        #expect(W.movingUnitSeconds(col("min")) == 60)
        #expect(W.movingUnitSeconds(col("m")) == 60)
        #expect(W.movingUnitSeconds(col("")) == 1)
        #expect(W.movingUnitSeconds(col("laps")) == 1)
        #expect(W.movingUnitSeconds(col(nil)) == 1)
        #expect(W.movingUnitSeconds(nil) == 1)
        #expect(W.movingUnitSeconds(col("Hours")) == 3600)
        // Node: String(x) of a unit that isn't a string.
        #expect(W.movingUnitSeconds(col(["min"])) == 60)
        #expect(W.movingUnitSeconds(col(.null)) == 1)
    }

    @Test func parseMovingReads() {
        let reads: [(String, Int)] = [
            ("52", 3120), ("52.5", 3150), ("5:30", 330), ("05:30", 330), ("52:10", 3130), ("1:02:05", 3725),
            ("1:2:5", 3725), ("0:45", 45), (" 52:10 ", 3130), ("1h 05m", 3900), ("1h", 3600), ("52 min", 3120),
            ("45s", 45), ("1 hour 2 minutes 5 seconds", 3725), ("90m", 5400), ("1.5h", 5400), ("2:00:00", 7200),
            ("0.5", 30), ("0.01", 1), ("1h5m", 3900), ("1 h", 3600), ("1hr 30min", 5400), ("1.25 hours", 4500),
            ("2h 0.5m", 7230), ("0.6s", 1), ("99:59:59", 359_999), ("5999", 359_940), ("5999.99", 359_999),
            ("0:0:1", 1), ("00:00:30", 30), ("1H 2M", 3720), ("1h 2m 3s", 3723), ("61m", 3660), ("1m 61s", 121),
            ("3600s", 3600), ("359999s", 359_999), ("1:2", 62), ("12:3", 723), ("0:59:59", 3599), ("99:59", 5999),
            ("5:30:00 ", 19800),
            // The JS's number inputs, as their String(n).
            ("3130", 187_800),
            // Node: JS white space between a number and its word, and between parts.
            ("1\u{00A0}h", 3600), ("1h\u{3000} 5m", 3900), ("1 HOUR", 3600),
        ]
        for (text, secs) in reads { #expect(W.parseMoving(text) == secs, "\(text)") }
    }

    @Test func parseMovingRefuses() {
        let refused: [String?] = [
            "0.008", "0.4s", "H", "360000s", "52.", ".5", "+52", "1e2", "1:60", "100:00", "1 h 2", "", "   ", nil, "0",
            "0:00", "-5", "-5:00", "5:75", "1:75:00", "5:", ":30", "1:2:3:4", "abc", "5 km", "10m 1h", "1h 1h",
            "100:00:00", "6000", "Infinity", "52,10", "5::30", "1h 30", "h1", "1 hour hour", "m", "1ms", "1h2", "0h",
            "0m 0s", "-1",
            // Node: digits and letters outside ASCII are neither.
            "\u{0665} min", "1\u{FF28}", "99999999999999999999999h",
        ]
        for text in refused { #expect(W.parseMoving(text) == nil, "\(String(describing: text))") }
    }

    @Test func movingTextAndClock() {
        let rows: [(Double?, String)] = [
            (3130, "52:10"), (330, "5:30"), (3725, "1:02:05"), (59.6, "1:00"), (59.4, "0:59"), (1, "0:01"), (60, "1:00"),
            (3599, "59:59"), (3600, "1:00:00"), (359_999, "99:59:59"), (360_000, "100:00:00"), (86399, "23:59:59"),
            (0, ""), (nil, ""), (-5, ""),
        ]
        for (s, text) in rows { #expect(W.movingText(s) == text, "\(String(describing: s))") }
        // 04's parseClock, as parseMoving relies on it.
        #expect(DurationText.parseClock("5:30") == 330)
        #expect(DurationText.parseClock("5") == 300)
        #expect(DurationText.parseClock("5:30 /km") == nil)
        #expect(DurationText.parseClock("0") == nil)
        #expect(DurationText.parseClock("52.5") == 3150)
        for t in ["1:02:05", "1:2:5", "01:02:05"] { #expect(DurationText.parseClock(t) == 3725) }
        #expect(DurationText.parseClock("5:60") == nil)
        #expect(DurationText.parseClock("60:00") == 3600)
        #expect(DurationText.parseClock("100:00:00") == 360_000)
        #expect(DurationText.parseClock("1:60:00") == nil)
    }

    // MARK: 5.5.5 Pace and speed

    @Test func paceDistanceAndUnitText() {
        for s in [run, ride, walk, hike, W.fallback] {
            #expect(W.paceDistance(s, system: .metric) == Workout.PaceDistance(unit: .km, count: 1))
            #expect(W.paceDistance(s, system: .imperial) == Workout.PaceDistance(unit: .mi, count: 1))
            #expect(W.paceUnitText(s, system: .metric) == "/km")
            #expect(W.paceUnitText(s, system: .imperial) == "/mi")
        }
        #expect(W.paceDistance(swim, system: .metric) == Workout.PaceDistance(unit: .m, count: 100))
        #expect(W.paceDistance(swim, system: .imperial) == Workout.PaceDistance(unit: .yd, count: 100))
        #expect(W.paceUnitText(swim, system: .metric) == "/100 m")
        #expect(W.paceUnitText(swim, system: .imperial) == "/100 yd")
        for sys in [UnitSystem.metric, .imperial] {
            #expect(W.paceDistance(rowing, system: sys) == Workout.PaceDistance(unit: .m, count: 500))
            #expect(W.paceUnitText(rowing, system: sys) == "/500 m")
        }
        // An omitted system is the viewer's; an invalid one metric (the caller's `?? .metric`).
        #expect(W.paceDistance(run, system: imperial.system) == Workout.PaceDistance(unit: .mi, count: 1))
        #expect(W.paceUnitText(swim, system: imperial.system) == "/100 yd")
        #expect(W.weeklyDistanceGoal(run, system: imperial.system)["targetValue"] == 19_312_128)
        #expect(W.paceDistance(run, system: UnitSystem(rawValue: "null") ?? .metric) == Workout.PaceDistance(unit: .km, count: 1))
        #expect(W.weeklyDistanceGoal(run, system: UnitSystem(rawValue: "") ?? .metric)["targetValue"] == 20_000_000)
        // A form that isn't a workout reads per km or mi (the fallback's).
        #expect(W.paceDistance(W.sportEntry(of: F.plain()), system: .metric) == Workout.PaceDistance(unit: .km, count: 1))
    }

    @Test func paceOf() {
        for s in [run, ride, walk, hike, W.fallback] {
            #expect(W.paceOf(seconds: 3130, metres: 10200, sport: s, system: .metric) == "5:07 /km")
            #expect(W.paceOf(seconds: 3130, metres: 10200, sport: s, system: .imperial) == "8:14 /mi")
        }
        #expect(W.paceOf(seconds: 3130, metres: 10200, sport: swim, system: .metric) == "0:31 /100 m")
        #expect(W.paceOf(seconds: 3130, metres: 10200, sport: swim, system: .imperial) == "0:28 /100 yd")
        #expect(W.paceOf(seconds: 3130, metres: 10200, sport: rowing, system: .metric) == "2:33 /500 m")
        #expect(W.paceOf(seconds: 3130, metres: 10200, sport: rowing, system: .imperial) == "2:33 /500 m")
        #expect(W.paceOf(seconds: 1680, metres: 1500, sport: swim, system: .metric) == "1:52 /100 m")
        #expect(W.paceOf(seconds: 1680, metres: 1500, sport: swim, system: .imperial) == "1:42 /100 yd")
        #expect(W.paceOf(seconds: 1680, metres: 1500, sport: swim, system: .metric, bare: true) == "1:52")
        #expect(W.paceOf(seconds: 1250, metres: 5000, sport: rowing, system: .metric) == "2:05 /500 m")
        #expect(W.paceOf(seconds: 1250, metres: 5000, sport: rowing, system: .imperial) == "2:05 /500 m")
        for (s, m) in [(0.0, 1000.0), (100, 0), (-100, 1000)] {
            #expect(W.paceOf(seconds: s, metres: m, system: .metric) == "")
        }
        #expect(W.paceOf(seconds: nil, metres: 1000, system: .metric) == "")
        #expect(W.paceOf(seconds: 1000, metres: nil, system: .metric) == "")
        #expect(W.paceOf(seconds: 299.5, metres: 1000, system: .metric) == "5:00 /km")
        #expect(W.paceOf(seconds: 299.4, metres: 1000, system: .metric) == "4:59 /km")
        #expect(W.paceOf(seconds: 3599.6, metres: 1000, system: .metric) == "1:00:00 /km")
        #expect(W.paceOf(seconds: 36000, metres: 1000, system: .metric) == "10:00:00 /km")
    }

    @Test func speedOf() {
        #expect(W.speedOf(seconds: 3600, metres: 24300, system: .metric) == "24.3 km/h")
        #expect(W.speedOf(seconds: 3600, metres: 24300, system: .imperial) == "15.1 mph")
        #expect(W.speedOf(seconds: 3600, metres: 24300, system: .metric, bare: true) == "24.3")
        #expect(W.speedOf(seconds: 3600, metres: 30000, system: .metric, trim: true) == "30 km/h")
        #expect(W.speedOf(seconds: 3600, metres: 30000, system: .metric) == "30.0 km/h")
        #expect(W.speedOf(seconds: 3540, metres: 25123.45, system: .metric) == "25.5 km/h")
        #expect(W.speedOf(seconds: 0, metres: 1000, system: .metric) == "")
        #expect(W.speedOf(seconds: 3600, metres: nil, system: .metric) == "")
        #expect(W.speedOf(seconds: nil, metres: 1000, system: .metric) == "")
        // Zero metres is a speed.
        #expect(W.speedOf(seconds: 3600, metres: 0, system: .metric) == "0.0 km/h")
    }

    // MARK: 5.5.6 Reading a row

    private func figure(_ t: TrackerRef, _ r: EntryRef, _ system: UnitSystem? = nil, owner: Bool? = nil,
                        viewer: UnitsViewer? = nil, locale: Locale = Units.enUS) -> String? {
        W.rowFigure(t, r, system: system, owner: owner, locale: locale, viewer: viewer ?? metric)
    }

    @Test func rowReadingOfTheRun() throws {
        let t = F.workout("run")
        let r = F.row("2026-10-12", 10200, 3130, ["hr": 148, "elevation": 85000])
        let m = try #require(W.rowReading(t, r, system: .metric, viewer: metric))
        #expect(m.distance == 10200)
        #expect(m.moving == 3130)
        #expect(m.figure == .pace)
        #expect(m.distanceText == "10.2 km")
        #expect(m.movingText == "52:10")
        #expect(m.figureText == "5:07 /km")
        #expect(m.others == [Workout.ReadingOther(key: .elevation, label: "Elevation gain", text: "85 m"),
                             Workout.ReadingOther(key: .hr, label: "Average heart rate", text: "148 bpm")])
        #expect(m.text == "10.2 km · 52:10 · 5:07 /km")
        let i = try #require(W.rowReading(t, r, system: .imperial, viewer: metric))
        #expect(i.distanceText == "6.34 mi")
        #expect(i.figureText == "8:14 /mi")
        #expect(i.others.map(\.text) == ["279 ft", "148 bpm"])
        #expect(i.text == "6.34 mi · 52:10 · 8:14 /mi")
        // The fields array reads the same; no system is the viewer's.
        #expect(W.rowReading(t, fields: F.fields(r), system: .metric, viewer: metric) == m)
        #expect(W.rowReading(t, fields: F.fields(r), viewer: imperial) == i)
        #expect(W.rowReading(WorkoutSubject(t), fields: F.fields(r), viewer: metric) == m)
    }

    @Test func rowFigureEverySport() {
        let pairs: [(TrackerRef, EntryRef, String, String)] = [
            (F.workout("run"), F.row("2026-10-12", 10000, 3000), "10 km · 50:00 · 5:00 /km", "6.21 mi · 50:00 · 8:03 /mi"),
            (F.workout("ride"), F.row("2026-10-12", 24300, 3600), "24.3 km · 1:00:00 · 24.3 km/h", "15.1 mi · 1:00:00 · 15.1 mph"),
            (F.workout("swim"), F.row("2026-10-12", 1500, 1680), "1,500 m · 28:00 · 1:52 /100 m", "1,640 yd · 28:00 · 1:42 /100 yd"),
            (F.workout("row"), F.row("2026-10-12", 5000, 1250), "5,000 m · 20:50 · 2:05 /500 m", "5,468 yd · 20:50 · 2:05 /500 m"),
        ]
        for (t, r, m, i) in pairs {
            #expect(figure(t, r, .metric) == m)
            #expect(figure(t, r, .imperial) == i)
        }
        #expect(figure(F.workout("walk"), F.row("2026-10-12", 4000, 2700), .metric) == "4 km · 45:00 · 11:15 /km")
        #expect(figure(F.workout("hike"), F.row("2026-10-12", 15300, 16200), .imperial) == "9.51 mi · 4:30:00 · 28:24 /mi")
        #expect(figure(F.workout("kayak"), F.row("2026-10-12", 10200, 3130), .metric) == "10.2 km · 52:10 · 5:07 /km")
    }

    @Test func rowFigureHalvesAndOthers() {
        let t = F.workout("run")
        #expect(figure(t, F.row("d", 10200, nil), .metric) == "10.2 km")
        #expect(figure(t, F.row("d", nil, 3130), .metric) == "52:10")
        #expect(figure(t, F.row("d", 0, 3130), .metric) == "0 km · 52:10")
        #expect(figure(t, F.row("d", 10200, 0), .metric) == "10.2 km")
        #expect(figure(t, F.row("d", 0.0004, 1), .metric) == "0 km · 0:01")
        #expect(figure(t, F.row("d", nil, nil, ["hr": 148, "calories": 420]), .metric)
            == "Average heart rate 148 bpm · Calories 420 kcal")
        let all = F.workout("ride", keys: W.keys.map(\.rawValue))
        let others: KeyValuePairs<String, JSONValue> = ["elevation": 120_500, "hr": 140, "hrMax": 171, "cadence": 88, "calories": 650]
        #expect(figure(all, F.row("d", nil, nil, others), .metric)
            == "Elevation gain 121 m · Average heart rate 140 bpm · Maximum heart rate 171 bpm · Cadence 88 rpm · Calories 650 kcal")
        let full = F.row("d", 24300, 3600, ["elevation": 120_500, "hr": 140.4, "hrMax": 171, "cadence": 88, "calories": 650])
        let read = W.rowReading(all, full, system: .imperial, viewer: metric)
        #expect(read?.others.map(\.text) == ["395 ft", "140.4 bpm", "171 bpm", "88 rpm", "650 kcal"])
        let hr1 = F.workout("run", fieldExtra: ["hr": ["scale": 1]])
        #expect(figure(hr1, F.row("d", nil, nil, ["hr": 1484]), .metric) == "Average heart rate 148.4 bpm")
        #expect(figure(t, F.row("d", nil, nil, ["hr": 148.456]), .metric) == "Average heart rate 148.46 bpm")
        let blank = F.workout("run", keys: ["distance", "moving", "calories"], fieldExtra: ["calories": ["unit": ""]])
        #expect(figure(blank, F.row("d", nil, nil, ["calories": 1234]), .metric) == "Calories 1,234")
        // A column with no measure is grouped as the reader writes a number (format.js#formatNum); a distance never is.
        let german = Locale(identifier: "de_DE")
        #expect(figure(t, F.row("d", nil, nil, ["calories": 1234]), .metric, locale: german) == "Calories 1.234 kcal")
        #expect(figure(F.workout("swim"), F.row("d", 1500, nil, ["calories": 1234]), .metric, locale: german) == "1,500 m")
    }

    @Test func rowFigureValues() {
        let t = F.workout("run")
        func fields(_ items: [JSONValue]) -> String? { W.rowFigure(t, fields: items, system: .metric, locale: Units.enUS, viewer: metric) }
        #expect(fields([["key": "distance", "value": "10200000"], ["key": "moving", "value": "3130"]]) == "10.2 km · 52:10 · 5:07 /km")
        #expect(fields([["key": "distance", "value": "x"]]) == "")
        #expect(fields([["key": "moving", "value": .null]]) == "")
        #expect(fields([["key": "hr", "text": "150"]]) == "")
        #expect(fields([["key": "distance", "value": 5_000_000], ["key": "distance", "value": 9_000_000]]) == "5 km")
        #expect(fields([]) == "")
        #expect(W.rowFigure(F.plain(), fields: [["key": "distance", "value": 5_000_000]], locale: Units.enUS, viewer: metric) == nil)
    }

    @Test func rowFigureColumns() {
        let r = F.row("d", 10200, 52)
        let minutes = F.workout("run", fieldExtra: ["moving": ["unit": "min"]])
        #expect(figure(minutes, r, .metric) == "10.2 km · 52:00 · 5:06 /km")
        let hours = F.workout("run", fieldExtra: ["moving": ["unit": "h", "scale": 2]])
        #expect(figure(hours, F.row("d", 10200, 87), .metric) == "10.2 km · 52:12 · 5:07 /km")
        let distanceOnly = F.workout("run", keys: ["distance"])
        #expect(figure(distanceOnly, F.row("d", 10200, 3130), .metric) == "10.2 km · 52:10 · 5:07 /km")
        let pinned = F.workout("run", fieldExtra: ["distance": ["unitOverride": "mi"]])
        let row = F.row("d", 10200, 3130)
        #expect(figure(pinned, row, .metric, owner: true) == "6.34 mi · 52:10 · 5:07 /km")
        #expect(figure(pinned, row, .metric, viewer: UnitsViewer(system: .metric, did: F.me)) == "6.34 mi · 52:10 · 5:07 /km")
        #expect(figure(pinned, row, .metric) == "10.2 km · 52:10 · 5:07 /km")
        #expect(figure(pinned, row, .metric, owner: false, viewer: UnitsViewer(system: .metric, did: F.me))
            == "10.2 km · 52:10 · 5:07 /km")
        #expect(figure(F.workout("run"), F.row("d", 10050, 3000), .metric) == "10.05 km · 50:00 · 4:59 /km")
        #expect(figure(F.workout("run"), F.row("d", 1005, 300), .metric) == "1.01 km · 5:00 · 4:59 /km")
    }

    @Test func rowDistance() {
        #expect(W.rowDistance(fields: [["key": "distance", "value": 10_200_000]]) == 10200)
        #expect(W.rowDistance(fields: [["key": "distance", "value": "10200000"]]) == 10200)
        #expect(W.rowDistance(fields: [["key": "distance", "value": 0]]) == 0)
        #expect(W.rowDistance(fields: []) == nil)
        #expect(W.rowDistance(fields: [["key": "distance", "value": "x"]]) == nil)
        #expect(W.rowDistance(fields: [["key": "distance", "value": .null]]) == nil)
        #expect(W.rowDistance(fields: [["key": "distance", "text": "10"]]) == nil)
        #expect(W.rowDistance(fields: [["key": "distance", "value": 5_000_000], ["key": "distance", "value": 9_000_000]]) == 5000)
        #expect(W.rowDistance(fields: [["key": "moving", "value": 3130]]) == nil)
        #expect(W.rowDistance(fields: [["key": "distance", "value": 1_020_000]]) == 1020)
        #expect(W.rowDistance(fields: [["key": "distance", "value": []]]) == 0)
        #expect(W.rowDistance(fields: [["key": "distance", "value": ""]]) == 0)
        #expect(W.rowDistance(fields: [["key": "distance", "value": true]]) == 0.001)
        // Always scale 3, whatever the column says, and on any sport.
        let scale2 = F.workout("run", fieldExtra: ["distance": ["scale": 2]])
        #expect(W.rowReading(scale2, fields: [["key": "distance", "value": 1_020_000]], viewer: metric)?.distance == 1020)
        #expect(W.rowReading(F.workout("swim"), fields: [["key": "distance", "value": 10_200_000]], viewer: metric)?.distance == 10200)
    }

    // MARK: 5.5.7 Bests

    @Test func bests() throws {
        let t = F.workout("run")
        let m = try #require(W.workoutBests(t, F.runs, system: .metric, viewer: metric))
        #expect(m.longest?.metres == 21100)
        #expect(m.longest?.text == "21.1 km")
        #expect(m.longest?.date == "2026-10-05")
        #expect(m.longest?.entry == F.runs[1])
        #expect(m.fastest?.figure == .pace)
        #expect(m.fastest?.text == "5:00 /km")
        #expect(m.fastest?.date == "2026-10-14")
        #expect(m.fastest?.entry == F.runs[4])
        let i = try #require(W.workoutBests(t, F.runs, system: .imperial, viewer: metric))
        #expect(i.longest?.text == "13.11 mi")
        #expect(i.fastest?.text == "8:03 /mi")
        let rides = [F.row("2026-10-12", 24300, 3600), F.row("2026-10-13", 30000, 3600)]
        #expect(W.workoutBests(F.workout("ride"), rides, system: .imperial, viewer: metric)?.fastest?.text == "18.6 mph")
        let equal = [F.row("2026-10-01", 5000, 1500), F.row("2026-10-02", 5000, 1500)]
        let e = try #require(W.workoutBests(t, equal, viewer: metric))
        #expect(e.longest?.date == "2026-10-01" && e.fastest?.date == "2026-10-01")
        #expect(W.workoutBests(t, [], viewer: metric) == Workout.Bests(longest: nil, fastest: nil))
        #expect(W.workoutBests(F.plain(), F.runs, viewer: metric) == nil)
        let half = try #require(W.workoutBests(t, [F.row("2026-10-01", 5000, nil)], system: .metric, viewer: metric))
        #expect(half.longest?.text == "5 km")
        #expect(half.fastest == nil)
        let undated = try #require(W.workoutBests(t, [F.row(nil, 5000, 1500)], viewer: metric))
        #expect(undated.longest != nil && undated.longest?.date == nil)
    }

    // MARK: 5.5.8 Metrics and the weekly goal

    @Test func defaultMetrics() {
        let r = W.defaultMetrics(run)
        #expect(r == [
            ["key": "this-weeks-distance", "label": "This week\u{2019}s distance", "basis": "field", "field": "distance",
             "aggregation": "sum", "period": "week"],
            ["key": "pace-this-month", "label": "Pace this month", "basis": "ratio", "field": "moving", "over": "distance",
             "aggregation": "sum", "period": "month"],
            ["key": "longest-run", "label": "Longest run", "basis": "field", "field": "distance", "aggregation": "max",
             "period": "all"],
            ["key": "runs-this-week", "label": "Runs this week", "basis": "count", "aggregation": "count", "period": "week"],
        ])
        let d = W.defaultMetrics(ride)
        #expect(d[1] == ["key": "speed-this-month", "label": "Speed this month", "basis": "ratio", "field": "distance",
                         "over": "moving", "aggregation": "sum", "period": "month"])
        #expect(d[2]["key"] == "longest-ride" && d[3]["key"] == "rides-this-week")
        for (s, label) in [(swim, "Swims this week"), (walk, "Walks this week"), (hike, "Hikes this week"), (rowing, "Rows this week")] {
            let m = W.defaultMetrics(s)
            #expect(m[1]["key"] == "pace-this-month")
            #expect(m[2]["key"] == .string("longest-\(s.noun)") && m[2]["label"] == .string("Longest \(s.noun)"))
            #expect(m[3]["key"] == .string("\(s.plural)-this-week") && m[3]["label"] == .string(label))
        }
        let f = W.defaultMetrics(W.fallback)
        #expect(f[2]["key"] == "longest-workout" && f[2]["label"] == "Longest workout")
        #expect(f[3]["key"] == "workouts-this-week" && f[3]["label"] == "Workouts this week")
    }

    private func labels(_ list: [JSONValue]) -> [String] { list.map { $0.objectValue?["label"]?.stringValue ?? "?" } }
    private func keys(_ list: [JSONValue]) -> [String] { list.map { $0.objectValue?["key"]?.stringValue ?? "?" } }

    @Test func metricsForSport() {
        var defaults = W.defaultMetrics(run).map { JSONValue.object($0) }
        var longest = W.defaultMetrics(run)[2]
        longest["goal"] = ["type": "reach", "targetValue": 21_097_000]
        defaults[2] = .object(longest)
        var mine = W.defaultMetrics(run)[0]
        mine["key"] = "k"
        mine["label"] = "My week"
        let out = W.metricsForSport(defaults + [.object(mine)], from: run, to: ride)
        #expect(labels(out) == ["This week\u{2019}s distance", "Speed this month", "Longest run", "Rides this week", "My week"])
        #expect(keys(out) == ["this-weeks-distance", "pace-this-month", "longest-run", "runs-this-week", "k"])
        #expect(out[1].objectValue?["field"] == "distance" && out[1].objectValue?["over"] == "moving")
        #expect(out[2] == .object(longest))
        #expect(out[4] == .object(mine))
        let untouched = W.defaultMetrics(run).map { JSONValue.object($0) }
        let toRide = W.metricsForSport(untouched, from: run, to: ride)
        #expect(labels(toRide)[2] == "Longest ride" && keys(toRide)[2] == "longest-run")
        let rideDefaults = W.defaultMetrics(ride).map { JSONValue.object($0) }
        let toSwim = W.metricsForSport(rideDefaults, from: ride, to: swim)
        #expect(labels(toSwim) == ["This week\u{2019}s distance", "Pace this month", "Longest swim", "Swims this week"])
        #expect(keys(toSwim) == ["this-weeks-distance", "speed-this-month", "longest-ride", "rides-this-week"])
        #expect(labels(W.metricsForSport(untouched, from: run, to: W.sportEntry("kayak")))
            == ["This week\u{2019}s distance", "Pace this month", "Longest workout", "Workouts this week"])
        #expect(labels(W.metricsForSport(untouched, from: run, to: walk)).suffix(2) == ["Longest walk", "Walks this week"])
        #expect(W.metricsForSport(untouched, from: run, to: run) == untouched)
        // run → row, one item each.
        var noKey = W.defaultMetrics(run)[3]
        noKey.removeValue(forKey: "key")
        #expect(keys(W.metricsForSport([.object(noKey)], from: run, to: rowing)) == ["rows-this-week"])
        var nullGoal = W.defaultMetrics(run)[3]
        nullGoal["goal"] = .null
        let converted = W.metricsForSport([.object(nullGoal)], from: run, to: rowing)
        #expect(labels(converted) == ["Rows this week"] && keys(converted) == ["runs-this-week"])
        var lower = W.defaultMetrics(run)[3]
        lower["label"] = "runs this week"
        #expect(W.metricsForSport([.object(lower)], from: run, to: rowing) == [.object(lower)])
        let x: JSONObject = ["key": "x", "label": "Runs this week", "basis": "count", "aggregation": "count", "period": "week",
                             "field": .null]
        let xOut = W.metricsForSport([.object(x)], from: run, to: rowing)
        #expect(labels(xOut) == ["Rows this week"] && keys(xOut) == ["x"])
        var extra = W.defaultMetrics(run)[0]
        extra["note"] = "mine"
        #expect(W.metricsForSport([.object(extra)], from: run, to: rowing) == [.object(W.defaultMetrics(rowing)[0])])
        #expect(W.metricsForSport([.null, 5, "x"], from: run, to: rowing) == [.null, 5, "x"])
        #expect(W.metricsForSport([], from: run, to: rowing) == [])
        // Node: a number label compares as its String(n); a key that is not a string is kept.
        var numbered = W.defaultMetrics(run)[3]
        numbered["key"] = 7
        #expect(keys(W.metricsForSport([.object(numbered)], from: run, to: rowing)) == ["?"])
        #expect(W.metricsForSport([.object(numbered)], from: run, to: rowing)[0].objectValue?["key"] == 7)
    }

    @Test func weeklyDistanceGoal() {
        func target(_ s: Workout.Sport, _ sys: UnitSystem) -> JSONValue? { W.weeklyDistanceGoal(s, system: sys)["targetValue"] }
        for s in [run, walk, hike, W.fallback] {
            #expect(target(s, .metric) == 20_000_000)
            #expect(target(s, .imperial) == 19_312_128)
        }
        #expect(target(ride, .metric) == 100_000_000)
        #expect(target(ride, .imperial) == 96_560_640)
        #expect(target(swim, .metric) == 5_000_000)
        #expect(target(swim, .imperial) == 4_572_000)
        #expect(target(rowing, .metric) == 20_000_000)
        #expect(target(rowing, .imperial) == 18_288_000)
        #expect(W.weeklyDistanceGoal(run, system: .metric) == [
            "type": "reach", "basis": "field", "key": "distance", "aggregation": "sum", "direction": "increase",
            "period": "week", "scope": "current", "targetValue": 20_000_000,
        ])
    }

    // MARK: 5.5.9 Routes and imports

    /// check-routes.mjs's RUN, RIDE and FORM.
    static let runRecord = TrackerRef(
        uri: "at://did:plc:me/to.atpota.tracker.dataset/3run", rkey: "3run", collection: "to.atpota.tracker.dataset",
        value: ["$type": "to.atpota.tracker.dataset", "name": "Running", "inputMethod": "form", "entryMode": "workout",
                "sport": "run", "fields": .array(Workout.workoutColumns(Workout.sportEntry("run")).map { .object($0) }),
                "routes": ["visibility": "public"]])
    static let rideRecord = TrackerRef(
        uri: "at://did:plc:me/to.atpota.tracker.dataset/3ride", rkey: "3ride", collection: "to.atpota.tracker.dataset",
        value: ["$type": "to.atpota.tracker.dataset", "name": "Cycling", "inputMethod": "form", "entryMode": "workout",
                "sport": "ride",
                "fields": .array(Workout.workoutColumns(Workout.sportEntry("ride"), keys: Workout.keys.map(\.rawValue)).map { .object($0) }),
                "routes": ["visibility": "private"]])
    static let formRecord = TrackerRef(
        uri: "at://did:plc:me/to.atpota.tracker.dataset/3lift", rkey: "3lift", collection: "to.atpota.tracker.dataset",
        value: ["$type": "to.atpota.tracker.dataset", "name": "Lifts", "inputMethod": "form",
                "fields": [["key": "reps", "label": "Reps", "type": "number"]], "routes": ["visibility": "public"]])

    private func runWith(_ key: String, _ value: JSONValue?) -> TrackerRef {
        var t = Self.runRecord
        t.value[key] = value
        return t
    }

    @Test func routesOf() {
        #expect(W.routesOf(Self.runRecord) == .public)
        #expect(W.routesOf(WorkoutSubject(jsObject: Self.rideRecord.value)) == .private)
        #expect(W.routesOf(WorkoutSubject(jsObject: ["substrate": "dataset", "config": [
            "entryMode": "workout", "sport": "run", "routes": ["visibility": "private"]]])) == .private)
        #expect(W.routesOf(runWith("routes", nil)) == nil)
        #expect(W.routesOf(runWith("routes", ["visibility": "unlisted"])) == nil)
        #expect(W.routesOf(runWith("routes", "public")) == nil)
        #expect(W.routesOf(runWith("routes", ["visibility": "Public"])) == nil)
        #expect(W.routesOf(runWith("routes", ["public"])) == nil)
        #expect(W.routesOf(Self.formRecord) == nil)
        #expect(W.routesOf(WorkoutSubject(jsObject: ["substrate": "number", "value": .object(Self.runRecord.value)])) == nil)
        #expect(W.routesOf(nil as TrackerRef?) == nil)
        #expect(W.routesOf(nil as WorkoutSubject?) == nil)
    }

    @Test func cleanRoutes() {
        let v = Self.runRecord.value
        #expect(W.cleanRoutes(substrate: "dataset", v) == v)
        var noRoutes = v
        noRoutes.removeValue(forKey: "routes")
        #expect(W.cleanRoutes(substrate: "dataset", noRoutes) == noRoutes)
        #expect(W.cleanRoutes(substrate: "dataset", Self.formRecord.value)["routes"] == nil)
        #expect(W.cleanRoutes(substrate: "dataset", Self.formRecord.value).count == Self.formRecord.value.count - 1)
        #expect(W.cleanRoutes(substrate: "number", v) == noRoutes)
        #expect(W.cleanRoutes(substrate: "dataset", v, inSpace: true) == noRoutes)
        var withRoutes = v
        for value: JSONValue in [.null, ["visibility": "unlisted"], 7, [:], "unlisted"] {
            withRoutes["routes"] = value
            #expect(W.cleanRoutes(substrate: "dataset", withRoutes) == noRoutes, "\(value)")
        }
        withRoutes["routes"] = ["visibility": "private", "trim": 900]
        #expect(W.cleanRoutes(substrate: "dataset", withRoutes)["routes"] == ["visibility": "private"])
        #expect(Set(W.cleanRoutes(substrate: "dataset", withRoutes).keys) == Set(v.keys))
        withRoutes["routes"] = ["visibility": "public", "__proto__x": 1]
        #expect(W.cleanRoutes(substrate: "dataset", withRoutes)["routes"] == ["visibility": "public"])
        var generic = v
        generic["entryMode"] = "generic"
        #expect(W.cleanRoutes(substrate: "dataset", generic)["routes"] == nil)
        #expect(W.cleanRoutes(substrate: nil, v) == noRoutes)
        #expect(Set(W.cleanRoutes(substrate: nil, v).keys) == ["$type", "name", "inputMethod", "entryMode", "sport", "fields"])
        #expect(W.cleanRoutes(substrate: "dataset", ["name": "x"]) == ["name": "x"])
    }

    @Test func importSportLine() {
        let r = Self.runRecord
        #expect(W.importSportLine(r, WorkoutSummary(sport: .ride)) == "This is a ride.")
        #expect(W.importSportLine(r, WorkoutSummary(sport: nil, sportNamed: true)) == "This isn\u{2019}t a run.")
        #expect(W.importSportLine(r, WorkoutSummary(sport: .run, sportNamed: true)) == nil)
        #expect(W.importSportLine(r, WorkoutSummary(sport: nil, sportNamed: false)) == nil)
        #expect(W.importSportLine(r, WorkoutSummary(sport: .ride, sportNamed: false)) == "This is a ride.")
        #expect(W.importSportLine(r, WorkoutSummary(sport: .swim)) == "This is a swim.")
        #expect(W.importSportLine(runWith("sport", "kayak"), WorkoutSummary(sport: .ride)) == nil)
        #expect(W.importSportLine(runWith("sport", " ride "), WorkoutSummary(sport: .ride)) == nil)
        #expect(W.importSportLine(runWith("sport", " ride "), WorkoutSummary(sport: .run)) == "This is a run.")
        #expect(W.importSportLine(r, nil) == nil)
        #expect(W.importSportLine(Self.formRecord, WorkoutSummary(sport: .ride)) == nil)
        // Node: the FIT run of check-routes.mjs's fitSpec(), summarised (K2.1c reads it from the file).
        #expect(W.importSportLine(Self.rideRecord, Self.fitRun) == "This is a run.")
    }

    @Test func routeLabel() {
        #expect(W.routeLabel(run, day: "Saturday", distance: "10.2 km") == "Route of the run on Saturday, 10.2 km")
        #expect(W.routeLabel(ride, day: "Today") == "Route of the ride today")
        #expect(W.routeLabel(swim, day: "Yesterday", distance: "1,500 m") == "Route of the swim yesterday, 1,500 m")
        #expect(W.routeLabel(W.sportEntry(of: runWith("sport", "kayak")), day: "3 Oct") == "Route of the workout on 3 Oct")
        #expect(W.routeLabel(run) == "Route of the run")
        #expect(W.routeLabel(run, day: "today") == "Route of the run today")
        #expect(W.routeLabel(run, day: " TODAY ") == "Route of the run today")
        #expect(W.routeLabel(run, day: "Today ago") == "Route of the run on Today ago")
        #expect(W.routeLabel(run, day: "  ", distance: " 5 km ") == "Route of the run, 5 km")
        #expect(W.routeLabel(W.fallback, day: "Friday") == "Route of the workout on Friday")
        #expect(W.routeLabel(hike, day: "on Monday") == "Route of the hike on on Monday")
        #expect(W.routeLabel(W.fallback) == "Route of the workout")
        #expect(![W.routeLabel(run, day: "Saturday", distance: "10.2 km"),
                  W.importSportLine(Self.runRecord, WorkoutSummary(sport: .ride)) ?? ""].contains { $0.contains("\u{2014}") })
        // Node: /i reads ASCII case only; the long s stays itself.
        #expect(W.routeLabel(run, day: "YESTERDAY") == "Route of the run yesterday")
        #expect(W.routeLabel(run, day: "ye\u{017F}terday") == "Route of the run on ye\u{017F}terday")
    }

    /// The bench's summary `s`.
    static let s = WorkoutSummary(distance: 10200.4, moving: 3130.6, elevation: 42.4, hr: 151.3, hrMax: 178, cadence: 169,
                                  cadenceUnit: .spm, calories: 412)
    /// `summarise` of check-routes.mjs's `fitSpec()` run (Node).
    static let fitRun = WorkoutSummary(sport: .run, sportNamed: true, startedAt: "2026-10-17T07:00:00.000Z",
                                       endedAt: "2026-10-17T07:30:00.000Z", distance: 5012.34, moving: 1795.5, elevation: 42,
                                       hr: 151, hrMax: 178, cadence: 169, cadenceUnit: .spm, calories: 412, points: 361)

    private func pairs(_ fields: [JSONValue]) -> [String] {
        fields.map { "\($0.objectValue?["key"]?.stringValue ?? "?") \(jsString($0.objectValue?["value"]))" }
    }

    @Test func importFieldsBench() {
        let r = Self.runRecord, ride = Self.rideRecord, s = Self.s
        #expect(W.importFields(r, s) == [["key": "distance", "value": 10_200_400], ["key": "moving", "value": 3131],
                                         ["key": "elevation", "value": 42400], ["key": "hr", "value": 151]])
        var rpm = s
        rpm.cadence = 88
        rpm.cadenceUnit = .rpm
        #expect(W.importFields(ride, rpm).compactMap { $0.objectValue?["key"]?.stringValue } == W.keys.map(\.rawValue))
        #expect(pairs(W.importFields(ride, rpm)) == ["distance 10200400", "moving 3131", "elevation 42400", "hr 151",
                                                     "hrMax 178", "cadence 88", "calories 412"])
        #expect(!pairs(W.importFields(ride, s)).contains { $0.hasPrefix("cadence") })
        var over = s
        over.moving = Double(W.maxMoving + 1)
        #expect(!pairs(W.importFields(r, over)).contains { $0.hasPrefix("moving") })
        over.moving = Double(W.maxMoving)
        #expect(pairs(W.importFields(r, over)).contains("moving 359999"))
        var flat = s
        flat.elevation = 0
        #expect(pairs(W.importFields(r, flat)).contains("elevation 0"))
        var partial = s
        partial.distance = nil
        partial.hr = 0
        #expect(W.importFields(r, partial).compactMap { $0.objectValue?["key"]?.stringValue } == ["moving", "elevation"])
        for f in W.importFields(ride, rpm) {
            #expect(f.objectValue?.keys.sorted() == ["key", "value"])
            #expect(f.objectValue?["value"]?.intValue != nil)
        }
        let retyped = runWith("fields", [["key": "distance", "label": "Distance", "type": "number", "unit": "km", "scale": 2]])
        #expect(W.importFields(retyped, s) == [])
        #expect(W.importFields(Self.formRecord, s) == [])
        #expect(W.importFields(r, nil) == [])
        #expect(W.importFields(r, Self.fitRun) == [["key": "distance", "value": 5_012_340], ["key": "moving", "value": 1796],
                                                   ["key": "elevation", "value": 42000], ["key": "hr", "value": 151]])
    }

    @Test func importFieldsOneKeyChanged() {
        let r = Self.runRecord
        func value(_ change: (inout WorkoutSummary) -> Void, _ key: String) -> JSONValue? {
            var s = Self.s
            change(&s)
            return W.importFields(r, s).first { $0.objectValue?["key"]?.stringValue == key }?.objectValue?["value"]
        }
        #expect(value({ $0.moving = 359_999.4 }, "moving") == 359_999)
        #expect(value({ $0.moving = 359_999.5 }, "moving") == nil)
        #expect(value({ $0.moving = 0.4 }, "moving") == nil)
        #expect(value({ $0.elevation = 0 }, "elevation") == 0)
        #expect(value({ $0.elevation = -0.0 }, "elevation") == 0)
        #expect(value({ $0.elevation = -3 }, "elevation") == nil)
        #expect(value({ $0.distance = .nan }, "distance") == nil)
        #expect(value({ $0.distance = .infinity }, "distance") == nil)
        #expect(value({ $0.distance = 0.0004 }, "distance") == 0)
        #expect(value({ $0.distance = 10200.0005 }, "distance") == 10_200_001)
        #expect(value({ $0.hr = 151.5 }, "hr") == 152)
        #expect(value({ $0.hr = 0.4 }, "hr") == 0)
        #expect(value({ $0.hr = -150 }, "hr") == nil)
    }

    @Test func importFieldsColumnShapes() {
        let s = Self.s
        func one(_ column: JSONObject, sport: JSONValue = "run", summary: WorkoutSummary = WorkoutTests.s) -> [String] {
            var t = Self.runRecord
            t.value["sport"] = sport
            t.value["fields"] = [.object(column)]
            return pairs(W.importFields(t, summary))
        }
        let distance: JSONObject = ["key": "distance", "label": "Distance", "type": "number", "dimension": "distance"]
        #expect(one(distance.merging(["unit": "km", "scale": 2]) { $1 }) == [])
        #expect(one(distance.merging(["unit": "m", "scale": 1]) { $1 }) == ["distance 102004"])
        #expect(one(distance.merging(["unit": "m"]) { $1 }) == ["distance 10200400"])
        #expect(one(["key": "distance", "unit": "m", "scale": 3]) == ["distance 10200400"])
        #expect(one(distance.merging(["type": "duration", "unit": "m", "scale": 3]) { $1 }) == [])
        let moving: JSONObject = ["key": "moving", "label": "Moving time", "type": "duration"]
        #expect(one(moving.merging(["unit": "min", "scale": 0]) { $1 }) == [])
        #expect(one(moving.merging(["unit": "s", "scale": 2]) { $1 }) == ["moving 313100"])
        #expect(one(moving.merging(["unit": "s", "scale": 2.5]) { $1 }) == ["moving 3131"])
        #expect(one(["key": "cadence", "label": "Cadence", "type": "number", "unit": "spm", "scale": 0]) == ["cadence 169"])
        #expect(one(["key": "hr", "label": "Average heart rate", "type": "number", "unit": "bpm", "scale": 1]) == ["hr 1513"])
        let spm: JSONObject = ["key": "cadence", "label": "Cadence", "type": "number", "unit": "spm", "scale": 0]
        #expect(one(spm, sport: "swim") == ["cadence 169"])
        #expect(one(spm, sport: "kayak") == ["cadence 169"])
        var rpm = s
        rpm.cadence = 80
        rpm.cadenceUnit = .rpm
        #expect(one(spm, sport: "kayak", summary: rpm) == [])
        var noCalories = s
        noCalories.calories = 0
        #expect(one(["key": "calories", "label": "Calories", "type": "number", "unit": "kcal", "scale": 0], summary: noCalories) == [])
        var t = Self.runRecord
        t.value["fields"] = [.object(distance.merging(["unit": "m", "scale": 3]) { $1 }), .object(distance.merging(["unit": "km", "scale": 3]) { $1 })]
        #expect(pairs(W.importFields(t, s)) == ["distance 10200400"])
        t.value["fields"] = [.object(distance.merging(["unit": "km", "scale": 3]) { $1 }), .object(distance.merging(["unit": "m", "scale": 3]) { $1 })]
        #expect(pairs(W.importFields(t, s)) == [])
        // Node: a huge integral scale clamps to 6; a type that isn't a string never matches.
        #expect(one(distance.merging(["unit": "m", "scale": 1e300]) { $1 }) == ["distance 10200400000"])
        #expect(one(["key": "distance", "type": 5, "unit": "m", "scale": 3]) == [])
        #expect(one(["key": "distance", "type": "", "unit": "m", "scale": 3]) == ["distance 10200400"])
    }

    /// C-184: a cell whose stored figure is past `Int` is left out, where the
    /// JS writes it (`hr: 1e300`, `cadence: 1e20`); one up to `Int.max` is
    /// written; `-0` is 0 (as `JSON.stringify` writes the JS's). Node for the rest.
    @Test func importFieldsPastInt() {
        var all = Self.runRecord
        all.value["fields"] = .array(W.workoutColumns(run, keys: W.keys.map(\.rawValue)).map { .object($0) })
        let s = WorkoutSummary(distance: 10200.4, moving: 3130.6, elevation: -0.0, hr: 1e300, hrMax: 178, cadence: 1e20,
                               cadenceUnit: .spm, calories: 9.2e18)
        #expect(W.importFields(all, s) == [["key": "distance", "value": 10_200_400], ["key": "moving", "value": 3131],
                                           ["key": "elevation", "value": 0], ["key": "hrMax", "value": 178],
                                           ["key": "calories", "value": 9_200_000_000_000_000_000]])
        #expect(W.importFields(all, WorkoutSummary(hr: 9_007_199_254_740_994)) == [["key": "hr", "value": 9_007_199_254_740_994]])
        #expect(W.importFields(all, WorkoutSummary(hr: 9.2233720368547e18)) == [["key": "hr", "value": 9_223_372_036_854_700_032]])
    }

    // MARK: 5.5.10 A plain form

    @Test func plainForm() {
        let t = F.plain()
        let r = F.row("2026-10-12", 10200, 3130)
        #expect(!W.isWorkout(t))
        #expect(W.sportOf(t) == nil)
        #expect(W.storedSportOf(t) == nil)
        #expect(W.rowFigure(t, r, locale: Units.enUS, viewer: metric) == nil)
        #expect(W.rowReading(t, r, viewer: metric) == nil)
        #expect(W.workoutBests(t, [r], viewer: metric) == nil)
        #expect(W.paceDistance(W.sportEntry(of: t), system: .metric) == Workout.PaceDistance(unit: .km, count: 1))
        #expect(W.routesOf(t) == nil)
        #expect(W.importFields(t, Self.s) == [])
        #expect(W.importSportLine(t, WorkoutSummary(sport: .ride)) == nil)
        #expect(W.orderedColumns(t).count == 4)
    }

    // MARK: Extremes (verify-K2.1b's differential run, Node 22)

    /// Text no screen sends: read as the JS reads it, and never a trap.
    @Test func parseMovingExtremes() {
        #expect(W.parseMoving(String(repeating: "9", count: 400) + "s") == nil)
        #expect(W.parseMoving("1" + String(repeating: "0", count: 30) + ":00") == nil)
        #expect(W.parseMoving(String(repeating: "1", count: 25)) == nil)
        #expect(W.parseMoving("99999999999999999999") == nil)
        #expect(W.parseMoving("00000000000000000000052:10") == nil)
        #expect(W.parseMoving("0.0000000000000000001h") == nil)
        #expect(W.parseMoving("1." + String(repeating: "0", count: 400) + "1m") == 60)
        #expect(W.parseMoving("3600.0000000001s") == 3600)
        #expect(W.parseMoving("359999.4s") == 359_999)
        #expect(W.parseMoving("359999.5s") == nil)
        #expect(W.parseMoving("5999.991") == 359_999)
        #expect(W.parseMoving("0.0083") == nil)
        #expect(W.parseMoving("0.00834") == 1)
        #expect(W.parseMoving("2hours30minutes") == 9000)
        #expect(W.parseMoving("2 hours, 30 minutes") == nil)
        #expect(W.parseMoving("1 \u{212A}") == nil)
        #expect(W.parseMoving("5 min . ") == nil)
        #expect(W.parseMoving("5min.") == nil)
    }

    /// Figures past any real workout: the JS's text, digit for digit.
    @Test func figureExtremes() {
        #expect(W.movingText(1e300) == "2.777777777777778e+296:36:00")
        #expect(W.movingText(9.3e18) == "2583333333333333:20:00")
        #expect(W.movingText(1e21) == "277777777777777800:46:40")
        #expect(W.movingText(.leastNonzeroMagnitude) == "")
        #expect(W.movingText(359_999.5) == "100:00:00")
        #expect(W.countWords(1e21, run, locale: Units.enUS) == "1,000,000,000,000,000,000,000 runs")
        #expect(W.countWords(9.3e18, run, locale: Units.enUS) == "9,300,000,000,000,000,000 runs")
        #expect(W.countWords(-1e300, ride, locale: Units.enUS) == "0 rides")
        #expect(W.paceOf(seconds: 1e300, metres: 1000, system: .metric) == "2.777777777777778e+296:36:00 /km")
        #expect(W.paceOf(seconds: 1000, metres: 1e300, system: .metric) == "0:00 /km")
        #expect(W.paceOf(seconds: 9.3e18, metres: 10200, system: .metric) == "253267973856209:10:24 /km")
        #expect(W.paceOf(seconds: 3130, metres: 1e-7, sport: swim, system: .imperial) == "795020000:00:00 /100 yd")
        #expect(W.paceOf(seconds: .greatestFiniteMagnitude, metres: .greatestFiniteMagnitude, system: .metric) == "16:40 /km")
        #expect(W.speedOf(seconds: 1e300, metres: 1000, system: .metric) == "0.0 km/h")
        #expect(W.speedOf(seconds: 1e300, metres: 1000, system: .imperial, trim: true) == "0 mph")
        #expect(W.speedOf(seconds: .leastNonzeroMagnitude, metres: 1000, system: .metric) == "")
        #expect(W.speedOf(seconds: .greatestFiniteMagnitude, metres: .greatestFiniteMagnitude, system: .metric) == "3.6 km/h")
    }

    /// Cells another client might write: read through JS `Number`, printed as the JS prints them.
    @Test func rowFigureExtremes() {
        let t = F.workout("run")
        func line(_ fields: [JSONValue], _ system: UnitSystem = .metric) -> String? {
            W.rowFigure(t, fields: fields, system: system, locale: Units.enUS, viewer: metric)
        }
        // 1e294 km, every digit grouped.
        #expect(line([["key": "distance", "value": 1e300], ["key": "moving", "value": 3130]])
            == "1" + String(repeating: ",000", count: 98) + " km · 52:10 · 0:00 /km")
        #expect(line([["key": "distance", "value": "0x1F"], ["key": "moving", "value": " 12 "]]) == "0 km · 0:12 · 107:31:37 /km")
        #expect(line([["key": "distance", "value": "0x1F"], ["key": "moving", "value": " 12 "]], .imperial)
            == "0 mi · 0:12 · 173:02:52 /mi")
        #expect(line([["key": "distance", "value": "1e400"], ["key": "moving", "value": 3130], ["key": "hr", "value": "-1e400"]])
            == "52:10")
        #expect(line([["key": "distance", "value": 10_200_000], ["key": "moving", "value": 9.3e18]])
            == "10.2 km · 2583333333333333:20:00 · 253267973856209:10:24 /km")
        #expect(line([["key": "distance", "value": .double(.leastNonzeroMagnitude)], ["key": "moving", "value": 1]]) == "0 km · 0:01")
        #expect(line([["key": "hr", "value": 1e21], ["key": "calories", "value": -5]])
            == "Average heart rate 999,999,999,999,999,900,000 bpm · Calories -5 kcal")
        #expect(line([["key": "distance", "value": -10_200_000], ["key": "moving", "value": -3130]]) == "-10.2 km")
        #expect(line([["key": "distance", "value": -10_200_000], ["key": "moving", "value": -3130]], .imperial) == "-6.34 mi")
    }
}
