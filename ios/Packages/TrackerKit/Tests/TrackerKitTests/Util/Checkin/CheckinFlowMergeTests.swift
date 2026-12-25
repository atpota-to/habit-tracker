// Two devices, one occurrence: `src/utils/checkinFlowMerge.js` (docs/ios/port/
// 04-utils-core.md §2.3, §3.11; vectors §5.5, from
// `scripts/check-checkin-flow.mjs` "two devices, one occurrence"). The zone
// only matters to a datetime that names none; Europe/London here.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CheckinFlowMergeTests {
    static func T(_ k: String) -> String { "at://did:example/to.atpota.tracker.number/\(k)" }
    static func E(_ k: String) -> String { "at://did:example/to.atpota.tracker.entry/\(k)" }

    /// The desktop finished tonight.
    static let desktop: JSONObject = [
        "checkin": "evening", "date": "2026-10-18", "n": 1,
        "answered": [T("water"), T("run"), T("strength")].json, "skipped": [T("mood")].json, "entries": [E("s1"), E("s2")].json,
        "startedAt": "2026-10-18T19:30:00.000Z", "finishedAt": "2026-10-18T19:34:00.000Z", "createdAt": "2026-10-18T19:30:00.000Z",
    ]
    /// The phone opened it from a stale snapshot.
    static let phone: JSONObject = [
        "checkin": "evening", "date": "2026-10-18", "n": 1, "answered": [], "skipped": [],
        "startedAt": "2026-10-18T20:20:00.000Z", "createdAt": "2026-10-18T20:20:00.000Z",
    ]

    static func merge(_ local: JSONObject?, _ server: JSONObject?, _ base: JSONObject?) -> JSONObject? {
        OccurrenceMerge.merge(local: local, server: server, base: base, cal: CheckinBench.london)
    }

    static func with(_ v: JSONObject, _ patch: JSONObject) -> JSONObject { v.merging(patch) { $1 } }

    // MARK: No base

    @Test func nothingOfTheDesktopsIsLost() throws {
        let m = try #require(Self.merge(Self.phone, Self.desktop, nil))
        for key in ["answered", "skipped", "entries", "startedAt", "finishedAt"] { #expect(m[key] == Self.desktop[key], "\(key)") }
    }

    @Test func thePhonesOwnAnswerJoins() {
        let m = Self.merge(Self.with(Self.phone, ["answered": [Self.T("garden")].json, "entries": [Self.E("g1")].json]), Self.desktop, nil)
        #expect(m?["answered"] == ["garden", "water", "run", "strength"].map(Self.T).json)
        #expect(m?["entries"] == ["g1", "s1", "s2"].map(Self.E).json)
    }

    @Test func thisDevicesChoiceWins() {
        let m = Self.merge(Self.with(Self.phone, ["skipped": [Self.T("run")].json]), Self.desktop, nil)
        #expect(m?["skipped"] == ["run", "mood"].map(Self.T).json && m?["answered"] == ["water", "strength"].map(Self.T).json)
    }

    /// Answered and skipped take 64, as the lexicon has it. The entries take its
    /// 128, so a merge drops none of a long day's (I-41 (a); the web's stops
    /// all three at 64).
    @Test func capsItsLists() {
        let many = (0 ..< 70).map { Self.E("e\($0)") }
        let m = Self.merge(Self.with(Self.phone, ["entries": Array(many[..<40]).json]),
                           Self.with(Self.desktop, ["entries": Array(many[30...]).json]), nil)
        #expect(m?["entries"] == many.json)

        let more = (0 ..< 140).map { Self.E("e\($0)") }
        let full = Self.merge(Self.with(Self.phone, ["entries": Array(more[..<100]).json]),
                              Self.with(Self.desktop, ["entries": Array(more[90...]).json]), nil)
        #expect(full?["entries"] == Array(more[..<128]).json)

        let trackers = (0 ..< 70).map { Self.T("t\($0)") }
        let answers = Self.merge(Self.with(Self.phone, ["answered": Array(trackers[..<40]).json, "skipped": []]),
                                 Self.with(Self.desktop, ["answered": Array(trackers[30...]).json, "skipped": []]), nil)
        #expect(answers?["answered"] == Array(trackers[..<64]).json)
    }

    // MARK: With the copy this device last wrote

    @Test func anUndoStaysUndone() throws {
        let undone = Self.with(Self.desktop, ["answered": ["water", "run"].map(Self.T).json, "entries": [], "updatedAt": "x"])
        let m = try #require(Self.merge(undone, Self.desktop, Self.desktop))
        #expect(m["answered"] == undone["answered"] && m["entries"] == nil)
        #expect(OccurrenceMerge.same(m, undone))
    }

    @Test func aRemovalOnTheOtherSideIsKept() {
        let remote = Self.with(Self.desktop, ["answered": ["water", "run"].map(Self.T).json, "entries": [Self.E("s1")].json])
        let local = Self.with(Self.desktop, ["answered": ["water", "run", "strength", "garden"].map(Self.T).json])
        let m = Self.merge(local, remote, Self.desktop)
        #expect(m?["answered"] == ["water", "run", "garden"].map(Self.T).json && m?["entries"] == [Self.E("s1")].json)
    }

    @Test func aReopenStands() throws {
        var reopened = Self.desktop
        reopened["finishedAt"] = nil
        #expect(try #require(Self.merge(reopened, Self.desktop, Self.desktop))["finishedAt"] == nil)
    }

    /// Node: a `finishedAt` that is an object or a list (another app's) is
    /// never `===` the one read before, so it counts as changed, names no
    /// time and goes. Kept, it would read as finished to `finishOccurrence`,
    /// which then never writes a real one. A number or a text no date reads
    /// stays, as the web leaves it.
    @Test(arguments: [([:], nil), (["at": 1], nil), ([], nil), (5, 5), (true, true), ("soon", "soon"), (0, nil), (.null, nil)]
        as [(JSONValue, JSONValue?)])
    func aFinishTimeThatIsNoText(_ stored: JSONValue, _ kept: JSONValue?) throws {
        let seen = Self.with(Self.desktop, ["finishedAt": stored])
        let local = Self.with(seen, ["answered": ["water", "run", "strength", "garden"].map(Self.T).json])
        let m = try #require(Self.merge(local, seen, seen))
        #expect(m["finishedAt"] == kept && m["answered"] == local["answered"])
    }

    @Test func oneCopyIsWrittenAsItIs() {
        #expect(Self.merge(Self.desktop, nil, nil) == Self.desktop)
        #expect(Self.merge(nil, Self.desktop, nil) == Self.desktop && Self.merge(nil, nil, nil) == nil)
    }

    // MARK: The same

    /// Node: the lists compare as sets, and `updatedAt` never counts.
    @Test func whatIsTheSame() {
        #expect(OccurrenceMerge.same(Self.desktop, Self.with(Self.desktop, ["updatedAt": "y"])))
        #expect(OccurrenceMerge.same(Self.desktop, Self.with(Self.desktop, ["answered": ["run", "water", "strength"].map(Self.T).json])))
        #expect(!OccurrenceMerge.same(Self.desktop, Self.with(Self.desktop, ["answered": ["run", "water"].map(Self.T).json])))
        #expect(!OccurrenceMerge.same(Self.desktop, Self.with(Self.desktop, ["finishedAt": "2026-10-18T19:35:00.000Z"])))
        #expect(!OccurrenceMerge.same(Self.desktop, Self.phone))
        for (junk, same) in [([:], false), ([], false), (5, true), ("soon", true)] as [(JSONValue, Bool)] {
            let v = Self.with(Self.desktop, ["finishedAt": junk])
            #expect(OccurrenceMerge.same(v, v) == same, "\(junk)")
        }
    }
}
