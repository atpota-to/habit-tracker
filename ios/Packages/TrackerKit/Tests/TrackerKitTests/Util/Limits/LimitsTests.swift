// What the app lets you use without supporting it (D-43): `Limits` and
// `LimitsWords` against `src/utils/limits.js`'s own answers, written by
// `ios/Tools/export-trackerkit-data.mjs` into `limits.json`
// (docs/ios/port/00-conventions.md §7, C-304; check-limits).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LimitsTests {
    static let fixture: JSONObject = (try? TrackerJSON.decode(Fixtures.data("limits.json")).objectValue) ?? [:]
    static let cal = StoreVectors.london
    static let now = JSDate.parse(fixture["now"]?.stringValue, cal: cal) ?? .distantPast

    private static func rows(_ json: JSONValue?) -> [JSONObject] { (json?.arrayValue ?? []).compactMap(\.objectValue) }
    private static func words(_ key: String) throws -> [JSONObject] {
        let list = rows(try #require(fixture["words"]?.objectValue)[key])
        try #require(!list.isEmpty)
        return list
    }

    private static func isNull(_ json: JSONValue?) -> Bool { json == nil || json == .null }
    private static func same(_ limits: FreeLimits?, _ json: JSONValue?) -> Bool { isNull(json) ? limits == nil : limits?.json == json }
    private static func day(_ d: Date) -> String {
        let p = cal.parts(of: d)
        return "\(p.day) \(["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"][p.month0])"
    }

    private static func records(_ json: JSONValue?, _ collection: TrackerCollection) throws -> [RepoRecord] {
        try rows(json).map { row in
            let uri = try #require(row["uri"]?.stringValue)
            return RepoRecord(uri: uri, rkey: String(uri.split(separator: "/").last ?? ""), collection: collection.nsid, value: row["value"]?.objectValue ?? [:])
        }
    }

    // MARK: The server's answer

    @Test func whatIsALimit() throws {
        let rows = Self.rows(Self.fixture["answers"])
        #expect(rows.count == 11 && Self.fixture["graceDays"]?.intValue == Limits.graceDays)
        for row in rows {
            #expect(Self.same(FreeLimits(json: row["raw"]), row["limits"]), "\(String(describing: row["raw"]))")
        }
    }

    @Test func whenItIsInForce() throws {
        let rows = Self.rows(Self.fixture["readings"])
        #expect(rows.count == 22)
        for row in rows {
            let reading = SupportReading(json: row["raw"])
            if Self.isNull(row["reading"]) { #expect(reading == nil) } else { #expect(reading?.json == row["reading"]) }
            #expect(Self.same(reading?.inForce(at: Self.now), row["limits"]), "\(String(describing: row["raw"]))")
            #expect(LimitsWords.without(reading, now: Self.now, day: Self.day) == row["without"]?.stringValue)
            // Kept on the device and read back, it is the same.
            if let reading { #expect(SupportReading(json: reading.json) == reading) }
        }
    }

    // MARK: Which count

    @Test func whoseAChallengeIs() {
        let pairs = (Self.fixture["owners"]?.arrayValue ?? []).compactMap(\.arrayValue)
        #expect(pairs.count == 6)
        for pair in pairs { #expect(Limits.challengeOwner(pair[0].stringValue) == pair[1].stringValue, "\(pair)") }
        #expect(Limits.challengeOwner(nil) == nil)
    }

    @Test func whichArePastIt() throws {
        let cases = Self.rows(Self.fixture["cases"]), did = Self.fixture["did"]?.stringValue
        #expect(cases.count == 16)
        for c in cases {
            let name = c["name"]?.stringValue ?? ""
            let trackers = try Self.records(c["trackers"], .number), boards = try Self.records(c["dashboards"], .dashboard)
            let joined = try Self.records(c["participations"], .challengeParticipant)
            let limits = FreeLimits(json: c["limits"]), past = try #require(c["past"]?.objectValue), room = try #require(c["room"]?.objectValue)
            let exempt = limits == nil ? [] : Limits.challengeTrackers(joined, did: did, over: Set((c["over"]?.arrayValue ?? []).compactMap(\.stringValue)))
            let markedTrackers = Limits.markTrackers(trackers, exempt: exempt, limits: limits, cal: Self.cal)
            let markedBoards = Limits.markBoards(boards, limits: limits, cal: Self.cal)
            func uris(_ key: String) -> [String] { (past[key]?.arrayValue ?? []).compactMap(\.stringValue) }
            #expect((markedTrackers ?? trackers).filter { $0.overLimit != nil }.map(\.uri) == uris("trackers"), "\(name)")
            #expect((markedBoards ?? boards).filter { $0.overLimit != nil }.map(\.uri) == uris("dashboards"), "\(name)")
            // In the order they were listed, each with the limit it is past,
            // and nothing new where nothing changes.
            #expect((markedTrackers ?? trackers).map(\.uri) == trackers.map(\.uri), "\(name)")
            #expect((markedTrackers ?? []).allSatisfy { $0.overLimit == nil || $0.overLimit == limits?.trackers }, "\(name)")
            #expect((markedTrackers == nil) == uris("trackers").isEmpty && (markedBoards == nil) == uris("dashboards").isEmpty, "\(name)")
            if let markedTrackers {
                #expect(Limits.markTrackers(markedTrackers, exempt: exempt, limits: limits, cal: Self.cal) == nil, "\(name)")
                #expect(Limits.markTrackers(markedTrackers, exempt: [], limits: nil, cal: Self.cal) == trackers, "\(name)")
            }

            let mine = Limits.room(trackers: trackers, boards: boards, exempt: exempt, limits: limits)
            #expect(mine.trackers == room["trackers"]?.intValue && mine.boards == room["boards"]?.intValue && mine.past == room["past"]?.intValue, "\(name)")
            #expect(Self.same(mine.limits, room["limits"]), "\(name)")
        }
    }

    // MARK: The words

    @Test func everySentence() throws {
        for r in try Self.words("readOnly") {
            #expect(LimitsWords.readOnly(try #require(r["n"]?.intValue), name: r["name"]?.stringValue) == r["words"]?.stringValue)
        }
        for r in try Self.words("trackersFull") {
            let room = LimitsRoom(limits: FreeLimits(trackers: r["n"]?.intValue, boards: 1), trackers: 0, past: try #require(r["past"]?.intValue))
            #expect(LimitsWords.trackersFull(room) == r["words"]?.stringValue)
        }
        for r in try Self.words("pastLimit") {
            let room = LimitsRoom(limits: FreeLimits(trackers: r["n"]?.intValue, boards: 1), trackers: 0, past: try #require(r["past"]?.intValue))
            #expect(LimitsWords.pastLimit(room) == r["words"]?.stringValue)
        }
        for r in try Self.words("room") { #expect(LimitsWords.room(try #require(r["n"]?.intValue)) == r["words"]?.stringValue) }
        for r in try Self.words("roomNote") { #expect(LimitsWords.roomNote(r["n"]?.intValue) == r["words"]?.stringValue) }
        for r in try Self.words("tooMany") {
            let picked = try #require(r["picked"]?.intValue), left = try #require(r["left"]?.intValue)
            #expect(LimitsWords.tooMany(picked, left: left) == r["words"]?.stringValue)
            #expect(LimitsWords.over(picked, LimitsRoom(trackers: left)) == r["words"]?.stringValue)
            #expect(LimitsWords.over(picked, LimitsRoom(trackers: picked)) == nil && LimitsWords.over(picked, LimitsRoom()) == nil)
        }
        for r in try Self.words("boards") {
            let n = try #require(r["n"]?.intValue)
            #expect(LimitsWords.boardsFull(n) == r["full"]?.stringValue && LimitsWords.boardReadOnly(n) == r["readOnly"]?.stringValue)
        }
        for r in try Self.words("support") { #expect(LimitsWords.pitch(FreeLimits(json: r["limits"])) == r["words"]?.stringValue) }
    }
}
