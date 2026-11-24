import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import TrackerKit

/// `TrackerPage`'s head (05 §2.5.1, §2.5.8): the visibility words, the Goal
/// row, the check-ins that ask, a foreign copy, a list's words, the period a
/// figure counts over, `missingState` and `remoteReadFailure`, with 05
/// §5.5's head rows (check-trackers over F-preview-utc, check-spaces,
/// check-preview-social) and the web's answers for drawn inputs
/// (`js-kept-page-head.json`, `js-kept-page-states.json`).
///
/// Unit 2k2 adds the page's own cases (`heroModel` to `mainAction`) to
/// this suite.
@Suite struct TrackerPageTests {
    private typealias F = JSAnalyticsFixture
    private typealias X = JSKeptPageFixture
    private static let page = TrackerPage(cal: X.london, locale: X.enUS)

    /// A variant of F-preview-utc: its trackers and its check-ins.
    private struct Preview {
        let trackers: [TrackerRef]
        let checkins: [CheckinDef]

        init(_ variant: String = "artboard") throws {
            let url = try #require(Bundle.module.url(forResource: "preview-utc-2026-10-18T2020", withExtension: "json", subdirectory: "Fixtures"))
            let root = try F.object(try TrackerJSON.decode(Data(contentsOf: url)))
            let held = try F.object(try F.object(root["variants"])[variant])
            let did = try F.string(held["did"])
            let snapshot = try F.object(held["snapshot"])
            trackers = try F.rows(snapshot["trackers"]).map {
                try RepoRecord(persisted: $0, defaultCollection: TrackerCollection.number.nsid, did: did)
            }
            let setup = try F.object(try F.object(snapshot["checkins"])["value"])
            checkins = try F.rows(setup["checkins"]).map(CheckinDef.init(raw:))
        }

        func callAsFunction(_ name: String) throws -> TrackerRef {
            try #require(trackers.first { $0.tracker.name == name }, "no tracker \(name)")
        }
    }

    private static let spaceUri = "at://did:plc:x/space/to.atpota.tracker.personal/self/did:plc:x/to.atpota.tracker.number/1"

    private static func record(_ value: JSONObject, uri: String = "at://did:plc:t/to.atpota.tracker.number/x") -> TrackerRef {
        RepoRecord(uri: uri, rkey: "x", collection: TrackerCollection.number.nsid, value: value)
    }

    private static func checkin(_ raw: JSONObject) -> CheckinDef {
        CheckinDef(raw: raw)
    }

    // MARK: - 05 §5.5: visibility

    @Test func theThreeVisibilityWords() throws {
        let T = try Preview()
        #expect(TrackerPage.visibilityOf(try T("Run")).word == "Public")
        #expect(TrackerPage.visibilityOf(try T("Run")).kind == .public)
        #expect(TrackerPage.visibilityOf(try T("Mood")).word == "Off your profile")
        let space = TrackerPage.visibilityOf(Self.record([:], uri: Self.spaceUri))
        #expect(space.kind == .space && space.word == "A private space")
        #expect(TrackerPage.visibilityOf(Self.record([:])) == VisibilityWords(kind: .offProfile, word: "Off your profile"))
        #expect(TrackerPage.visibilityOf(nil).kind == .offProfile)
        #expect(VisibilityKind.offProfile.rawValue == "off-profile")
        #expect(VisibilityKind.allCases.map(\.rawValue) == ["public", "off-profile", "space"])
    }

    @Test func aTrackerIsInASpaceByItsFieldOrItsAddress() {
        #expect(TrackerPage.inSpace(Self.record([:], uri: Self.spaceUri)))
        var fielded = Self.record([:])
        fielded.space = "at://did:plc:x/space/to.atpota.tracker.personal/self"
        #expect(TrackerPage.inSpace(fielded))
        fielded.space = ""
        #expect(!TrackerPage.inSpace(fielded))
        #expect(!TrackerPage.inSpace(nil))
    }

    // MARK: - 05 §5.5: the Goal row

