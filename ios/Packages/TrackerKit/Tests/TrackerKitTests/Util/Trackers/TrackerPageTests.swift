// TrackerPage: why a record isn't here (docs/ios/port/05-utils-trackers.md
// §5.5, `missingState`, `remoteReadFailure`; scripts/check-trackers.mjs
// `states and loose ends`, check-preview-social.mjs), and the goal's pace
// (§5.5.2; check-goal-pace.mjs, Europe/London, en-US, a metric viewer unless a
// row says otherwise; its computed rows are Node 22's).

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import TrackerKit

@Suite struct TrackerPageTests {
    @Test func missingState() {
        let at = Date(timeIntervalSince1970: 5)
        let rows: [(LoadStatus?, Date?, Date?, Bool, MissingState)] = [
            (.idle, nil, nil, true, .wait), (.loading, nil, nil, true, .wait), (.loading, nil, nil, false, .wait),
            (.error, nil, nil, true, .failed), (.error, nil, at, true, .failed), (.error, nil, nil, false, .offline),
            // A snapshot, its load still out.
            (.ready, nil, nil, true, .wait), (.ready, nil, nil, false, .offline),
            // Its load failed or was partial.
            (.ready, nil, at, true, .failed), (.ready, nil, at, false, .offline),
            (.ready, at, at, true, .gone), (.ready, at, at, false, .gone), (.ready, at, nil, true, .gone),
            (nil, nil, nil, true, .wait),
        ]
        for (status, loaded, settled, online, want) in rows {
            #expect(TrackerPage.missingState(LoadFacts(status: status, loadedAt: loaded, settledAt: settled), online: online) == want,
                    "\(status?.rawValue ?? "nil") \(loaded != nil) \(settled != nil) \(online)")
        }
    }

    // MARK: The Goal row (§2.5.1; check-trackers, check-spaces, check-goal-pace)

    static func goalRow(_ t: TrackerRef, now: Date = GoalPaceTests.NOW, _ system: UnitSystem = .metric) -> String? {
        TrackerPage.goalRowWords(t, now: now, cal: GoalPaceTests.london, locale: GoalPaceTests.en,
                                 viewer: UnitsViewer(system: system, did: "did:plc:me"))
    }
    static func number(_ value: JSONObject, _ goal: JSONObject?) -> TrackerRef {
        var v = value
        v["goal"] = goal.map { .object($0) }
        return GoalPaceTests.record("number", v)
    }

    @Test func theGoalInAFewWords() {
        let km: JSONObject = ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1]
        let sum = { (more: JSONObject) -> JSONObject in (["type": "reach", "aggregation": "sum"] as JSONObject).merging(more) { $1 } }
        let weekly = sum(["targetValue": 200, "period": "week", "scope": "current", "cadence": ["frequency": "weekly"]])
        #expect(Self.goalRow(Self.number(km, weekly)) == "20 km a week")
        let water: JSONObject = ["name": "Water", "inputMethod": "counter", "unit": "glasses", "scale": 0]
        let glasses: JSONObject = ["type": "reach", "aggregation": "latest", "direction": "increase", "targetValue": 8,
                                   "cadence": ["frequency": "daily"]]
        #expect(Self.goalRow(Self.number(water, glasses)) == "8 glasses a day")
        #expect(Self.goalRow(Self.number(water, glasses.filter { $0.key != "direction" })) == "8 glasses a day")
        #expect(Self.goalRow(Self.number(["inputMethod": "rating"], nil)) == "No goal")
        #expect(Self.goalRow(GoalPaceTests.record("project", ["name": "Kitchen reno"])) == nil)
        #expect(Self.goalRow(Self.number(km, sum(["targetValue": 4000]))) == "400 km in all")
        #expect(Self.goalRow(Self.number(km, sum(["targetValue": 80, "cadence": ["frequency": "daily"]]))) == "8 km a day")
        let kg: JSONObject = ["name": "Weight", "inputMethod": "value", "unit": "kg", "scale": 1]
        let down: JSONObject = ["type": "reach", "aggregation": "latest", "direction": "decrease", "targetValue": 700,
                                "cadence": ["frequency": "daily"]]
        #expect(Self.goalRow(Self.number(kg, down)) == "70 kg", "one to come down to has no day")
    }

    @Test func theGoalRowSaysItsSpan() {
        typealias G = GoalPaceTests
        let goal: JSONObject = ["type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24,
                                "deadline": G.stamp("2026-12-31"), "startDate": G.stamp("2026-01-01")]
        #expect(Self.goalRow(G.books(goal)) == "24 books in all by Dec 31")
        #expect(Self.goalRow(G.books(goal.filter { $0.key != "deadline" })) == "24 books in all")
        #expect(Self.goalRow(G.books(["type": "reach", "aggregation": "sum", "targetValue": 20, "scope": "current",
                                      "period": "week", "deadline": G.stamp("2026-12-31")])) == "20 books a week")
        let fromStart = goal.merging(["countFrom": "start"]) { $1 }
        #expect(Self.goalRow(G.books(fromStart)) == "24 books from Jan 1 to Dec 31")
        #expect(Self.goalRow(G.books(fromStart.filter { $0.key != "deadline" })) == "24 books since Jan 1")
        #expect(Self.goalRow(G.books(goal.merging(["countFrom": "all"]) { $1 })) == "24 books in all by Dec 31")
        // A tracker's own `createdAt` starts a total with no start date.
        #expect(Self.goalRow(G.books(fromStart.filter { $0.key != "startDate" })) == "24 books from Jun 1, 2025 to Dec 31")
        let journal = G.record("list", [
            "name": "Journal", "inputMethod": "note",
            "goal": ["type": "reach", "basis": "count", "targetValue": 30, "countFrom": "start",
                     "startDate": G.stamp("2026-11-01"), "deadline": G.stamp("2026-12-31")],
        ])
        #expect(Self.goalRow(journal) == "30 notes from Nov 1 to Dec 31")
    }

    @Test func aMeasuredGoalRow() {
        let run = ReadingsTests.mRun()
        #expect(Self.goalRow(run) == "20 km a week")
        #expect(Self.goalRow(run, .imperial) == "12.43 mi a week")
    }

    @Test func aLatestReadingByTheDay() {
        func daily(_ goal: JSONObject?) -> Bool { TrackerPage.latestPerDay(goal.map(Goal.init(raw:))) }
        let cadence: JSONObject = ["cadence": ["frequency": "daily"]]
        #expect(daily(cadence) && daily(["aggregation": "latest", "period": "day"]))
        #expect(!daily(cadence.merging(["direction": "decrease"]) { $1 }))
        #expect(!daily(cadence.merging(["aggregation": "sum"]) { $1 }))
        #expect(!daily([:]) && !daily(["cadence": ["frequency": "weekly"]]) && !daily(nil))
    }

    /// An error only its words describe (a JS `Error` with a message).
    private struct Said: Error, CustomStringConvertible { let description: String }

    @Test func aReadThatThrew() {
        let http = { (status: Int?) in HTTPStatusError(status: status, message: "getRecord") }
        for status in [400, 404, 410, 302] { #expect(TrackerPage.remoteReadFailure(http(status)) == .missing, "\(status)") }
        for status in [408, 429, 500, 502, 503] { #expect(TrackerPage.remoteReadFailure(http(status)) == .failed, "\(status)") }
        #expect(TrackerPage.remoteReadFailure(XRPCError(status: 404, code: "RecordNotFound", message: "")) == .missing)
        #expect(TrackerPage.remoteReadFailure(XRPCError(status: 404, code: nil, message: "")) == .failed)
        #expect(TrackerPage.remoteReadFailure(XRPCError(status: 502, code: nil, message: "")) == .failed)
        #expect(TrackerPage.remoteReadFailure(XRPCError.notAuthenticated) == .missing)

        let said: [(String, RemoteReadFailure)] = [
            ("PLC directory lookup failed: HTTP 404", .missing), ("PLC directory lookup failed: HTTP 410", .missing),
            ("PLC directory lookup failed: HTTP 503", .failed), ("Failed to resolve handle old.example.com: HTTP 400", .missing),
            ("Unsupported DID method: did:key:z6Mk", .missing), ("No PDS endpoint found for did:plc:x (did:plc:x)", .missing),
            ("HTTP 4040", .missing), ("HTTP 404x", .missing), ("oops HTTP 200", .missing), ("", .missing),
            // Computed: `\b` after three digits, and the first place the whole of it fits.
            ("HTTP 5030", .missing), ("HTTP 503_", .missing), ("HTTP 503é", .failed), ("HTTP 50 HTTP 503", .failed),
            ("HTTP HTTP 502.", .failed), ("http 502", .missing), ("HTTP 000", .missing),
        ]
        for (words, want) in said {
            #expect(TrackerPage.remoteReadFailure(Said(description: words)) == want, "\(words)")
            #expect(TrackerPage.remoteReadFailure(HTTPStatusError(status: nil, message: words)) == want, "\(words)")
        }
        // A zero status falls through to the words, and a real one wins over them.
        #expect(TrackerPage.remoteReadFailure(HTTPStatusError(status: 0, message: "HTTP 502")) == .failed)
        #expect(TrackerPage.remoteReadFailure(HTTPStatusError(status: 404, message: "HTTP 502")) == .missing)

        // Nothing answered, or not in JSON.
        #expect(TrackerPage.remoteReadFailure(URLError(.notConnectedToInternet)) == .failed)
        #expect(TrackerPage.remoteReadFailure(URLError(.timedOut)) == .failed)
        #expect(TrackerPage.remoteReadFailure(CancellationError()) == .failed)
        #expect(throws: OrderedJSON.ParseError.self) { try TrackerJSON.decode(Data("<html>".utf8)) }
        do { _ = try TrackerJSON.decode(Data("<html>".utf8)) } catch { #expect(TrackerPage.remoteReadFailure(error) == .failed) }
        #expect(TrackerPage.remoteReadFailure(DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: ""))) == .failed)
    }

    // MARK: The goal's pace (§5.5.2)

    typealias G = GoalPaceTests

    static func words(_ t: TrackerRef, _ system: UnitSystem = .metric) -> GoalFigureFormatter {
        TrackerPage.goalFigureWords(t, goal: t.goal, locale: G.en, viewer: UnitsViewer(system: system, did: "did:plc:me"))
    }
    static func reading(_ t: TrackerRef, _ entries: [EntryRef]?, now: Date = G.NOW, partsState: PartsState? = nil,
                        carriesFigure: Bool = false, line: String? = nil) -> PaceReading? {
        TrackerPage.paceReading(t, entries, now: now, cal: G.london, locale: G.en, partsState: partsState,
                                carriesFigure: carriesFigure, line: line, viewer: G.viewer)
    }
    static func clause(_ t: TrackerRef, _ entries: [EntryRef]?, now: Date = G.NOW, line: String? = nil) -> String {
        TrackerPage.paceClause(t, entries, now: now, cal: G.london, locale: G.en, line: line, viewer: G.viewer)
    }
    static func sections(_ t: TrackerRef, _ entries: [EntryRef]?, now: Date = G.NOW) -> GoalPlanSections? {
        TrackerPage.goalPlanSections(t, entries, now: now, cal: G.london, locale: G.en, viewer: G.viewer)
    }

    /// Reading, a form of pages and a title.
    static func pagesOf(_ goal: JSONObject, _ over: JSONObject = [:]) -> TrackerRef {
        let value: JSONObject = [
            "name": "Reading", "inputMethod": "form", "createdAt": "2026-01-01T10:00:00Z", "goal": .object(goal),
            "fields": [["key": "pages", "label": "Pages", "type": "number", "unit": "pages", "scale": 0],
                       ["key": "title", "label": "Title", "type": "text"]],
        ]
        return G.record("dataset", value.merging(over) { $1 }, rkey: "p")
    }
    /// A reach on how many.
    static func count(_ n: Int) -> JSONObject { ["type": "reach", "basis": "count", "targetValue": .int(n)] }
    static let weight = G.weight(G.weightGoal)

    @Test func theFiguresAGoalPrintsIn() {
        let books = Self.words(G.T)
        #expect([books(23), books(1), books(23, bare: true), books(24, trim: true)] == ["23 books", "1 books", "23", "24 books"])
        #expect(books.amount(23) == 23)

        let kg = Self.words(Self.weight)
        #expect([kg(78), kg(75, trim: true), kg(1.9), kg(78, bare: true), kg(1.234, places: 2), kg(-1.2)]
            == ["78.0 kg", "75 kg", "1.9 kg", "78.0", "1.23 kg", "1.2 kg"])
        #expect(kg.amount(-1.25) == 1.25)

        let notes = Self.words(G.journalOf(Self.count(10)))
        #expect([notes(1), notes(3), notes(3.6)] == ["1 note", "3 notes", "4 notes"])
        let picks = Self.words(G.record("list", ["inputMethod": "choice", "goal": .object(Self.count(10))]))
        #expect([picks(1), picks(2)] == ["1 pick", "2 picks"])

        let clock = Self.words(G.clockOf(["type": "reach", "aggregation": "sum", "targetValue": 36000]))
        #expect([clock(42780), clock(3600, trim: true)] == ["11h 53m", "1h"])
        #expect(clock.amount(5400) == 1.5)

        let days = Self.words(G.books(["type": "reach", "aggregation": "sum", "targetValue": 80],
                                      ["inputMethod": "toggle", "unit": ""]))
        #expect([days(1), days(72)] == ["1 day", "72 days"])

        let pages = Self.words(Self.pagesOf(["type": "reach", "basis": "field", "key": "pages", "aggregation": "sum",
                                             "targetValue": 500]))
        #expect([pages(250), pages(1)] == ["250 pages", "1 pages"])
        let rows = Self.words(Self.pagesOf(Self.count(10)))
        #expect([rows(1), rows(3)] == ["1 row", "3 rows"])
        let total = Self.words(Self.pagesOf(["type": "reach", "basis": "rollup", "key": "vol", "aggregation": "sum",
                                             "targetValue": 500],
                                            ["rollups": [["key": "vol", "label": "Volume", "expr": "pages * 2"]]]))
        #expect([total(12.345), total(12.5, trim: true), total(3, bare: true)] == ["12.35", "12.5", "3.00"])

        let matches = Self.words(G.record("game", ["goal": .object(Self.count(20))]))
        #expect([matches(1), matches(2.4), matches(2.4, places: 1)] == ["1 match", "2 matches", "2.4 matches"])
        let runs = Self.words(G.record("dataset", ["entryMode": "workout", "sport": "run", "goal": .object(Self.count(20))]))
        #expect([runs(1), runs(3)] == ["1 run", "3 runs"])
    }

    @Test func aDistancesFigures() {
        let measured = G.books(["type": "reach", "aggregation": "sum", "targetValue": 500_000_000],
                               ["name": "Run", "unit": "m", "scale": 3, "dimension": "distance"])
        let km = Self.words(measured)
        #expect([km(42195), km(500_000, trim: true), km(42195, bare: true), km(500_000, bare: true, trim: true),
                 km(2412.5, places: 1)] == ["42.20 km", "500 km", "42.20", "500", "2.41 km"], "places is ignored")
        #expect(km.amount(42195) == 42.195)
        let mi = Self.words(measured, .imperial)
        #expect([mi(42195), mi(500_000, trim: true), mi(42195, bare: true), mi(500_000, bare: true, trim: true),
                 mi(2412.5, places: 1)] == ["26.22 mi", "310.69 mi", "26.22", "310.69", "1.50 mi"])
        #expect(mi.amount(42195) == 26.218757456454306)

        let typed = Self.words(G.books(["type": "reach", "aggregation": "sum", "targetValue": 5000],
                                       ["name": "Run", "unit": "km", "scale": 1]))
        #expect([typed(10), typed(10, trim: true), typed(2.08, places: 1), typed(12.34, bare: true), typed(1234.5)]
            == ["10.0 km", "10 km", "2.1 km", "12.3", "1234.5 km"])

        let posts = Self.words(G.books(["type": "reach", "aggregation": "sum", "targetValue": 100],
                                       ["name": "Posts", "unit": "posts",
                                        "connection": ["collection": "app.bsky.feed.post", "metric": "count"]]))
        #expect([posts(1), posts(2)] == ["1 post", "2 posts"])
    }

    @Test func theHeadCarriesANumbersGoal() {
        #expect(TrackerPage.headCarriesGoal(G.T))
        #expect(!TrackerPage.headCarriesGoal(G.journalOf(Self.count(10))))
        #expect(!TrackerPage.headCarriesGoal(G.books(["type": "reach"])), "no target")
        #expect(!TrackerPage.headCarriesGoal(G.books(["type": "limit", "targetValue": 2])))
        #expect(!TrackerPage.headCarriesGoal(G.books(nil)))
    }

    @Test func theSectionsOfAPlan() throws {
        typealias Row = GoalPace.PaceRow
        typealias Words = GoalPace.CheckpointWords
        func checkpoints(_ rows: [Words], _ meta: String = "") -> CheckpointsSection { .init(meta: meta, rows: rows) }

        #expect(Self.sections(G.T, G.BOOK_DAYS) == GoalPlanSections(
            pace: PaceSection(meta: "", line: "", rows: [Row(title: "To get there", value: "1 books in 15 days")]),
            checkpoints: checkpoints([Words(title: "10 books by Jun 30", subtitle: "", value: "Reached Apr 10"),
                                      Words(title: "Almost there", subtitle: "20 books", value: "Reached Sep 10")]),
            restart: false, addNext: true))

        let behind = try #require(Self.sections(G.T, Array(G.BOOK_DAYS[0 ..< 9])))
        #expect(behind.pace?.rows == [Row(title: "At this rate", value: "19 books by Dec 31"),
                                      Row(title: "To get there", value: "2.3 books a week")])
        #expect(behind.checkpoints?.rows.last?.value == "1 books to go")
        #expect(!behind.restart && !behind.addNext)

        #expect(Self.sections(G.T, G.BOOK_DAYS, now: G.LATER) == GoalPlanSections(
            pace: PaceSection(meta: "", line: "", rows: [], again: "Started again, it would run from Jan 1 to Dec 31."),
            checkpoints: checkpoints([Words(title: "10 books by Jun 30, 2026", subtitle: "", value: "Reached Apr 10, 2026"),
                                      Words(title: "Almost there", subtitle: "20 books", value: "Reached Sep 10, 2026")]),
            restart: true, addNext: false))

        let early = try #require(Self.sections(G.T, G.BOOK_DAYS + [G.day("2026-12-14", 2)]))
        #expect(early.pace == PaceSection(meta: "", line: "", rows: [Row(title: "Reached", value: "Dec 14")],
                                          again: "Started again, it would run from Dec 17 to Dec 16, 2027."))
        #expect(early.restart && !early.addNext)

        let journal = G.journalOf(["type": "reach", "basis": "count", "targetValue": 10, "countFrom": "start",
                                   "startDate": G.stamp("2026-11-01"), "deadline": G.stamp("2026-12-31"),
                                   "checkpoints": [["value": 5, "date": G.stamp("2026-11-30")]]])
        #expect(Self.sections(journal, G.NOTES) == GoalPlanSections(
            pace: PaceSection(meta: "3 of 10 notes", line: "3 notes behind the pace for Dec 31.",
                              rows: [Row(title: "At this rate", value: "3 notes by Dec 31"),
                                     Row(title: "To get there", value: "3.3 notes a week")]),
            checkpoints: checkpoints([Words(title: "5 notes by Nov 30", subtitle: "", value: "Missed by 3 notes")]),
            restart: false, addNext: true))
    }

    @Test func theSectionsOfAReadingAndOfNoDate() {
        typealias Row = GoalPace.PaceRow
        #expect(Self.sections(Self.weight, [G.day("2026-09-28", 820), G.day("2026-10-15", 800), G.day("2026-12-15", 745)])
            == GoalPlanSections(pace: PaceSection(meta: "", line: "", rows: [Row(title: "Reached", value: "Dec 15")]),
                                checkpoints: nil, restart: false, addNext: false))
        #expect(Self.sections(Self.weight, G.READS) == GoalPlanSections(
            pace: PaceSection(meta: "", line: "", rows: [Row(title: "At this rate", value: "77.3 kg by Dec 31"),
                                                         Row(title: "To get there", value: "1.4 kg a week")]),
            checkpoints: nil, restart: false, addNext: true))
        let noDate = G.books(G.booksGoal(["checkpoints": [["value": 10, "date": G.stamp("2026-06-30")]]], drop: ["deadline"]))
        #expect(Self.sections(noDate, G.BOOK_DAYS) == GoalPlanSections(
            pace: nil, checkpoints: CheckpointsSection(meta: "", rows: [
                GoalPace.CheckpointWords(title: "10 books by Jun 30", subtitle: "", value: "Reached Apr 10"),
            ]), restart: false, addNext: true))
        #expect(Self.sections(G.books(["type": "reach", "aggregation": "sum", "targetValue": 24]), G.BOOK_DAYS) == nil)
        #expect(Self.sections(G.T, nil) == nil)
    }

    @Test func thePaceInAFewWords() {
        let few = Array(G.BOOK_DAYS[0 ..< 7])
        #expect(Self.reading(G.T, few) == PaceReading(figure: "15 of 24 books", pace: "7 books behind the pace"))
        #expect(Self.clause(G.T, few) == "7 books behind the pace")
        let past = PaceReading(figure: "23 of 24 books", pace: "past Dec 31, 2026")
        #expect(Self.reading(G.T, G.BOOK_DAYS, now: G.LATER, carriesFigure: true) == past)
        #expect(Self.reading(G.T, G.BOOK_DAYS, now: G.LATER, line: "23 of 24 books") == past)
        #expect(Self.clause(G.T, G.BOOK_DAYS, now: G.LATER, line: "37 today") == "1 books to go, past Dec 31, 2026",
                "a line that doesn't print the goal")
        #expect(Self.reading(G.T, G.BOOK_DAYS, now: G.LATER)
            == PaceReading(figure: "23 of 24 books", pace: "1 books to go, past Dec 31, 2026"))
        #expect(Self.reading(G.T, nil) == nil)
        #expect(Self.clause(G.T, nil) == "")
        let noPlan = G.books(["type": "reach", "aggregation": "sum", "targetValue": 24])
        #expect(Self.reading(noPlan, G.BOOK_DAYS) == nil)
        #expect(Self.clause(noPlan, G.BOOK_DAYS) == "")
        #expect(Self.reading(Self.weight, []) == nil, "no reading yet")
        let journal = G.journalOf(["type": "reach", "basis": "count", "targetValue": 10, "countFrom": "start",
                                   "startDate": G.stamp("2026-11-01"), "deadline": G.stamp("2026-12-31")])
        #expect(Self.reading(journal, G.NOTES) == PaceReading(figure: "3 of 10 notes", pace: "4 notes behind the pace"))
    }

    /// A goal on a private column waits for the owner's parts (D-26): no pace
    /// from half the rows.
    @Test func aPaceWaitsForThePrivateParts() {
        let goal: JSONObject = ["type": "reach", "basis": "field", "key": "pages", "aggregation": "sum", "targetValue": 500,
                                "deadline": G.stamp("2026-12-31")]
        let reads = Self.pagesOf(goal, ["fields": [["key": "pages", "label": "Pages", "type": "number", "unit": "pages",
                                                    "scale": 0, "visibility": "private"]]])
        let row = EntryRef(uri: "at://did:plc:me/to.atpota.tracker.entry/r1", rkey: "r1", collection: "to.atpota.tracker.entry",
                           value: ["date": "2026-02-01", "fields": [["key": "pages", "value": 100]]])
        #expect(Self.reading(reads, [row]) == nil, "not read yet")
        #expect(Self.reading(reads, [row], partsState: PartsState(read: false, reachable: false)) == nil, "not here")
        #expect(Self.reading(reads, [row], partsState: PartsState(read: true, reachable: true))
            == PaceReading(figure: "100 of 500 pages", pace: "379 pages behind the pace"))
    }

    /// An entry's day that doesn't parse gives a plan with no line (C-237):
    /// the figure stands, the pace says nothing.
    @Test func aDayThePlanCantRead() {
        let entries = [G.day("2026-12-1", 800)]
        #expect(Self.reading(Self.weight, entries) == PaceReading(figure: "80.0 of 75 kg", pace: ""))
        #expect(Self.clause(Self.weight, entries) == "")
        #expect(Self.sections(Self.weight, entries) == GoalPlanSections(pace: nil, checkpoints: nil, restart: false, addNext: true))
        // Met on such a day: Start again still has its section.
        let met = Self.sections(G.T, G.BOOK_DAYS + [G.day("junk", 5)])
        #expect(met?.pace == PaceSection(meta: "", line: "", rows: [],
                                         again: "Started again, it would run from Dec 17 to Dec 16, 2027."))
    }
}
