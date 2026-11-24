import Foundation
import Testing
@testable import TrackerKit

/// `ExportData` (05 §2.23): one tracker as CSV or as its raw records, and the
/// whole account as one document, with 05 §5.11's vectors (the generated
/// CSVs, check-you's export and CSV checks, check-timeprojgame's project CSV,
/// the document's key order and the running clock), and the web's answers
/// for drawn trackers, entries and accounts (`js-readers-late-export.json`),
/// compared byte for byte.
@Suite struct ExportDataTests {
    private typealias F = JSAnalyticsFixture
    private typealias X = JSReadersLateFixture
    private static let cal = X.london

    private static func tracker(_ substrate: Substrate, _ value: JSONObject, rkey: String = "x", did: String = X.did) -> TrackerRef {
        let collection = substrate.collection.nsid
        return RepoRecord(uri: buildAtUri(did: did, collection: collection, rkey: rkey), rkey: rkey, collection: collection, value: value)
    }

    private static func entries(_ values: [JSONObject]) -> [EntryRef] {
        values.enumerated().map { k, value in
            RepoRecord(uri: buildAtUri(did: X.did, collection: TrackerCollection.entry.nsid, rkey: "e\(k)"), rkey: "e\(k)",
                       collection: TrackerCollection.entry.nsid, value: value)
        }
    }

    private static func csv(_ t: TrackerRef, _ values: [JSONObject], ctx: ProjectContext? = nil) -> String {
        ExportData.trackerCsv(t, entries(values), ctx: ctx, cal: cal, now: cal.make(2026, 9, 18, 20, 20))
    }

    // MARK: - 05 §5.11: the generated CSVs (London)