    @Test func theGoalRow() throws {
        let T = try Preview()
        #expect(Self.page.goalRowWords(try T("Run")) == "20 km a week")
        #expect(Self.page.goalRowWords(try T("Water")) == "8 glasses a day")
        #expect(Self.page.goalRowWords(try T("Mood")) == "No goal")
        #expect(Self.page.goalRowWords(try T("Kitchen reno")) == nil)
    }

    /// check-spaces: a cloned challenge goal, a sum with no cadence, reads
    /// as a total; a sum per week reads a week; one with a cadence keeps it.
    @Test func aMembersTrackerInAGroup() {
        let crew = { (goal: JSONObject) in
            Self.record(["name": "Crew km", "inputMethod": "value", "unit": "km", "scale": 1, "goal": .object(goal)],
                        uri: "at://did:plc:rowan/space/to.atpota.tracker.group/x1/did:plc:rowan/to.atpota.tracker.number/t1")
        }
        #expect(Self.page.goalRowWords(crew(["type": "reach", "aggregation": "sum", "targetValue": 4000])) == "400 km in all")
        #expect(Self.page.goalRowWords(crew(["type": "reach", "aggregation": "sum", "targetValue": 200, "period": "week", "scope": "current"]))
            == "20 km a week")
        #expect(Self.page.goalRowWords(crew(["type": "reach", "aggregation": "sum", "targetValue": 80, "cadence": ["frequency": "daily"]]))
            == "8 km a day")
    }

    /// check-trackers' "one figure everywhere": a weight to come down to is
    /// a reading, never per day, whatever cadence or period another client
    /// wrote (05 §0 fact 6).
    @Test func aDecreasingLatestTargetIsNeverPerDay() throws {
        let base: JSONObject = ["type": "reach", "basis": "value", "aggregation": "latest", "direction": "decrease", "targetValue": 700]
        let extras: [JSONObject] = [["cadence": ["frequency": "daily"]], ["period": "day", "scope": "current"],
                                    ["cadence": ["frequency": "daily"], "period": "day"]]
        for extra in extras {
            let goal = base.merging(extra) { _, new in new }
            let scale = Self.record(["name": "Scale", "visibility": "public", "inputMethod": "value", "unit": "kg", "scale": 1,
                                     "goal": .object(goal)], uri: "at://did:plc:t/to.atpota.tracker.number/scale")
            #expect(!TrackerPage.latestPerDay(Goal(raw: goal)), "\(extra)")
            #expect(TrackerPage.goalScopeOf(Goal(raw: goal)) == nil, "\(extra)")
            #expect(Self.page.goalRowWords(scale) == "70 kg", "\(extra)")
        }
        // A climbing per-day target keeps its day, whatever writes it.
        let T = try Preview()
        var glasses = try T("Water")
        var goal = try #require(glasses.value["goal"]?.objectValue)
        goal["direction"] = nil
        glasses.value["goal"] = .object(goal)
        #expect(TrackerPage.latestPerDay(Goal(raw: goal)))
        #expect(TrackerPage.goalScopeOf(Goal(raw: goal)) == .day)
        #expect(Self.page.goalRowWords(glasses) == "8 glasses a day")
    }

    @Test func theScopeOfAFigure() {
        #expect(TrackerPage.goalScopeOf(nil) == nil)
        #expect(TrackerPage.goalScopeOf(Goal(raw: [:])) == nil)
        #expect(TrackerPage.goalScopeOf(Goal(raw: ["aggregation": "sum", "scope": "current", "period": "week"])) == .week)
        #expect(TrackerPage.goalScopeOf(Goal(raw: ["aggregation": "mean", "scope": "current", "period": "month"])) == .month)
        #expect(TrackerPage.goalScopeOf(Goal(raw: ["aggregation": "sum", "scope": "current", "period": "year"])) == nil)
        #expect(TrackerPage.goalScopeOf(Goal(raw: ["aggregation": "sum", "period": "week"])) == nil)
        #expect(TrackerPage.goalScopeOf(Goal(raw: ["aggregation": "", "cadence": ["frequency": "daily"]])) == .day)
        #expect(TrackerPage.scopeWords(.day) == "today" && TrackerPage.scopeWords(.week) == "this week")
        #expect(TrackerPage.scopeWords(.month) == "this month" && TrackerPage.scopeWords(nil) == "")
        #expect(PageGoalScope.allCases.map(\.rawValue) == ["day", "week", "month"])
    }

    // MARK: - 05 §5.5: the check-ins that ask

    @Test func askedIn() throws {
        let T = try Preview()
        #expect(TrackerPage.askedIn(try T("Run"), checkins: T.checkins, healthDevice: nil).words == "Evening check-in")
        #expect(TrackerPage.askedIn(try T("Run"), checkins: T.checkins, healthDevice: nil).href == "evening")
        #expect(TrackerPage.askedIn(try T("Reading"), checkins: T.checkins, healthDevice: nil).words == "Not in a check-in")
        #expect(TrackerPage.askedIn(try T("Reading"), checkins: T.checkins, healthDevice: nil).never == false)
        let mood = TrackerPage.askedIn(try T("Mood"), checkins: T.checkins, healthDevice: nil)
        // The paused one is left out of the words, not the list.
        #expect(mood.list.count == 2)
        #expect(mood.words == "Evening check-in")
    }

    @Test func pausedCheckinsAndNames() throws {
        let T = try Preview()
        let mood = try T("Mood").uri
        let run = try T("Run").uri
        #expect(TrackerPage.askedIn(try T("Mood"), checkins: [Self.checkin(["id": "m", "name": "Mood", "trackers": [.string(mood)], "paused": true])], healthDevice: nil).words
            == "Mood check-in, paused")
        #expect(TrackerPage.askedIn(try T("Run"), checkins: [Self.checkin(["id": "x", "name": "Morning check-in", "trackers": [.string(run)]])], healthDevice: nil).words
            == "Morning check-in")
        let two = TrackerPage.askedIn(try T("Run"), checkins: [
            Self.checkin(["id": "x", "name": "Morning", "trackers": [.string(run)]]),
            Self.checkin(["id": "y", "name": "Evening", "trackers": [.string(run)]]),
        ], healthDevice: nil)
        #expect(two.words == "Morning and Evening" && two.href == nil)
        #expect(TrackerPage.askedIn(try T("Run"), healthDevice: nil).words == "Not in a check-in")
    }

    @Test func aTrackerThatCanNeverBeAsked() throws {
        let C = try Preview("connected")
        #expect(TrackerPage.askedIn(try C("Posts"), checkins: C.checkins, healthDevice: nil).never)
        #expect(TrackerPage.askedIn(try C("Posts"), checkins: C.checkins, healthDevice: nil).words == "")
        #expect(TrackerPage.askedIn(Self.record([:], uri: Self.spaceUri), healthDevice: nil).never)
        // A connection on any substrate.
        let stray = RepoRecord(uri: "at://did:plc:t/to.atpota.tracker.list/s", rkey: "s", collection: TrackerCollection.list.nsid,
                               value: ["connection": ["collection": "app.bsky.feed.post"]])
        #expect(TrackerPage.askedIn(stray, healthDevice: nil).never)
    }

    /// One Apple Health fills in is never asked either (00 C-8), its link
    /// in the record or kept only on this device; one that only saves is.
    @Test func aTrackerAppleHealthFillsIn() throws {
        let T = try Preview()
        let run = try T("Run")
        let local = HealthDeviceState(trackers: [run.uri: HealthDeviceEntry(
            syncHere: true, localLink: ["metric": "restingHeartRate", "direction": "read", "aggregation": "latest"])])
        let asked = TrackerPage.askedIn(run, checkins: T.checkins, healthDevice: local)
        #expect(asked.never && asked.words == "" && asked.href == nil)
        #expect(!TrackerPage.askedIn(run, checkins: T.checkins, healthDevice: nil).never)
        var linked = run
        linked.value["health"] = ["metric": "walkingRunningDistance", "direction": "read", "aggregation": "sum"]
        #expect(TrackerPage.askedIn(linked, checkins: T.checkins, healthDevice: nil).never)
        linked.value["health"] = ["metric": "walkingRunningDistance", "direction": "write"]
        #expect(TrackerPage.askedIn(linked, checkins: T.checkins, healthDevice: nil).words == "Evening check-in")
    }

    @Test func aBareCheckinName() {
        let bare = { (s: String) in TrackerPage.bareCheckinName(.string(s)) }
        #expect(bare("Morning check-in") == "Morning")
        #expect(bare("Evening Check-In") == "Evening")
        #expect(bare(" Lunch checkin ") == "Lunch")
        #expect(bare("Mood  CHECK-IN") == "Mood")
        #expect(bare("Recheck-in") == "Re")
        #expect(bare("check-in") == "")
        #expect(bare("Check in") == "Check in")
        #expect(bare("Weekend check--in") == "Weekend check--in")
        #expect(bare("check-in check-in") == "check-in")
        #expect(TrackerPage.bareCheckinName(nil) == "" && TrackerPage.bareCheckinName(5) == "5")
    }

    // MARK: - 05 §5.5: a foreign copy, a list's words

    @Test func aForeignCopyDropsWhatActsForItsOwner() {
        let foreign = TrackerPage.foreignCopy([
            "name": "X", "share": ["enabled": true, "every": 1], "engagement": "mutuals",
            "milestones": [["id": "a", "title": "Step", "trackerUri": "at://did:plc:o/to.atpota.tracker.number/1", "done": true]],
        ])
        #expect(foreign["share"] == nil && foreign["engagement"] == nil)
        let step = foreign["milestones"]?.arrayValue?.first?.objectValue
        #expect(step?["trackerUri"] == nil && step?["done"] == false && step?["title"] == "Step")
        #expect(TrackerPage.foreignCopy(nil) == [:])
    }

    @Test func aListsWords() {
        let list = { (input: JSONValue?) in
            RepoRecord(uri: "at://did:plc:t/to.atpota.tracker.list/l", rkey: "l", collection: TrackerCollection.list.nsid,
                       value: input.map { ["inputMethod": $0] } ?? [:])
        }
        #expect(TrackerPage.listWords(list("choice")).none == "Nothing picked yet.")
        #expect(TrackerPage.listWords(list("choice")) == ListWords(one: "pick", many: "picks", none: "Nothing picked yet."))
        #expect(TrackerPage.listWords(list("composer")) == ListWords(one: "entry", many: "entries", none: "No entries yet."))
        #expect(TrackerPage.listWords(list(nil)) == ListWords(one: "note", many: "notes", none: "No notes yet."))
    }

    @Test func whereAConnectedTrackersNumbersComeFrom() {
        #expect(TrackerPage.sourceName("app.bsky.feed.post") == "your Bluesky posts")
        #expect(TrackerPage.sourceName(" fm.teal.alpha.feed.play ") == "your teal.fm plays")
        #expect(TrackerPage.sourceName("com.example.counter") == "another app")
        #expect(TrackerPage.sourceName(nil) == "another app")
    }

    // MARK: - 05 §5.5: a record the store does not hold

    @Test func missingState() {
        let at = Date(timeIntervalSince1970: 4)
        let later = Date(timeIntervalSince1970: 5)
        let ms = TrackerPage.missingState
        #expect(ms(LoadFacts(status: .idle), true) == .wait)
        #expect(ms(LoadFacts(status: .loading), true) == .wait)
        #expect(ms(LoadFacts(status: .loading), false) == .wait)
        #expect(ms(LoadFacts(status: .error), true) == .failed)
        #expect(ms(LoadFacts(status: .error, settledAt: later), true) == .failed)
        #expect(ms(LoadFacts(status: .error), false) == .offline)
        #expect(ms(LoadFacts(status: .ready, loadedAt: nil, settledAt: nil), true) == .wait)
        #expect(ms(LoadFacts(status: .ready, loadedAt: nil, settledAt: nil), false) == .offline)
        #expect(ms(LoadFacts(status: .ready, loadedAt: nil, settledAt: later), true) == .failed)
        #expect(ms(LoadFacts(status: .ready, loadedAt: nil, settledAt: later), false) == .offline)
        #expect(ms(LoadFacts(status: .ready, loadedAt: at, settledAt: later), true) == .gone)
        #expect(ms(LoadFacts(status: .ready, loadedAt: at, settledAt: later), false) == .gone)
        // `undefined` and `null` read online.
        #expect(ms(LoadFacts(status: .ready, loadedAt: at), true) == .gone)
        #expect(ms(LoadFacts(), true) == .wait)
        #expect(ms(LoadFacts(status: .ready), true) == .wait)
        #expect(MissingState.allCases.map(\.rawValue) == ["wait", "gone", "offline", "failed"])
    }

    // MARK: - 05 §5.5: someone else's record

    private struct Plain: Error {}
    private struct Worded: Error, CustomStringConvertible { var description: String }

    @Test func remoteReadFailure() {
        let rf = TrackerPage.remoteReadFailure
        let http = { (n: Int) in HTTPStatusError(status: n, message: "getRecord \(n)") }
        for n in [400, 404, 410] { #expect(rf(http(n)) == .missing, "\(n)") }
        for n in [408, 429, 500, 502, 503] { #expect(rf(http(n)) == .failed, "\(n)") }
        let error = { (m: String) in HTTPStatusError(status: nil, message: m) }
        #expect(rf(error("PLC directory lookup failed: HTTP 404")) == .missing)
        #expect(rf(error("PLC directory lookup failed: HTTP 410")) == .missing)
        #expect(rf(error("PLC directory lookup failed: HTTP 503")) == .failed)
        #expect(rf(error("Failed to resolve handle old.example.com: HTTP 400")) == .missing)
        #expect(rf(error("Unsupported DID method: did:key:z6Mk")) == .missing)
        #expect(rf(error("No PDS endpoint found for did:plc:x (did:plc:x)")) == .missing)
        // A failed fetch, a page that is not JSON, an abort, a timeout.
        #expect(rf(URLError(.notConnectedToInternet)) == .failed)
        #expect(rf(DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Unexpected token <"))) == .failed)
        // The package's own JSON reader says so with a JSONSyntaxError.
        #expect(rf(JSONSyntaxError(.unexpectedCharacter, at: 0)) == .failed)
        #expect((try? TrackerJSON.decode(Data("<html>".utf8))) == nil)
        do {
            _ = try TrackerJSON.decode(Data("<!doctype html>".utf8))
        } catch {
            #expect(rf(error) == .failed, "\(error)")
        }
        #expect(rf(CancellationError()) == .failed)
        #expect(rf(URLError(.timedOut)) == .failed)
        // null, undefined, {}, { status: '404' }: nothing that says no answer.
        #expect(rf(Plain()) == .missing)
        // A zero status falls through to the words.
        #expect(rf(HTTPStatusError(status: 0, message: "HTTP 502")) == .failed)
        // No word boundary after three digits; 200 is an answer.
        #expect(rf(error("HTTP 4040")) == .missing)
        #expect(rf(error("HTTP 404x")) == .missing)
        #expect(rf(error("oops HTTP 200")) == .missing)
        #expect(RemoteReadFailure.allCases.map(\.rawValue) == ["missing", "failed"])
    }

    /// 2.5.8's rule over the Swift error types, which no JS row covers.
    @Test func remoteReadFailureOfTheSwiftErrors() {
        let rf = TrackerPage.remoteReadFailure
        #expect(rf(XRPCError(status: 404, code: "RecordNotFound", message: "Could not locate record")) == .missing)
        #expect(rf(XRPCError(status: 502, code: nil, message: "Proxy call failed (502)")) == .failed)
        #expect(rf(XRPCError(status: nil, code: nil, message: "PLC directory lookup failed: HTTP 503")) == .failed)
        #expect(rf(XRPCError(status: 0, code: nil, message: "HTTP 404")) == .missing)
        // The status wins over the words, and over the kind.
        #expect(rf(HTTPStatusError(status: 404, message: "HTTP 503")) == .missing)
        // Any other error: its description is its words.
        #expect(rf(Worded(description: "lookup failed: HTTP 429")) == .failed)
        #expect(rf(Worded(description: "lookup failed: HTTP 404")) == .missing)
        #expect(rf(Worded(description: "lookup failed")) == .missing)
        #expect(rf(URLError(.badServerResponse)) == .failed)
    }

    @Test func theStatusInAnErrorsWords() {
        let status = TrackerPage.httpStatus(in:)
        #expect(status("HTTP 404") == 404)
        #expect(status("PLC directory lookup failed: HTTP 410") == 410)
        #expect(status("HTTP 4040 then HTTP 503") == 503)
        #expect(status("HTTP 404é") == 404)
        #expect(status("HTTP 404_") == nil && status("HTTP 404x") == nil && status("HTTP 40") == nil)
        #expect(status("HTTP 000") == nil)
        #expect(status("http 404") == nil && status("HTTP  404") == nil)
        #expect(status("xHTTP 502") == 502)
        #expect(status("") == nil)
    }

    // MARK: - 05 §5.1: the JS number semantics the helpers lean on

    @Test func theSharedNumberHelpers() {
        // String(1 / 10 ** s) for s = 1...6: never 1e-6.
        #expect((1...6).map { jsNumberString(1 / Scale.pow10[$0]) } == ["0.1", "0.01", "0.001", "0.0001", "0.00001", "0.000001"])
        #expect(jsRound(2.675 * 1000) / 1000 == 2.675)
        #expect(jsRound(-2.5) == -2 && jsRound(2.5) == 3)
        // trackerPageLog's round(n, 6).
        #expect(jsRound((20 - 14.1) * 1e6) / 1e6 == 5.9)
        #expect(jsToFixed(1.005, 2) == "1.00" && jsToFixed(2.345, 2) == "2.35")
        #expect(jsToFixed(14.05, 1) == "14.1" && jsToFixed(0.5, 0) == "1" && jsToFixed(1.5, 0) == "2" && jsToFixed(-0.04, 1) == "-0.0")
        let numbers: [JSONValue?] = ["", " 3 ", "0x10", "1e2", "2.", .null]
        #expect(numbers.map { jsNumber($0) } == [0, 3, 16, 100, 2, 0])
        #expect(jsNumber(nil).isNaN)
        // 04's Readings.fmtReal and fmtShort, and Kept's own copies of them.
        let readings = Readings(cal: X.london, locale: X.enUS)
        let kept = Kept(cal: X.london, locale: X.enUS)
        let reals: [(Double, Int, String)] = [(14.1, 1, "14.1"), (5, 1, "5.0"), (1234.5, 1, "1234.5"), (7, 0, "7"), (1234567, 0, "1,234,567")]
        for (n, scale, want) in reals {
            #expect(readings.fmtReal(n, scale: scale) == want && kept.fmtFigure(n, scale: scale) == want, "fmtReal(\(n), \(scale))")
        }
        #expect(readings.fmtShort(20, scale: 1) == "20" && readings.fmtShort(2.5, scale: 2) == "2.5")
        #expect(kept.fmtShort(20, scale: 1) == "20" && kept.fmtShort(2.5, scale: 2) == "2.5")
    }

    // MARK: - The local helpers

    @Test func theLocalHelpers() {
        #expect(TrackerPage.plural(1, "note", "notes") == "1 note" && TrackerPage.plural(2, "note", "notes") == "2 notes")
        #expect(TrackerPage.plural(1.5, "day", "days") == "1.5 days" && TrackerPage.plural(1.0, "day", "days") == "1 day")
        #expect(TrackerPage.withUnit("5", "km") == "5 km" && TrackerPage.withUnit("5", "") == "5" && TrackerPage.withUnit("5", nil) == "5")
        #expect(TrackerPage.cap("20 km a week") == "20 km a week" && TrackerPage.cap("every day") == "Every day")
        #expect(TrackerPage.cap("ßteps") == "SSteps" && TrackerPage.cap("") == "" && TrackerPage.cap("😀x") == "😀x")
        let t = Self.record(["name": "", "unit": "km", "scale": 1])
        #expect(TrackerPage.nameOf(t) == "This tracker" && TrackerPage.unitOf(t) == "km" && TrackerPage.scaleOf(t) == 1)
        #expect(TrackerPage.scaleOf(Self.record(["scale": "2"])) == 0 && TrackerPage.scaleOf(nil) == 0)
        let entry = { (value: JSONObject) in
            RepoRecord(uri: "at://did:plc:t/to.atpota.tracker.entry/e", rkey: "e", collection: TrackerCollection.entry.nsid, value: value)
        }
        #expect(TrackerPage.realOf(entry(["value": 141]), scale: 1) == 14.1)
        #expect(TrackerPage.realOf(entry(["value": .null]), scale: 1) == 0)
        #expect(TrackerPage.realOf(entry([:]), scale: 1) == nil)
        #expect(TrackerPage.realOf(entry(["value": "x"]), scale: 1) == nil)
        #expect(TrackerPage.realOf(entry(["value": "12"]), scale: 0) == 12)
        let days = [entry(["date": "2026-10-12"]), entry(["date": "2026-10-18"]), entry(["date": "2026-10-19"]), entry(["date": 5]), entry([:])]
        #expect(TrackerPage.onDay(days, "2026-10-18").count == 1)
        let now = X.london.make(2026, 9, 18, 20, 20)
        #expect(Self.page.inWeek(days, now: now).count == 2)
    }

    // MARK: - The web's answers: js-kept-page-head.json

    @Test func theHeadsWordsAsTheWebSaysThem() throws {
        let fixture = try X.load("js-kept-page-head")
        var rows = Mismatches()
        for pair in try F.lists(fixture["sources"]) {
            rows.checkText(TrackerPage.sourceName(pair[0].stringValue), try F.string(pair[1]), "sourceName(\(pair[0]))")
        }
        for row in try F.rows(fixture["visibility"]) {
            let t = try X.tracker(row["tracker"])
            let words = TrackerPage.visibilityOf(t)
            rows.check(TrackerPage.inSpace(t), try F.bool(row["inSpace"]), "inSpace(\(t.uri), \(t.space ?? "-"))")
            rows.check(words.kind.rawValue, try F.string(row["kind"]), "visibilityOf(\(t.value)).kind")
            rows.checkText(words.word, try F.string(row["word"]), "visibilityOf(\(t.value)).word")
        }
        for row in try F.rows(fixture["goals"]) {
            let t = try X.tracker(row["tracker"])
            let goal = t.value["goal"]?.objectValue.map(Goal.init(raw:))
            let what = "\(t.rkey) \(t.substrate?.rawValue ?? "?") \(t.value)"
            rows.checkText(Self.page.goalRowWords(t), row["row"]?.stringValue, "goalRowWords(\(what))")
            rows.check(TrackerPage.latestPerDay(goal), try F.bool(row["latestPerDay"]), "latestPerDay(\(what))")
            rows.check(TrackerPage.goalScopeOf(goal)?.rawValue, row["scope"]?.stringValue, "goalScopeOf(\(what))")
            rows.checkText(TrackerPage.scopeWords(TrackerPage.goalScopeOf(goal)), try F.string(row["words"]), "scopeWords(\(what))")
            let list = TrackerPage.listWords(t)
            rows.check([list.one, list.many, list.none], try F.list(row["list"]).map { try F.string($0) }, "listWords(\(what))")
        }
        for row in try F.lists(fixture["goalsAlone"]) {
            let goal = row[0].objectValue.map(Goal.init(raw:))
            rows.check(TrackerPage.latestPerDay(goal), try F.bool(row[1]), "latestPerDay(\(row[0]))")
            rows.check(TrackerPage.goalScopeOf(goal)?.rawValue, row[2].stringValue, "goalScopeOf(\(row[0]))")
        }
        let subjects = try F.list(fixture["subjects"]).map { try X.tracker($0) }
        for row in try F.rows(fixture["asked"]) {
            let t = subjects[try F.int(row["tracker"])]
            let checkins = try F.rows(row["checkins"]).map(CheckinDef.init(raw:))
            let asked = TrackerPage.askedIn(t, checkins: checkins, healthDevice: nil)
            let what = "askedIn(\(t.rkey), \(row["checkins"] ?? .null))"
            let list = try F.lists(row["list"]).map { [try F.string($0[0]), try F.string($0[1]), $0[2].boolValue == true ? "paused" : "-"] }
            rows.check(asked.list.map { [$0.id, $0.name, $0.paused ? "paused" : "-"] }, list, "\(what).list")
            rows.checkText(asked.words, try F.string(row["words"]), "\(what).words")
            rows.check(asked.href, row["href"]?.stringValue, "\(what).href")
            rows.check(asked.never, try F.bool(row["never"]), "\(what).never")
        }
        for pair in try F.lists(fixture["copies"]) {
            rows.check(JSONValue.object(TrackerPage.foreignCopy(pair[0].objectValue)), pair[1], "foreignCopy(\(pair[0]))")
        }
        for row in try F.lists(fixture["lists"]) {
            let value: JSONObject = row[0] == "(absent)" ? [:] : ["inputMethod": row[0]]
            let t = RepoRecord(uri: "at://did:plc:test/to.atpota.tracker.list/l", rkey: "l", collection: TrackerCollection.list.nsid, value: value)
            let words = TrackerPage.listWords(t)
            rows.check([words.one, words.many, words.none], try row[1...3].map { try F.string($0) }, "listWords(\(row[0]))")
        }
        for row in try F.lists(fixture["days"]) {
            let now = JSCoreFixture.date(ms: try F.int(row[0]))
            rows.checkText(Self.page.lastDayWord(row[1].stringValue, now: now), try F.string(row[2]), "lastDayWord(\(row[1]), \(row[0]))")
        }
        X.note("the head's words", rows)
        rows.report("trackerPage.js's head")
        if X.committed {
            #expect(try F.list(fixture["goals"]).count == 275)
            #expect(try F.list(fixture["asked"]).count == 156)
        }
    }

    // MARK: - The web's answers: js-kept-page-states.json

    /// `remoteReadFailure`'s rows, each as the Swift errors that stand for
    /// the JS's: an error with a status and words is an `HTTPStatusError`
    /// and an `XRPCError`; a failed fetch is a `URLError`, a page that is
    /// not JSON a `DecodingError` and a `JSONSyntaxError`, an abort a
    /// `CancellationError`, a timeout `URLError.timedOut`.
    @Test func remoteReadFailureAsTheWebSaysIt() throws {
        let fixture = try X.load("js-kept-page-states")
        var rows = Mismatches()
        for row in try F.lists(fixture["remote"]) {
            let kind = try F.string(row[0])
            let status = row[1].intValue
            let message = try F.string(row[2])
            let want = try F.string(row[3])
            let errors: [any Error]
            switch kind {
            case "status": errors = [HTTPStatusError(status: status, message: message), XRPCError(status: status, code: nil, message: message)]
            case "fetch": errors = [URLError(.notConnectedToInternet), URLError(.cannotFindHost)]
            case "syntax": errors = [DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: message)), JSONSyntaxError(.endOfText, at: 0)]
            case "abort": errors = [CancellationError()]
            case "timeout": errors = [URLError(.timedOut)]
            default:
                Issue.record("a row of kind \(kind)")
                continue
            }
            for error in errors {
                rows.check(TrackerPage.remoteReadFailure(error).rawValue, want, "remoteReadFailure(\(kind), \(status.map(String.init) ?? "-"), \"\(message)\") as \(type(of: error))")
            }
        }
        X.note("remoteReadFailure", rows)
        rows.report("remoteReadFailure")
    }

    @Test func missingStateAsTheWebSaysIt() throws {
        let fixture = try X.load("js-kept-page-states")
        var rows = Mismatches()
        for row in try F.lists(fixture["store"]) {
            let facts = try Self.facts(row)
            let online = row[3].boolValue ?? true
            rows.check(TrackerPage.missingState(facts, online: online).rawValue, try F.string(row[4]), "missingState(\(row.prefix(4)))")
        }
        let none = try F.list(fixture["none"]).map { try F.string($0) }
        #expect(TrackerPage.missingState(LoadFacts(), online: true).rawValue == none[0])
        #expect(TrackerPage.missingState(LoadFacts(), online: true).rawValue == none[1])
        rows.report("missingState")
    }

    /// A store state of `js-kept-page-states.json`: status, loadedAt and
    /// settledAt, each null when left out.
    static func facts(_ row: [JSONValue]) throws -> LoadFacts {
        let status = try row[0].stringValue.map { try #require(LoadStatus(rawValue: $0), "a status \($0)") }
        let stamp = { (v: JSONValue) in v.intValue.map(JSCoreFixture.date(ms:)) }
        return LoadFacts(status: status, loadedAt: stamp(row[1]), settledAt: stamp(row[2]))
    }
}
