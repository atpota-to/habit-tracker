import Foundation
import Testing
@testable import TrackerKit

/// `HomeLetGo` (05 §2.11, D1b): let-go occurrences read as finished for
/// ranking, and a let-go day's Later read as empty, with 05 §5.17's
/// homeLetGo vectors and §5.8's "let go + Later" row, check-home's sidebar
/// case (`soonestCheckin` over `withLetGo`), and the web's answers for drawn
/// records, keys and moments (`js-readers-late-letgo.json`).
@Suite struct HomeLetGoTests {
    private typealias F = JSAnalyticsFixture
    private typealias X = JSReadersLateFixture
    private static let cal = X.london
    private static let letGo = HomeLetGo(cal: cal)

    private static func record(_ rkey: String, _ value: JSONObject) -> OccurrenceRecord {
        OccurrenceRecord(uri: "at://\(X.did)/\(trackerNS).checkin/\(rkey)", rkey: rkey, value: value)
    }

    // MARK: - 05 §5.17

    @Test func theKeyOfAnOccurrence() {
        #expect(HomeLetGo.letGoKey("evening", "2026-10-18", 1) == "evening|2026-10-18|1")
        #expect(HomeLetGo.letGoKey("a", "b", nil) == "a|b|undefined")
    }

    @Test func aLetGoDaysLaterReadsEmpty() {
        let key = HomeLetGo.letGoKey("evening", "2026-10-18", 1)
        let laterFor: @Sendable (String, String) -> [String] = { id, date in id == "evening" && date == "2026-10-18" ? ["at://g"] : [] }
        #expect(HomeLetGo.laterWithLetGo(laterFor, letGo: [key])("evening", "2026-10-18") == [])
        #expect(laterFor("evening", "2026-10-18") == ["at://g"])
    }

    /// 05 §5.8's "let go + Later" (check-home's "Later cards on that night
    /// do not bring it back").
    @Test func otherCheckinsReadTheirOwnLater() {
        let garden = "at://did:plc:preview/to.atpota.tracker.list/garden"
        let laterFor: @Sendable (String, String) -> [String] = { id, date in id == "evening" && date == "2026-10-18" ? [garden] : [] }
        let read = HomeLetGo.laterWithLetGo(laterFor, letGo: ["evening|2026-10-18|1"])
        #expect(read("evening", "2026-10-18") == [])
        #expect(read("morning", "2026-10-18") == [])
        #expect(HomeLetGo.laterWithLetGo(laterFor, letGo: [])("evening", "2026-10-18") == [garden])
        #expect(HomeLetGo.laterWithLetGo(nil, letGo: [])("evening", "2026-10-18") == [])
    }

    // MARK: - withLetGo

