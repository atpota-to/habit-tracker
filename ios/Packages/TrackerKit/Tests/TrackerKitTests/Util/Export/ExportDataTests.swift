// Your data as files: `src/utils/exportData.js` (docs/ios/port/
// 05-utils-trackers.md §2.23, vectors §5.11, from check-you.mjs and
// check-timeprojgame.mjs). Europe/London, the preview account at Sunday 18
// October 2026, 20:20. The rows marked Node were printed by Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ExportDataTests {
    typealias E = ExportData

    static let cal = PreviewAccount.cal
    static let now = PreviewAccount.now
    static let me = "did:plc:x"
    static let personal = "at://\(me)/space/to.atpota.tracker.personal/self"
    static let metric = UnitsViewer(system: .metric, did: me)
    static let imperial = UnitsViewer(system: .imperial, did: me)

    static func at(_ iso: String) -> Date { ISO8601DateFormatter().date(from: iso)! }

    static func tracker(_ substrate: Substrate, _ rkey: String, _ value: JSONObject, space: String? = nil) -> TrackerRef {
        let nsid = substrate.collection.nsid
        return TrackerRef(uri: "at://\(me)/\(nsid)/\(rkey)", rkey: rkey, collection: nsid, space: space, value: value)
    }

    static func entry(_ value: JSONObject, rkey: String = "e") -> EntryRef {
        EntryRef(uri: "at://\(me)/to.atpota.tracker.entry/\(rkey)", rkey: rkey, collection: "to.atpota.tracker.entry",
                 value: value)
    }

    static func csv(_ t: TrackerRef, _ entries: [EntryRef], ctx: ExportContext? = nil,
                    _ viewer: UnitsViewer = metric) -> String {
        E.trackerCsv(t, entries, ctx: ctx, viewer: viewer, cal: cal)
    }

    static func lines(_ t: TrackerRef, _ entries: [EntryRef], ctx: ExportContext? = nil,
                      _ viewer: UnitsViewer = metric) -> [String] {
        csv(t, entries, ctx: ctx, viewer).split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    // MARK: A CSV by substrate (05 §5.11)

    @Test func timeSessions() {
        let reading = Self.tracker(.time, "t", ["name": "Reading"])
        let rows = [
            Self.entry(["date": "2026-10-18", "startedAt": "2026-10-18T07:20:00.000Z", "endedAt": "2026-10-18T07:45:00.000Z",
                        "value": 1500, "choice": "Fiction", "note": "He said \"hi\", then\nleft"]),
            Self.entry(["date": "2026-10-18", "createdAt": "2026-10-18T09:00:00.000Z"]),
        ]
        #expect(Self.csv(reading, rows) == """
        date,startedAt,endedAt,durationSeconds,category,note
        2026-10-18,2026-10-18T07:20:00.000Z,2026-10-18T07:45:00.000Z,1500,Fiction,"He said ""hi"", then
        left"
        2026-10-18,2026-10-18T09:00:00.000Z,,,,
        """)
    }

    @Test func aJournal() {
        let garden = Self.tracker(.list, "l", ["name": "Garden"])
        let rows = [
            Self.entry(["date": "2026-10-17", "createdAt": "2026-10-17T17:40:00.000Z", "title": "Beds, south",
                        "note": "Mulched", "choice": ""]),
            Self.entry(["date": "2026-10-17"]),
        ]
        #expect(Self.csv(garden, rows) == """
        date,time,title,text,choice
        2026-10-17,18:40:00,"Beds, south",Mulched,
        2026-10-17,,,,
        """)
    }

    @Test func aForm() {
        let lifts = Self.tracker(.dataset, "d", ["fields": [["key": "lift", "type": "text"],
                                                            ["key": "w", "type": "number", "scale": 1],
                                                            ["key": "k", "type": "choice"]]])
        let row = Self.entry(["date": "2026-10-17", "createdAt": "2026-10-17T19:15:00.000Z", "note": "ok",
                              "fields": [["key": "lift", "text": "Squat"], ["key": "w", "value": 825],
                                         ["key": "k", "choice": "Gym"]]])
        #expect(Self.csv(lifts, [row]) == "date,time,lift,w,k,note\n2026-10-17,20:15:00,Squat,82.5,Gym,ok")
    }

    @Test func aNumber() {
        let weight = Self.tracker(.number, "n", ["scale": 2, "unit": "kg"])
        let rows = [
            Self.entry(["date": "2026-10-15", "value": 7150, "note": "a,b", "auto": true, "backfill": true]),
            Self.entry(["date": "2026-10-16"]),
        ]
        #expect(Self.csv(weight, rows) == """
        date,value,unit,note,auto,backfill
        2026-10-15,71.5,kg,"a,b",true,true
        2026-10-16,0,kg,,,
        """)
        let run = Self.tracker(.number, "r", ["name": "Run", "scale": 1, "unit": "km"])
        #expect(Self.lines(run, [Self.entry(["date": "2026-10-15", "value": 80])])[1] == "2026-10-15,8,km,,,")
    }

    @Test func aProject() {
        let project = Self.tracker(.project, "p", ["milestones": [["id": "b", "title": "B", "order": 1],
                                                                  ["id": "a", "title": "A", "order": 0, "done": true]]])
        #expect(Self.csv(project, []) == "title,done,linkedTrackerUri\nA,true,\nB,,")
    }

    @Test func aLinkedStep() {
        let run = Self.tracker(.number, "run", ["name": "Run", "inputMethod": "value", "scale": 0,
                                                "goal": ["type": "reach", "targetValue": 5, "aggregation": "sum",
                                                         "period": "week", "scope": "current"]])
        let project = Self.tracker(.project, "p", ["name": "P", "milestones": [
            ["id": "b", "title": "Second", "order": 1, "done": true],
            ["id": "a", "title": "Run 5 a week", "order": 0, "trackerUri": .string(run.uri)],
        ]])
        let ctx = ExportContext(trackers: [run], entriesByTracker: [run.uri: [Self.entry(["date": "2026-10-18", "value": 6])]],
                                now: Self.now)
        let read = Self.lines(project, [], ctx: ctx)
        #expect(read[1] == "Run 5 a week,true,\(run.uri)", "done, derived from its goal")
        #expect(read[2] == "Second,true,", "in the page's order")
        #expect(Self.lines(project, [])[1].hasPrefix("Run 5 a week,,"), "without the trackers, as stored")
    }

    @Test func aMatch() {
        let night = Self.tracker(.game, "g", ["name": "Game night", "format": "versus",
                                              "scoring": ["key": "points", "aggregation": "sum", "direction": "high"],
                                              "roundFields": [["key": "points", "label": "Points", "type": "number", "scale": 1]]])
        let match = Self.entry([
            "date": "2026-10-17", "startedAt": "2026-10-17T19:00:00.000Z", "endedAt": "2026-10-17T20:10:00.000Z",
            "opponent": "Sam", "result": "win", "value": 215,
            "rounds": [
                ["index": 0, "fields": [["key": "points", "value": 120]], "oppFields": [["key": "points", "value": 95]]],
                ["index": 1, "fields": [["key": "points", "value": 95]], "oppFields": [["key": "points", "value": 80]]],
            ],
        ])
        #expect(Self.lines(night, [match]) == [
            "date,startedAt,endedAt,opponent,result,score,opponentScore,rounds,note",
            "2026-10-17,2026-10-17T19:00:00.000Z,2026-10-17T20:10:00.000Z,Sam,win,21.5,17.5,2,",
        ])
        var solo = night
        solo.value["format"] = "solo"
        #expect(Self.lines(solo, [match])[1].hasSuffix(",Sam,win,21.5,,2,"), "solo: no opponent's score")
    }

    @Test func cricket() {
        let darts = Self.tracker(.game, "c", ["name": "Darts", "entryMode": "cricket", "format": "versus"])
        let match = Self.entry(["date": "2026-10-18", "rounds": [["index": 0, "fields": [["key": "n20", "value": 3]]],
                                                                 ["index": 1, "fields": [["key": "n20", "value": 2]]]]])
        #expect(Self.lines(darts, [match])[1] == "2026-10-18,,,,,40,0,2,")
    }

    // MARK: Units (D-25)

    static func run(_ extra: JSONObject = [:]) -> TrackerRef {
        tracker(.number, "run", ["name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3]
            .merging(extra) { $1 })
    }

    @Test func aMeasuredNumber() {
        let rows = [Self.entry(["date": "2026-10-15", "value": 5_230_000, "note": "easy, 5k"]),
                    Self.entry(["date": "2026-10-16", "value": 10_000_000, "auto": false])]
        #expect(Self.lines(Self.run(), rows) == ["date,value (km),unit,note,auto,backfill",
                                                 "2026-10-15,5.23,km,\"easy, 5k\",,", "2026-10-16,10,km,,,"])
        #expect(Self.lines(Self.run(), rows, Self.imperial).prefix(2)
            == ["date,value (mi),unit,note,auto,backfill", "2026-10-15,3.2497713354,mi,\"easy, 5k\",,"])
        #expect(Self.lines(Self.run(["unitOverride": "yd"]), rows).prefix(2)
            == ["date,value (yd),unit,note,auto,backfill", "2026-10-15,5719.59755031,yd,\"easy, 5k\",,"],
            "the exporter owns it: their pin")
    }

    @Test func aMeasuredColumn() {
        let lift = Self.tracker(.dataset, "lift", ["name": "Lift", "inputMethod": "form", "fields": [
            ["key": "exercise", "type": "text"], ["key": "reps", "type": "number", "unit": "reps", "scale": 0],
            ["key": "weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1],
        ]])
        let row = Self.entry(["date": "2026-10-17", "createdAt": "2026-10-17T07:30:00.000Z", "fields": [
            ["key": "exercise", "text": "Squat"], ["key": "reps", "value": 5], ["key": "weight", "value": 1_005_000],
        ]])
        #expect(Self.lines(lift, [row]) == ["date,time,exercise,reps,weight (kg),note", "2026-10-17,08:30:00,Squat,5,100.5,"])
        #expect(Self.lines(lift, [row], Self.imperial)
            == ["date,time,exercise,reps,weight (lb),note", "2026-10-17,08:30:00,Squat,5,221.564573496,"])
    }

    // MARK: Workouts (D-28)

    static func workout(_ rkey: String, _ sport: String, _ extra: JSONObject = [:]) -> TrackerRef {
        let s = Workout.sportEntry(sport)
        return tracker(.dataset, rkey, [
            "name": .string(s.name), "inputMethod": "form", "entryMode": "workout", "sport": .string(sport),
            "fields": .array(Workout.workoutColumns(s).map(JSONValue.object)),
            "metrics": .array(Workout.defaultMetrics(s).map(JSONValue.object)), "visibility": "public",
        ].merging(extra) { $1 })
    }

    static func asForm(_ t: TrackerRef) -> TrackerRef {
        var t = t
        t.value["entryMode"] = nil
        t.value["sport"] = nil
        return t
    }

    static func morning(_ fields: JSONValue) -> EntryRef {
        entry(["date": "2026-10-17", "createdAt": "2026-10-17T07:30:00.000Z", "fields": fields])
    }

    static let runRow = morning([["key": "distance", "value": 10_200_000], ["key": "moving", "value": 3130],
                                 ["key": "hr", "value": 151]])
    static let swimRow = morning([["key": "distance", "value": 1_500_000], ["key": "moving", "value": 1680]])

    @Test func aRun() {
        let running = Self.workout("run", "run")
        #expect(Self.lines(running, [Self.runRow]) == ["date,time,distance (km),moving (seconds),elevation (m),hr,note",
                                                       "2026-10-17,08:30:00,10.2,3130,,151,"])
        #expect(Self.lines(running, [Self.runRow], Self.imperial)
            == ["date,time,distance (mi),moving (seconds),elevation (ft),hr,note", "2026-10-17,08:30:00,6.33798616082,3130,,151,"])
    }

    @Test func aSwimInItsOwnUnits() {
        let swim = Self.workout("swim", "swim", ["name": "Pool swims"])
        #expect(Self.lines(swim, [Self.swimRow]) == ["date,time,distance (m),moving (seconds),note", "2026-10-17,08:30:00,1500,1680,"])
        #expect(Self.lines(swim, [Self.swimRow], Self.imperial)
            == ["date,time,distance (yd),moving (seconds),note", "2026-10-17,08:30:00,1640.41994751,1680,"])
        #expect(Self.lines(Self.asForm(swim), [Self.swimRow])[0] == "date,time,distance (km),moving,note")
    }

    @Test func aPlainFormReadsAsItAlwaysDid() {
        let running = Self.workout("run", "run")
        let plain = Self.lines(Self.asForm(running), [Self.runRow])
        #expect(plain[0] == "date,time,distance (km),moving,elevation (m),hr,note")
        #expect(plain[1] == Self.lines(running, [Self.runRow])[1])
        let minutes = Self.tracker(.dataset, "m", ["fields": [["key": "moving", "type": "duration", "unit": "min"]]])
        #expect(Self.lines(minutes, [Self.morning([["key": "moving", "value": 52]])])
            == ["date,time,moving,note", "2026-10-17,08:30:00,52,"])
    }

    // MARK: Cells (Node)

    @Test func whatIsQuoted() {
        #expect(["", "a", "a,b", "a\"b", "a\nb", "a\r\nb", "a\rb", " a "].map(E.quoted)
            == ["", "a", "\"a,b\"", "\"a\"\"b\"", "\"a\nb\"", "\"a\r\nb\"", "\"a\rb\"", " a "])
    }

    /// A spreadsheet would run these: an apostrophe makes each the text it is.
    @Test func aFormulaIsText() {
        #expect(["=1+1", "+1+1", "-2+3", "@SUM(A1)", "\t=1", "＝1", "＋1", "－1", "＠a", "-", "+44 20 7946", "- ran far"].map(E.quoted)
            == ["'=1+1", "'+1+1", "'-2+3", "'@SUM(A1)", "'\t=1", "'＝1", "'＋1", "'－1", "'＠a", "'-", "'+44 20 7946", "'- ran far"])
        #expect(["\r=1", "\r\n=1", "\n=1", "=HYPERLINK(\"http://x.test\",\"a\")"].map(E.quoted)
            == ["\"'\r=1\"", "\"'\r\n=1\"", "\"'\n=1\"", "\"'=HYPERLINK(\"\"http://x.test\"\",\"\"a\"\")\""])
        for figure in ["-5", "-2.5", "+3", "-.5", "-1e-7", "+1.E+21", "0"] { #expect(E.quoted(figure) == figure, "a number stays one") }
        let run = Self.tracker(.number, "w", ["name": "Weight"])
        #expect(Self.lines(run, [Self.entry(["date": "2026-10-17", "value": -3, "note": "=1+1"])]).last?.contains(",'=1+1") == true)
    }

    @Test func oddRows() {
        // Another client's row: a time that isn't one, a value of text, a key twice, and no fields at all.
        let form = Self.tracker(.dataset, "d", ["fields": [["key": "a", "scale": 1], ["key": "b"]]])
        let rows = [
            Self.entry(["date": "2026-10-17", "createdAt": "soon", "fields": [["key": "a", "value": 5], ["key": "a", "value": 15]]]),
            Self.entry(["createdAt": 0, "fields": [["key": "b", "text": ""], ["key": "c", "value": 1]], "note": 0]),
            Self.entry([:]),
        ]
        #expect(Self.csv(form, rows) == "date,time,a,b,note\n2026-10-17,Invalid ,1.5,,\n,,,,\n,,,,")
        // A list or an object is read as its text, as `new Date(x)` reads it: never the epoch's hour.
        func time(_ made: JSONValue) -> String { String(Self.lines(form, [Self.entry(["createdAt": made])])[1].dropFirst().prefix { $0 != "," }) }
        #expect([[], [.null], [:], ["2026-10-17T07:30:00.000Z"], 5, true].map(time) == ["Invalid ", "Invalid ", "Invalid ", "08:30:00", "01:00:00", "01:00:00"])
    }

    @Test func fileNames() {
        func name(_ name: JSONValue) -> String {
            E.trackerCsvFile(Self.tracker(.number, "n", ["name": name]), [], viewer: Self.metric, cal: Self.cal).name
        }
        #expect(["Morning run!", "  ", "★", "Café au lait", "İzmir", ""].map { name(.string($0)) }
            == ["morning-run.csv", "tracker.csv", "tracker.csv", "caf-au-lait.csv", "i-zmir.csv", "tracker.csv"])
        #expect(name(.string(String(repeating: "ab ", count: 40))) == String(repeating: "ab-", count: 20) + ".csv")
        let file = E.trackerJsonFile(Self.tracker(.number, "n", ["name": "Run"]), [], now: Self.now)
        #expect(file.name == "run.json" && file.mime == "application/json")
    }

    // MARK: The documents

    @Test func anEmptyAccount() throws {
        let empty = E.exportDocument(StoreSnapshot(json: [:], did: nil), now: Self.now)
        #expect(empty.stringify() == """
        {"exportedAt":"2026-10-18T19:20:00.000Z","trackers":[],"entriesByTracker":{},"entryParts":[],"folderParts":[],\
        "folders":[],"challenges":[],"participations":[],"follows":[],"likes":[],"blocks":[],"dashboards":[],"widgets":[],\
        "preferences":null,"profile":null,"progress":null,"referral":null,"runningTimer":null,"checkins":null,"checkinRecords":[]}
        """)
        let file = E.exportAllFile(StoreSnapshot(json: [:], did: nil), now: Self.now)
        #expect(file.name == "tracker-data.json" && file.mime == "application/json")
        #expect(String(decoding: file.data, as: UTF8.self).hasPrefix("{\n  \"exportedAt\": \"2026-10-18T19:20:00.000Z\",\n  \"trackers\": [],"))
    }

    @Test func oneTracker() {
        let t = TrackerRef(uri: "at://x/t/1", rkey: "1", collection: "t", value: ["name": "W"])
        let e = EntryRef(uri: "at://x/e/a", rkey: "a", collection: "e", value: ["date": "2026-10-17", "value": 3])
        #expect(E.trackerJsonDocument(t, [e], now: Self.now).stringify() == """
        {"exportedAt":"2026-10-18T19:20:00.000Z","tracker":{"uri":"at://x/t/1","value":{"name":"W"}},\
        "entries":[{"rkey":"a","value":{"date":"2026-10-17","value":3}}]}
        """)
    }

    @Test func everythingTheStoreHolds() throws {
        let alex = try PreviewAccount()
        let doc = E.exportDocument(alex.state, now: Self.now)
        for key in alex.json.keys { #expect(doc[key] != nil, "the export keeps \(key)") }
        #expect(doc["exportedAt"] == .string("2026-10-18T19:20:00.000Z"))
        #expect(doc["blocks"]?.arrayValue?.count == 2)
        #expect(doc["profile"]?["value"]?["displayName"] == .string("Alex Rivera"))
        #expect(doc["checkinRecords"]?.arrayValue?.count == 78)
        // A check-in's times are this device's alone (D-1).
        let text = doc.stringify()
        for key in ["times", "window", "remind", "later"] { #expect(!text.contains("\"\(key)\":"), "\(key)") }
        #expect(doc["trackers"]?.arrayValue?.first?.objectKeys == ["substrate", "uri", "cid", "rkey", "value"])
        // Each tracker's list, in the trackers' order.
        let held = alex.trackers.map(\.uri).filter { alex.state.entriesByTracker?[$0] != nil }
        #expect(doc["entriesByTracker"]?.objectKeys == held)
        #expect(doc["entriesByTracker"]?[held[0]]?.arrayValue?.count == alex.state.entriesByTracker?[held[0]]?.count)
    }

    // MARK: Private columns (D-26)

    static func ride(_ hidden: Bool = true) -> TrackerRef {
        func column(_ key: String, _ label: String, _ more: JSONObject, _ visibility: String? = nil) -> JSONValue {
            var field: JSONObject = ["key": .string(key), "label": .string(label)]
            field.merge(more) { $1 }
            if hidden, let visibility { field["visibility"] = .string(visibility) }
            return .object(field)
        }
        return tracker(.dataset, "ride", [
            "$type": "to.atpota.tracker.dataset", "name": "Ride", "inputMethod": "form", "visibility": "public",
            "fields": [
                column("distance", "Distance", ["type": "number", "dimension": "distance", "unit": "m", "scale": 3]),
                column("moving", "Moving time", ["type": "duration", "unit": "min", "scale": 0]),
                column("hr", "Heart rate", ["type": "number", "unit": "bpm", "scale": 0], "private"),
                column("calories", "Calories", ["type": "number", "unit": "kcal", "scale": 0], "unlisted"),
            ],
        ])
    }

    static let rideRkey = "3m4ridexample"

    /// One ride as the store holds it: the entry, its part, and the two joined.
    struct Ride {
        let entry = ExportDataTests.entry([
            "$type": "to.atpota.tracker.entry", "tracker": .string(ExportDataTests.ride().uri), "trackerKind": "dataset",
            "date": "2026-10-17", "visibility": "public", "createdAt": "2026-10-17T07:30:00.000Z",
            "fields": [["key": "distance", "value": 24_300_000], ["key": "moving", "value": 62], ["key": "calories", "value": 610]],
        ], rkey: ExportDataTests.rideRkey)
        let part: RepoRecord
        let joined: EntryRef

        init() throws {
            let value = try #require(FieldPrivacy.partFor(
                entry: entry, partFields: [["key": "hr", "value": 148]], did: ExportDataTests.me,
                trackerURI: ExportDataTests.ride().uri, now: ExportDataTests.at("2026-10-17T07:30:00Z")))
            part = try ExportDataTests.partRecord(entry, value)
            joined = try #require(FieldPrivacy.joinPart(entry, part, tracker: ExportDataTests.ride()))
        }
    }

    static func partRecord(_ entry: EntryRef, _ value: JSONObject) throws -> RepoRecord {
        RepoRecord(uri: try #require(FieldPrivacy.partRecordURI(personal: personal, did: me, rkey: entry.rkey)),
                   rkey: entry.rkey, collection: "to.atpota.tracker.entryPart", space: personal, value: value)
    }

    @Test func aJoinedRowsCsv() throws {
        let ride = try Ride()
        #expect(Self.lines(Self.ride(), [ride.joined]) == ["date,time,distance (km),moving,hr,calories,note",
                                                           "2026-10-17,08:30:00,24.3,62,148,610,"])
        #expect(Self.lines(Self.ride(), [ride.entry])[1] == "2026-10-17,08:30:00,24.3,62,,610,", "no part: blank")
    }

    @Test func partsAreListedApart() throws {
        let ride = try Ride()
        let plain = Self.entry(ride.entry.value.merging(["date": "2026-10-16"]) { $1 }, rkey: "3m4ridexampl2")
        let doc = E.trackerJsonDocument(Self.ride(), [ride.joined, plain], now: Self.now)
        #expect(doc.objectKeys == ["exportedAt", "tracker", "entries", "parts"])
        #expect(doc["entries"]?.arrayValue?.first?["value"]?.json == .object(ride.entry.value), "the entry as it lives in the PDS")
        #expect(doc["entries"]?.arrayValue?.last?["value"]?.json == .object(plain.value))
        #expect(doc["entries"]?.stringify().contains("\"hr\"") == false)
        #expect(doc["parts"]?.arrayValue?.count == 1)
        #expect(doc["parts"]?.arrayValue?.first?["rkey"] == .string(Self.rideRkey))
        #expect(doc["parts"]?.arrayValue?.first?["value"]?.json == .object(ride.part.value))
        #expect(ride.part.value["fields"] == [["key": "hr", "value": 148]])
        #expect(!doc.stringify().contains("/space/"))
        let before = E.trackerJsonDocument(Self.ride(false), [ride.entry], now: Self.now)
        #expect(before.objectKeys == ["exportedAt", "tracker", "entries"], "no part: no `parts`")
    }

    @Test func theAccountsPartsAreTheirOwnRecords() throws {
        let ride = try Ride()
        var state = try PreviewAccount().state
        let uri = Self.ride().uri
        state.trackers?.append(Self.ride())
        state.entriesByTracker?[uri] = [ride.joined]
        state.entryParts = [ride.part]
        let doc = E.exportDocument(state, now: Self.now)
        let entry = try #require(doc["entriesByTracker"]?[uri]?.arrayValue?.first)
        #expect(entry["value"]?.json == .object(ride.entry.value), "no merged hr")
        #expect(entry["part"] == nil)
        #expect(doc["entryParts"]?.arrayValue?.first?["value"]?.json == .object(ride.part.value))
        #expect(doc["entryParts"]?.arrayValue?.first?["space"] == .string(Self.personal))
    }

    @Test func theVariantsWithParts() throws {
        let areas = E.exportDocument(try PreviewAccount("areas").state, now: Self.now)
        #expect(areas["folderParts"]?.arrayValue?.count == 1)
        let hidden = try PreviewAccount("metrics,private-fields")
        let doc = E.exportDocument(hidden.state, now: Self.now)
        for key in hidden.json.keys { #expect(doc[key] != nil, "the export keeps \(key)") }
        #expect(doc["entryParts"]?.arrayValue?.count == 15)
        for part in hidden.state.entryParts ?? [] {
            let kept = Set((part.value["fields"]?.arrayValue ?? []).compactMap { $0.objectValue?["key"]?.stringValue })
            let tracker = try #require(part.value["tracker"]?.stringValue)
            let entry = doc["entriesByTracker"]?[tracker]?.arrayValue?.first { $0["rkey"] == .string(part.rkey) }
            let fields = entry?["value"]?["fields"]?.arrayValue ?? []
            #expect(!fields.contains { $0["key"]?.stringValue.map(kept.contains) ?? false }, "\(part.rkey)")
        }
    }

    // MARK: Routes (D-28)

    /// A loop of `km` round a start, a point every 8 s.
    static func loop(_ km: Double, lat0: Double = 51.5, lon0: Double = -0.12) -> [GeoPoint] {
        let r = km * 1000 / (2 * .pi)
        let start = at("2026-10-17T07:30:00Z").timeIntervalSince1970 * 1000
        return (0...400).map { i in
            let a = 2 * Double.pi * Double(i) / 400
            return GeoPoint(lat: lat0 + r * sin(a) / 111_320,
                            lon: lon0 + r * (1 - cos(a)) / (111_320 * cos(lat0 * .pi / 180)), t: start + Double(i) * 8000)
        }
    }

    struct Routed {
        let run = ExportDataTests.workout("running", "run", ["name": "Running", "routes": ["visibility": "public"]])
        let ride = ExportDataTests.workout("cycling", "ride", ["name": "Cycling", "routes": ["visibility": "private"]])
        let publicRoute: JSONObject
        let privateRoute: JSONObject
        let runEntry: EntryRef
        let runManual: EntryRef
        let rideImport: EntryRef
        let part: RepoRecord
        let joined: EntryRef

        init() throws {
            publicRoute = try #require(WorkoutRoute.storedRoute(ExportDataTests.loop(10.2), visibility: .public)).raw
            privateRoute = try #require(WorkoutRoute.storedRoute(ExportDataTests.loop(24.3, lat0: 51.6), visibility: .private)).raw
            runEntry = ExportDataTests.entry([
                "tracker": .string(run.uri), "trackerKind": "dataset", "date": "2026-10-17", "auto": true,
                "startedAt": "2026-10-17T07:30:00.000Z", "endedAt": "2026-10-17T08:22:10.000Z",
                "createdAt": "2026-10-17T07:30:00.000Z", "visibility": "public", "route": .object(publicRoute),
                "fields": [["key": "distance", "value": 10_200_000], ["key": "moving", "value": 3130]],
            ], rkey: "3m4runimport2")
            runManual = ExportDataTests.entry([
                "tracker": .string(run.uri), "trackerKind": "dataset", "date": "2026-10-15", "visibility": "public",
                "createdAt": "2026-10-15T07:30:00.000Z", "fields": [["key": "distance", "value": 5_000_000]],
            ], rkey: "3m4runmanual2")
            rideImport = ExportDataTests.entry([
                "tracker": .string(ride.uri), "trackerKind": "dataset", "date": "2026-10-16", "auto": true, "backfill": true,
                "startedAt": "2026-10-16T07:30:00.000Z", "createdAt": "2026-10-16T07:30:00.000Z", "visibility": "public",
                "fields": [["key": "distance", "value": 24_300_000], ["key": "moving", "value": 3720]],
            ], rkey: "3m4rideimprt2")
            let value = try #require(FieldPrivacy.partFor(
                entry: rideImport, partFields: [], did: ExportDataTests.me, trackerURI: ride.uri,
                now: ExportDataTests.at("2026-10-16T07:30:00Z"), route: .put(.object(privateRoute))))
            part = try ExportDataTests.partRecord(rideImport, value)
            joined = try #require(FieldPrivacy.joinPart(rideImport, part, tracker: ride))
        }

        func state(_ entries: [EntryRef], _ t: TrackerRef? = nil) -> StoreSnapshot {
            let t = t ?? ride
            var out = StoreSnapshot(json: [:], did: nil)
            out.trackers = [t]
            out.entriesByTracker = [t.uri: entries]
            return out
        }
    }

    @Test func aPrivateRouteIsOnlyInItsPart() throws {
        let r = try Routed()
        #expect(r.privateRoute["trimmed"] == nil && r.publicRoute["trimmed"] == 500)
        #expect(r.part.value["fields"] == [] && r.part.value["route"] == .object(r.privateRoute))
        var state = StoreSnapshot(json: [:], did: nil)
        state.trackers = [r.run, r.ride]
        state.entriesByTracker = [r.run.uri: [r.runManual, r.runEntry], r.ride.uri: [r.joined]]
        state.entryParts = [r.part]
        let doc = E.exportDocument(state, now: Self.now)
        let entries = try #require(doc["entriesByTracker"])
        #expect(entries[r.run.uri]?.arrayValue?.map { $0["value"]?["route"]?.json } == [nil, .object(r.publicRoute)])
        #expect(entries[r.ride.uri]?.arrayValue?.map { $0["value"]?.json } == [.object(r.rideImport.value)])
        let line = try #require(r.privateRoute["polyline"]?.stringValue)
        #expect(!entries.stringify().contains(OrderedJSON.string(line).stringify()))
        #expect(doc["entryParts"]?.arrayValue?.first?["value"]?["route"]?.json == .object(r.privateRoute))

        let run = E.trackerJsonDocument(r.run, [r.runManual, r.runEntry], now: Self.now)
        #expect(run["parts"] == nil, "a public route needs no parts")
        let ride = E.trackerJsonDocument(r.ride, [r.joined], now: Self.now)
        #expect(ride["entries"]?.arrayValue?.map { $0["value"]?.json } == [.object(r.rideImport.value)])
        #expect(ride["parts"]?.arrayValue?.map { $0["value"]?.json } == [.object(r.part.value)])
    }

    @Test func aRouteIsNoFigure() throws {
        let r = try Routed()
        var plain = r.run
        plain.value["routes"] = nil
        var bare = r.runEntry
        bare.value["route"] = nil
        let csv = Self.csv(r.run, [r.runManual, r.runEntry])
        #expect(csv == Self.csv(plain, [r.runManual, bare]))
        #expect(!csv.contains(try #require(r.publicRoute["polyline"]?.stringValue)))
        #expect(csv.hasPrefix("date,time,distance (km),moving (seconds),elevation (m),hr,note\n"))
        #expect(Self.csv(r.ride, [r.joined]) == Self.csv(r.ride, [r.rideImport]))
    }

    // MARK: What the file waits for

    static let loading = PartsState(read: false, reachable: true)
    static let read = PartsState(read: true, reachable: true)
    static let unavailable = PartsState(read: false, reachable: false)

    static func state(_ t: TrackerRef, _ entries: [EntryRef]) -> StoreSnapshot {
        var out = StoreSnapshot(json: [:], did: nil)
        out.trackers = [t]
        out.entriesByTracker = [t.uri: entries]
        return out
    }

    @Test func waitingForAPrivateColumn() throws {
        let ride = try Ride()
        let held = E.accountPartsHold(Self.state(Self.ride(), [ride.entry]), partsState: Self.loading)
        #expect(held == AccountPartsHold(hold: .loading, names: ["Ride’s Heart rate"]))
        #expect(E.accountExportNote(held)
            == "The file waits for Ride’s Heart rate: it’s kept in your private space, which hasn’t loaded yet.")
        #expect(E.accountExportNote(E.accountPartsHold(Self.state(Self.ride(), [ride.entry]), partsState: Self.unavailable))
            == "The file won’t have Ride’s Heart rate: it’s kept in your private space, which isn’t available here.")
        let none: [(StoreSnapshot, PartsState, String)] = [
            (Self.state(Self.ride(), [ride.entry]), Self.read, "read whole this session"),
            (Self.state(Self.ride(), [ride.joined]), Self.loading, "joined with its part"),
            (Self.state(Self.ride(), []), Self.loading, "nothing logged"),
            (Self.state(Self.ride(false), [ride.entry]), Self.loading, "no private column"),
            (try PreviewAccount().state, Self.loading, "the preview account"),
        ]
        for (state, parts, why) in none { #expect(E.accountPartsHold(state, partsState: parts) == nil, "\(why)") }
        var inSpace = Self.ride()
        inSpace.space = Self.personal
        #expect(E.accountPartsHold(Self.state(inSpace, [ride.entry]), partsState: Self.loading) == nil, "whole already")
    }

    @Test func waitingForRoutes() throws {
        let r = try Routed()
        let held = E.accountPartsHold(r.state([r.rideImport]), partsState: Self.loading)
        #expect(held == AccountPartsHold(hold: .loading, names: ["Cycling’s routes"]))
        #expect(E.accountExportNote(held)
            == "The file waits for Cycling’s routes: they’re kept in your private space, which hasn’t loaded yet.")
        #expect(E.accountExportNote(E.accountPartsHold(r.state([r.rideImport]), partsState: Self.unavailable))
            == "The file won’t have Cycling’s routes: they’re kept in your private space, which isn’t available here.")
        #expect(E.accountPartsHold(r.state([r.rideImport]), partsState: Self.read) == nil)
        #expect(E.accountPartsHold(r.state([r.joined]), partsState: Self.loading) == nil)
        var manual = r.rideImport
        manual.value["auto"] = nil
        #expect(E.accountPartsHold(r.state([manual]), partsState: Self.loading) == nil, "only an import carries a route")
        #expect(E.accountPartsHold(r.state([r.rideImport], r.run), partsState: Self.loading) == nil, "public routes")
        var off = r.ride, inSpace = r.ride, both = r.ride
        off.value["routes"] = nil
        #expect(E.accountPartsHold(r.state([r.rideImport], off), partsState: Self.loading) == nil)
        inSpace.space = Self.personal
        #expect(E.accountPartsHold(r.state([r.rideImport], inSpace), partsState: Self.loading) == nil)
        both.value["fields"] = .array((r.ride.value["fields"]?.arrayValue ?? []).map { f in
            guard var field = f.objectValue, field["key"] == "hr" else { return f }
            field["visibility"] = "private"
            return .object(field)
        })
        #expect(E.accountPartsHold(r.state([r.rideImport], both), partsState: Self.loading)
            == AccountPartsHold(hold: .loading, names: ["Cycling’s Average heart rate", "Cycling’s routes"]))
    }

    @Test func theNote() {
        func note(_ hold: PartsHold, _ names: [String]) -> String {
            E.accountExportNote(AccountPartsHold(hold: hold, names: names))
        }
        let load = "kept in your private space, which hasn’t loaded yet."
        let gone = "kept in your private space, which isn’t available here."
        let rows: [(PartsHold, [String], String)] = [
            (.loading, ["Running’s routes"], "The file waits for Running’s routes: they’re \(load)"),
            (.unavailable, ["Ride’s Heart rate", "Running’s routes"],
             "The file won’t have Ride’s Heart rate and Running’s routes: they’re \(gone)"),
            (.loading, ["A’s a", "Running’s routes", "Cycling’s routes", "Swims’s routes"],
             "The file waits for A’s a and the routes of three workouts: they’re \(load)"),
            (.loading, ["A’s a", "B’s b", "Running’s routes", "Cycling’s routes"],
             "The file waits for two columns, Running’s routes and Cycling’s routes: they’re \(load)"),
            (.loading, ["A’s a", "B’s b"], "The file waits for A’s a and B’s b: they’re \(load)"),
            (.loading, ["A’s a", "B’s b", "C’s c", "D’s d"], "The file waits for four columns: they’re \(load)"),
            (.unavailable, ["Ride’s Heart rate", "Ride’s Calories", "Strength’s RPE", "Cycling’s routes"],
             "The file won’t have three columns and Cycling’s routes: they’re \(gone)"),
            // Node
            (.loading, (1...11).map { "T’s c\($0)" }, "The file waits for 11 columns: they’re \(load)"),
            (.loading, [], ""),
        ]
        for (hold, names, want) in rows {
            #expect(note(hold, names) == want)
            #expect(!want.contains("—") && !want.lowercased().contains("encrypt"))
        }
        #expect(E.accountExportNote(nil) == "")
    }
}

// MARK: - Reading a document back

private extension OrderedJSON {
    /// An object's keys, in order.
    var objectKeys: [String]? {
        if case .object(let members) = self { members.map(\.key) } else { nil }
    }

    var arrayValue: [OrderedJSON]? { if case .array(let items) = self { items } else { nil } }
    var stringValue: String? { if case .string(let s) = self { s } else { nil } }

    /// The same value with its order gone.
    var json: JSONValue? { try? TrackerJSON.decode(Data(stringify().utf8)) }
}