    @Test func aTimeTrackerIsARowASession() {
        let text = Self.csv(Self.tracker(.time, ["name": "Reading"]), [
            ["date": "2026-10-18", "startedAt": "2026-10-18T07:20:00.000Z", "endedAt": "2026-10-18T07:45:00.000Z", "value": 1500,
             "choice": "Fiction", "note": "He said \"hi\", then\nleft"],
            ["date": "2026-10-18", "createdAt": "2026-10-18T09:00:00.000Z"],
        ])
        #expect(text == """
            date,startedAt,endedAt,durationSeconds,category,note
            2026-10-18,2026-10-18T07:20:00.000Z,2026-10-18T07:45:00.000Z,1500,Fiction,"He said ""hi"", then
            left"
            2026-10-18,2026-10-18T09:00:00.000Z,,,,
            """)
    }

    @Test func aListIsATextTimelineAtLocalTimes() {
        let text = Self.csv(Self.tracker(.list, ["name": "Garden"]), [
            ["date": "2026-10-17", "createdAt": "2026-10-17T17:40:00.000Z", "title": "Beds, south", "note": "Mulched", "choice": ""],
            ["date": "2026-10-17"],
        ])
        #expect(text == """
            date,time,title,text,choice
            2026-10-17,18:40:00,"Beds, south",Mulched,
            2026-10-17,,,,
            """)
    }

    @Test func aDatasetSpreadsItsFields() {
        let t = Self.tracker(.dataset, ["fields": [["key": "lift", "type": "text"], ["key": "w", "type": "number", "scale": 1], ["key": "k", "type": "choice"]]])
        let text = Self.csv(t, [
            ["date": "2026-10-17", "createdAt": "2026-10-17T19:15:00.000Z",
             "fields": [["key": "lift", "text": "Squat"], ["key": "w", "value": 825], ["key": "k", "choice": "Gym"]], "note": "ok"],
        ])
        #expect(text == """
            date,time,lift,w,k,note
            2026-10-17,20:15:00,Squat,82.5,Gym,ok
            """)
    }

    @Test func aNumberIsARealValueADay() {
        let text = Self.csv(Self.tracker(.number, ["scale": 2, "unit": "kg"]), [
            ["date": "2026-10-15", "value": 7150, "note": "a,b", "auto": true, "backfill": true],
            ["date": "2026-10-16"],
        ])
        #expect(text == """
            date,value,unit,note,auto,backfill
            2026-10-15,71.5,kg,"a,b",true,true
            2026-10-16,0,kg,,,
            """)
    }

    @Test func aProjectListsItsStepsInOrder() {
        let text = Self.csv(Self.tracker(.project, ["milestones": [["title": "B", "order": 1], ["title": "A", "order": 0, "done": true]]]), [])
        #expect(text == """
            title,done,linkedTrackerUri
            A,true,
            B,,
            """)
    }

    // MARK: - check-you

    @Test func aGameIsARowAMatchAtTheScoringFieldsScale() {
        let game = Self.tracker(.game, [
            "$type": "to.atpota.tracker.game", "name": "Game night", "format": "versus",
            "scoring": ["key": "points", "aggregation": "sum", "direction": "high"],
            "roundFields": [["key": "points", "label": "Points", "type": "number", "scale": 1]],
        ], rkey: "g", did: "did:plc:x")
        let lines = Self.csv(game, [[
            "date": "2026-10-17", "startedAt": "2026-10-17T19:00:00.000Z", "endedAt": "2026-10-17T20:10:00.000Z", "opponent": "Sam",
            "result": "win", "value": 215,
            "rounds": [
                ["index": 0, "fields": [["key": "points", "value": 120]], "oppFields": [["key": "points", "value": 95]]],
                ["index": 1, "fields": [["key": "points", "value": 95]], "oppFields": [["key": "points", "value": 80]]],
            ],
        ]]).components(separatedBy: "\n")
        #expect(lines[0] == "date,startedAt,endedAt,opponent,result,score,opponentScore,rounds,note")
        #expect(lines[1] == "2026-10-17,2026-10-17T19:00:00.000Z,2026-10-17T20:10:00.000Z,Sam,win,21.5,17.5,2,", "scale 1: 215 stored is 21.5")

        let cricket = RepoRecord(uri: "at://x", rkey: "c", collection: TrackerCollection.game.nsid,
                                 value: ["name": "Darts", "entryMode": "cricket", "format": "versus"])
        let c = Self.csv(cricket, [["date": "2026-10-18", "rounds": [["index": 0, "fields": [["key": "n20", "value": 3]]],
                                                                    ["index": 1, "fields": [["key": "n20", "value": 2]]]]]])
            .components(separatedBy: "\n")
        #expect(Array(c[1].components(separatedBy: ",")[5..<8]) == ["40", "0", "2"], "my points after closing 20 and scoring two more")

        let number = Self.csv(Self.tracker(.number, ["name": "Run", "scale": 1, "unit": "km"]), [["date": "2026-10-15", "value": 80]])
            .components(separatedBy: "\n")
        #expect(number[1] == "2026-10-15,8,km,,,", "a number keeps its own scale")
    }

    // MARK: - check-timeprojgame

    @Test func theProjectCSVReadsALinkedStepAsThePageDoes() {
        let linkedTo = RepoRecord(uri: "at://did:plc:x/to.atpota.tracker.number/run", rkey: "run", collection: TrackerCollection.number.nsid,
                                  value: ["name": "Run", "inputMethod": "value", "scale": 0,
                                          "goal": ["type": "reach", "targetValue": 5, "aggregation": "sum", "period": "week", "scope": "current"]])
        let project = RepoRecord(uri: "at://did:plc:x/to.atpota.tracker.project/p", rkey: "p", collection: TrackerCollection.project.nsid,
                                 value: ["name": "P", "milestones": [["id": "b", "title": "Second", "order": 1, "done": true],
                                                                     ["id": "a", "title": "Run 5 a week", "order": 0, "trackerUri": .string(linkedTo.uri)]]])
        let ran = RepoRecord(uri: "at://did:plc:x/to.atpota.tracker.entry/r", rkey: "r", collection: TrackerCollection.entry.nsid,
                             value: ["date": "2026-10-18", "value": 6])
        let ctx = ProjectContext(trackers: [linkedTo], entriesByTracker: [linkedTo.uri: [ran]], now: Self.cal.make(2026, 9, 18, 20, 20))
        let lines = Self.csv(project, [], ctx: ctx).components(separatedBy: "\n")
        #expect(lines[1] == "Run 5 a week,true,\(linkedTo.uri)", "the linked step is done, derived from its goal")
        #expect(lines[2] == "Second,true,", "in the page's order")
        let bare = Self.csv(project, []).components(separatedBy: "\n")
        #expect(bare[1].hasPrefix("Run 5 a week,,"), "without the trackers, a linked step stores no done")
    }

    // MARK: - The pieces

    @Test func aCellIsQuotedOnlyForAQuoteACommaOrALineFeed() {
        #expect(ExportData.csvCell("plain") == "plain")
        #expect(ExportData.csvCell("a,b") == "\"a,b\"")
        #expect(ExportData.csvCell("say \"hi\"") == "\"say \"\"hi\"\"\"")
        #expect(ExportData.csvCell("line\nbreak") == "\"line\nbreak\"")
        #expect(ExportData.csvCell("cr\rreturn") == "cr\rreturn")
        #expect(ExportData.csvCell(nil) == "" && ExportData.csvCell(.null) == "")
        #expect(ExportData.csvCell(.double(82.5)) == "82.5" && ExportData.csvCell(true) == "true" && ExportData.csvCell([1, 2]) == "\"1,2\"")
        // A quote that a combining mark follows is still doubled.
        #expect(ExportData.csvCell("\"\u{301}") == "\"\"\"\u{301}\"")
    }

    @Test func theLocalTimeOfAStamp() {
        #expect(ExportData.localTime("2026-10-17T17:40:00.000Z", cal: Self.cal) == "18:40:00")
        #expect(ExportData.localTime("2026-10-25T00:30:00.000Z", cal: Self.cal) == "01:30:00")
        #expect(ExportData.localTime("2026-10-25T01:30:00.000Z", cal: Self.cal) == "01:30:00")
        #expect(ExportData.localTime("nope", cal: Self.cal) == "Invalid ")
        #expect(ExportData.localTime("", cal: Self.cal) == "" && ExportData.localTime(nil, cal: Self.cal) == "")
    }

    @Test func aFileNameFromATrackersName() {
        #expect(ExportData.slug("Run") == "run")
        #expect(ExportData.slug("Café au lait") == "caf-au-lait")
        #expect(ExportData.slug("  ") == "tracker" && ExportData.slug("") == "tracker" && ExportData.slug(nil) == "tracker")
        #expect(ExportData.slug("😀") == "tracker")
        #expect(ExportData.slug(.string(String(repeating: "a", count: 70))) == String(repeating: "a", count: 60))
        #expect(ExportData.slug(.string(String(repeating: "a", count: 59) + "--b")) == String(repeating: "a", count: 59) + "-")
        // İ lowers to i and a combining dot; the Kelvin sign to k.
        #expect(ExportData.slug("\u{130}stanbul") == "i-stanbul")
        #expect(ExportData.slug("\u{212A}elvin") == "kelvin")
    }

    @Test func theFilesAndTheirTypes() throws {
        let t = Self.tracker(.number, ["name": "Morning Run!", "scale": 1])
        let now = Self.cal.make(2026, 9, 18, 20, 20)
        let csv = ExportData.trackerCsvFile(t, [], cal: Self.cal, now: now)
        #expect(csv.name == "morning-run.csv" && csv.mime == "text/csv;charset=utf-8")
        #expect(String(decoding: csv.data, as: UTF8.self) == "date,value,unit,note,auto,backfill")
        let json = ExportData.trackerJsonFile(t, [], now: now)
        #expect(json.name == "morning-run.json" && json.mime == "application/json")
        #expect(String(decoding: json.data, as: UTF8.self) == """
            {
              "exportedAt": "2026-10-18T19:20:00.000Z",
              "tracker": {
                "uri": "\(t.uri)",
                "value": {
                  "name": "Morning Run!",
                  "scale": 1
                }
              },
              "entries": []
            }
            """)
        let all = ExportData.exportAllFile(StoreSnapshot(), now: now)
        #expect(all.name == "tracker-data.json" && all.mime == "application/json")
    }

    // MARK: - 05 §5.11: the whole account

    @Test func theDocumentsKeysInTheJSsOrder() throws {
        let doc = ExportData.exportDocument(StoreSnapshot(), now: Self.cal.make(2026, 9, 18, 20, 20))
        guard case .object(let members) = doc else { Issue.record("the document is no object"); return }
        #expect(members.map(\.key) == [
            "exportedAt", "trackers", "entriesByTracker", "folders", "challenges", "participations", "follows", "likes", "blocks",
            "dashboards", "widgets", "preferences", "profile", "progress", "referral", "runningTimer", "checkins", "checkinRecords",
        ])
        let json = doc.json.objectValue ?? [:]
        #expect(json["exportedAt"] == "2026-10-18T19:20:00.000Z")
        #expect(json["trackers"] == .array([]) && json["entriesByTracker"] == .object([:]))
        #expect(json["preferences"] == .null && json["runningTimer"] == .null)
    }

    @Test func aRunningClockHasAllFourKeys() {
        let now = Self.cal.make(2026, 9, 18, 20, 20)
        let u = "at://did:plc:test/to.atpota.tracker.time/reading"
        let bare = ExportData.exportDocument(StoreSnapshot(runningTimer: RunningClock(trackerUri: u, startedAt: "2026-10-18T19:00:00.000Z")), now: now)
        #expect(Self.member(bare, "runningTimer")
            == .object([.init("trackerUri", .string(u)), .init("startedAt", .string("2026-10-18T19:00:00.000Z")), .init("category", .null), .init("note", .null)]))
        let novel = ExportData.exportDocument(
            StoreSnapshot(runningTimer: RunningClock(trackerUri: u, startedAt: "2026-10-18T19:00:00.000Z", category: "Novel")), now: now)
        #expect(Self.member(novel, "runningTimer")
            == .object([.init("trackerUri", .string(u)), .init("startedAt", .string("2026-10-18T19:00:00.000Z")), .init("category", .string("Novel")), .init("note", .null)]))
    }

    /// check-you's "Download my data holds every record kind the store
    /// loads", over the preview account (F-preview-london).
    @Test func downloadMyDataHoldsEveryRecordKindTheStoreLoads() throws {
        let url = try #require(Bundle.module.url(forResource: "preview-london-2026-10-18T2020", withExtension: "json", subdirectory: "Fixtures"))
        let file = try TrackerJSON.decode(Data(contentsOf: url))
        let entry = try #require(file.objectValue?["variants"]?.objectValue?["artboard"]?.objectValue)
        let snapshot = try #require(entry["snapshot"]?.objectValue)
        let state = StoreSnapshot(json: .object(snapshot), did: try #require(entry["did"]?.stringValue))
        let now = Self.cal.make(2026, 9, 18, 20, 20)
        let doc = ExportData.exportDocument(state, now: now)
        let json = try #require(doc.json.objectValue)
        for key in snapshot.keys { #expect(json[key] != nil, "the export keeps \(key)") }
        #expect(json["exportedAt"]?.stringValue == ISOTime.string(now))
        #expect(json["blocks"]?.arrayValue?.count == 2)
        #expect(json["profile"]?.objectValue?["value"]?.objectValue?["displayName"] == "Alex Rivera")
        #expect((json["checkinRecords"]?.arrayValue?.count ?? 0) > 0)
        // Nothing device-local leaks in: the check-in times live on the device (D-1).
        let text = String(decoding: ExportData.exportAllFile(state, now: now).data, as: UTF8.self)
        for key in ["times", "window", "remind", "later"] { #expect(!text.contains("\"\(key)\":"), "no \(key) in the export") }
        // An empty account.
        let empty = try #require(ExportData.exportDocument(StoreSnapshot(), now: now).json.objectValue)
        let four: [JSONValue?] = [empty["trackers"], empty["entriesByTracker"], empty["preferences"], empty["runningTimer"]]
        let want: [JSONValue?] = [.array([]), .object([:]), .null, .null]
        #expect(four == want)
    }

    /// A record is written as the JS store holds it: `cid` on every record
    /// (`null` until a load gives one, as an optimistic record has it), no
    /// `collection`, `space` only in a space. The JS's own text
    /// (`JSON.stringify(exportDocument(state, now).trackers[k])`,
    /// TZ=Europe/London).
    @Test func aRecordIsTheJSStoresEnvelope() {
        let space = "at://did:plc:test/space/to.atpota.tracker.personal/self"
        let state = StoreSnapshot(
            trackers: [
                RepoRecord(uri: "at://did:plc:test/to.atpota.tracker.number/run", rkey: "run", cid: "bafyrun",
                           collection: TrackerCollection.number.nsid, value: ["name": "Run"]),
                RepoRecord(uri: "\(space)/did:plc:test/to.atpota.tracker.list/j", rkey: "j", collection: TrackerCollection.list.nsid,
                           space: space, value: ["name": "J"]),
            ],
            follows: [RepoRecord(uri: "at://did:plc:test/to.atpota.tracker.follow/f1", rkey: "f1", collection: TrackerCollection.follow.nsid,
                                 value: ["subject": "did:plc:s1"])])
        let doc = ExportData.exportDocument(state, now: Self.cal.make(2026, 9, 18, 20, 20))
        guard case .array(let trackers)? = Self.member(doc, "trackers"), case .array(let follows)? = Self.member(doc, "follows") else {
            Issue.record("no trackers or follows"); return
        }
        #expect((trackers + follows).map { $0.stringify() } == [
            #"{"substrate":"number","uri":"at://did:plc:test/to.atpota.tracker.number/run","cid":"bafyrun","rkey":"run","value":{"name":"Run"}}"#,
            #"{"substrate":"list","uri":"at://did:plc:test/space/to.atpota.tracker.personal/self/did:plc:test/to.atpota.tracker.list/j","cid":null,"rkey":"j","space":"at://did:plc:test/space/to.atpota.tracker.personal/self","value":{"name":"J"}}"#,
            #"{"uri":"at://did:plc:test/to.atpota.tracker.follow/f1","cid":null,"rkey":"f1","value":{"subject":"did:plc:s1"}}"#,
        ])
    }

    /// The files' `async` forms run off the caller's actor (00 §6.1) and
    /// answer what the plain ones do.
    @Test func theAsyncFilesAreThePlainOnes() async {
        let now = Self.cal.make(2026, 9, 18, 20, 20)
        let t = Self.tracker(.number, ["name": "Run", "unit": "km", "scale": 1])
        let e = Self.entries([["date": "2026-10-18", "value": 51]])
        let state = StoreSnapshot(trackers: [t], entriesByTracker: [t.uri: e])
        let csv: ExportFile = await ExportData.trackerCsvFile(t, e, cal: Self.cal, now: now)
        let json: ExportFile = await ExportData.trackerJsonFile(t, e, now: now)
        let all: ExportFile = await ExportData.exportAllFile(state, now: now)
        #expect(csv == Self.plainCsvFile(t, e, now: now))
        #expect(json == Self.plainJsonFile(t, e, now: now))
        #expect(all == Self.plainAllFile(state, now: now))
    }

    // The plain forms, from a synchronous context (where the plain overload is the one picked).
    private static func plainCsvFile(_ t: TrackerRef, _ e: [EntryRef], now: Date) -> ExportFile {
        ExportData.trackerCsvFile(t, e, cal: cal, now: now)
    }

    private static func plainJsonFile(_ t: TrackerRef, _ e: [EntryRef], now: Date) -> ExportFile {
        ExportData.trackerJsonFile(t, e, now: now)
    }

    private static func plainAllFile(_ state: StoreSnapshot, now: Date) -> ExportFile {
        ExportData.exportAllFile(state, now: now)
    }

    private static func member(_ doc: OrderedJSON, _ key: String) -> OrderedJSON? {
        guard case .object(let members) = doc else { return nil }
        return members.first { $0.key == key }?.value
    }

    // MARK: - The web's answers

    @Test func everyRowOfTheExportFixture() throws {
        let fixture = try X.load("js-readers-late-export")
        var m = Mismatches()
        for row in try F.rows(fixture["csv"]) {
            let name = try F.string(row["name"])
            let text = ExportData.trackerCsv(try X.tracker(row["tracker"]), try X.entries(row["entries"]), ctx: try X.context(row["ctx"]),
                                             cal: Self.cal, now: try X.instant(row["now"]))
            m.checkText(text, try F.string(row["csv"]), "csv \(name)")
        }
        for (index, row) in try F.rows(fixture["downloads"]).enumerated() {
            let tracker = try X.tracker(row["tracker"])
            let entries = try X.entries(row["entries"])
            let now = try X.instant(row["now"])
            try Self.checkFile(&m, ExportData.trackerCsvFile(tracker, entries, cal: Self.cal, now: now), row["csv"], "downloads[\(index)] csv")
            try Self.checkFile(&m, ExportData.trackerJsonFile(tracker, entries, now: now), row["json"], "downloads[\(index)] json")
        }
        for row in try F.rows(fixture["documents"]) {
            let state = StoreSnapshot(json: row["state"] ?? .null, did: X.did)
            try Self.checkFile(&m, ExportData.exportAllFile(state, now: try X.instant(row["now"])), row["file"], "documents \(try F.string(row["name"]))")
        }
        m.report("exportData.js")
        if X.committed { #expect(m.checked > 150, "the export fixture has lost rows (\(m.checked) checked)") }
    }

    private static func checkFile(_ m: inout Mismatches, _ file: ExportFile, _ want: JSONValue?, _ row: String) throws {
        let want = try F.object(want)
        m.checkText(file.name, try F.string(want["name"]), "\(row) name")
        m.checkText(file.mime, try F.string(want["mime"]), "\(row) mime")
        m.checkText(String(decoding: file.data, as: UTF8.self), try F.string(want["content"]), "\(row) content")
    }
}