    @Test func aLetGoOccurrenceReadsFinishedAndTheRestAsThey() throws {
        let now = Self.cal.make(2026, 9, 19, 9)
        let open = Self.record("evening-2026-10-18-1", ["checkin": "evening", "date": "2026-10-18", "n": 1, "startedAt": "2026-10-18T19:00:00.000Z"])
        let done = Self.record("morning-2026-10-18-1", ["checkin": "morning", "date": "2026-10-18", "n": 1, "finishedAt": "2026-10-18T07:10:00.000Z"])
        let other = Self.record("evening-2026-10-17-1", ["checkin": "evening", "date": "2026-10-17", "n": 1])
        let out = Self.letGo.withLetGo([open, done, other], letGo: ["evening|2026-10-18|1", "morning|2026-10-18|1", "evening|2026-10-19|2"], now: now)
        #expect(out.count == 4)
        #expect(out[0].value["finishedAt"] == .string(ISOTime.string(now)) && out[0].uri == open.uri)
        #expect(out[1] == done, "a finished one is kept as it is")
        #expect(out[2] == other, "one not let go is kept as it is")
        // A slot never started gets a stand-in.
        #expect(out[3] == OccurrenceRecord(uri: nil, rkey: "evening-2026-10-19-2", value: [
            "checkin": "evening", "date": "2026-10-19", "n": 2, "answered": [], "skipped": [],
            "startedAt": .string(ISOTime.string(now)), "finishedAt": .string(ISOTime.string(now)),
        ]))
        // Streaks read the real records (05 §0 fact 14): withLetGo changes no record it was handed.
        #expect(open.value["finishedAt"] == nil)
        // No let-go keys: the records as they are; no moment stamps the epoch.
        #expect(Self.letGo.withLetGo([open], letGo: [], now: now) == [open])
        #expect(Self.letGo.withLetGo([open], letGo: ["evening|2026-10-18|1"], now: nil)[0].value["finishedAt"] == "1970-01-01T00:00:00.000Z")
        // A key that names no occurrence has no stand-in; one there twice counts once.
        #expect(Self.letGo.withLetGo([], letGo: ["Bad|2026-10-18|1", "evening|2026-02-30|1", "evening|2026-10-18|0", "evening|2026-10-18"], now: now)
            .isEmpty)
        #expect(Self.letGo.withLetGo([], letGo: ["evening|2026-10-18|1", "evening|2026-10-18|1"], now: now).count == 1)
        // Number(nStr): "01" is 1, so it is a stand-in of its own beside a record of n 1.
        #expect(Self.letGo.withLetGo([open], letGo: ["evening|2026-10-18|01"], now: now).map(\.rkey) == [open.rkey, "evening-2026-10-18-1"])
    }

    /// check-home's "let go: kept on this device, read by the sidebar as by
    /// Home": the sidebar ranks with `soonestCheckin` over `withLetGo`.
    @Test func theSidebarOffersTonightsOnceLastNightsIsLetGo() throws {
        let sidebar = try F.object(try X.load("js-readers-late-letgo")["sidebar"])
        let checkins = CheckinsValue(raw: try F.object(sidebar["checkins"]))
        var devices: [String: CheckinDevice] = [:]
        for (id, json) in try F.object(sidebar["devices"]) { devices[id] = CheckinDevice(json: json) }
        let records = try F.list(sidebar["records"]).compactMap(OccurrenceRecord.init(json:))
        let key = try F.string(sidebar["key"])
        let now = try X.instant(sidebar["now"])
        let model = CheckinModel(cal: Self.cal)

        let before = model.soonestCheckin(checkins, devices: .map(devices), records: records, now: now)
        #expect(before?.next?.date == "2026-10-18", "the sidebar offers last night's")
        try Self.check(before, sidebar["before"])
        let after = model.soonestCheckin(checkins, devices: .map(devices), records: Self.letGo.withLetGo(records, letGo: [key], now: now), now: now)
        #expect(after?.next?.date == "2026-10-19", "after Let it go the sidebar offers tonight's")
        #expect(after?.next?.state == .upcoming)
        try Self.check(after, sidebar["after"])
        let at = try #require(after?.next?.at)
        let parts = Self.cal.parts(of: at)
        #expect(parts.hour == 20 && parts.minute == 30)
    }

    private static func check(_ got: RankedCheckin?, _ want: JSONValue?) throws {
        let want = try F.object(want)
        #expect(got?.checkin.id == want["id"]?.stringValue)
        #expect(got?.next?.date == want["date"]?.stringValue)
        #expect(got?.next?.state.rawValue == want["state"]?.stringValue)
        let at: String? = got?.next?.at.map { ISOTime.string($0) }
        #expect(at == want["at"]?.stringValue)
    }

    // MARK: - The web's answers

    @Test func everyRowOfTheLetGoFixture() throws {
        let fixture = try X.load("js-readers-late-letgo")
        var m = Mismatches()
        for row in try F.rows(fixture["keys"]) {
            let got = HomeLetGo.letGoKey(try F.string(row["id"]), try F.string(row["date"]), row["n"]?.intValue)
            m.checkText(got, try F.string(row["result"]), "letGoKey \(row)")
        }
        for (index, row) in try F.rows(fixture["with"]).enumerated() {
            let records = try F.list(row["records"]).compactMap(OccurrenceRecord.init(json:))
            let keys = try F.list(row["letGo"]).map { try F.string($0) }
            // A moment that is no moment (null, or an Invalid Date) is none.
            let now = row["now"]?.stringValue.flatMap { JSDate.parse($0, cal: Self.cal) }
            let got = Self.letGo.withLetGo(records, letGo: keys, now: now).map(Self.readBack)
            m.check(got, try F.list(row["result"]).map { X.written($0) }, "with[\(index)] \(keys)")
            let context = Self.letGo.letGoContext(records: records, laterFor: nil, letGo: keys, now: now)
            m.check(context.records.map(Self.readBack), got, "with[\(index)] letGoContext")
        }
        for (index, row) in try F.rows(fixture["later"]).enumerated() {
            let keys = try F.list(row["letGo"]).map { try F.string($0) }
            let map = try F.object(row["later"]).mapValues { $0.arrayValue?.compactMap(\.stringValue) ?? [] }
            let table: @Sendable (String, String) -> [String] = { id, date in map["\(id)|\(date)"] ?? [] }
            let laterFor: (@Sendable (String, String) -> [String])? = try F.bool(row["none"]) ? nil : table
            let read = HomeLetGo.laterWithLetGo(laterFor, letGo: keys)
            for query in try F.lists(row["queries"]) {
                let (id, date) = (try F.string(query[0]), try F.string(query[1]))
                m.check(read(id, date), try F.list(query[2]).map { try F.string($0) }, "later[\(index)] \(keys) (\(id), \(date))")
            }
        }
        m.report("homeLetGo.js")
        if X.committed { #expect(m.checked > 600, "the let-go fixture has lost rows (\(m.checked) checked)") }
    }

    /// A returned record as the fixture writes it: `{ uri, rkey, value }`.
    private static func readBack(_ r: OccurrenceRecord) -> String {
        X.written(["uri": r.uri.map(JSONValue.string) ?? .null, "rkey": r.rkey.map(JSONValue.string) ?? .null, "value": .object(r.value)])
    }
}
