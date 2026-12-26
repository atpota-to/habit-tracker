// What Apple Health's figures become (docs/ios/port/20-healthkit.md §5.2,
// §6.4, §7.2, §7.3; 25-health-opt-in.md §9.5): an entry's figure, key and
// record, how it reads beside the stored ones, and what is saved of a day.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct HealthDerivationTests {
    typealias V = StoreVectors
    typealias D = HealthDerivation

    private static func tracker(_ value: JSONObject = [:], _ collection: String = "number") -> RepoRecord {
        V.row(collection, "t", ["inputMethod": "value", "scale": 0].merging(value) { $1 })
    }

    private static func link(_ metric: String, _ aggregation: String? = nil) -> HealthLink {
        var raw: JSONObject = ["metric": .string(metric), "direction": "read"]
        if let aggregation { raw["aggregation"] = .string(aggregation) }
        return HealthLink(raw: raw)
    }

    private static func entry(_ rkey: String, _ day: String, _ value: Int, auto: Bool = true, time: String = "12:00") -> RepoRecord {
        var record: JSONObject = ["date": .string(day), "value": .int(value), "createdAt": .string("\(day)T\(time):00.000Z")]
        if auto { record["auto"] = true }
        return V.row("entry", rkey, record)
    }

    // MARK: The figure

    @Test func figures() {
        let steps = Self.link("steps"), plain = Self.tracker()
        #expect(D.stored(8200.4, steps, of: plain) == 8200)
        #expect(D.stored(8200.5, steps, of: plain) == 8201)
        #expect(D.stored(12.345, steps, of: Self.tracker(["scale": 2])) == 1235)
        // Nothing isn't a day of none, and neither is what no one can count.
        #expect(D.stored(0, steps, of: plain) == nil && D.stored(.nan, steps, of: plain) == nil && D.stored(.infinity, steps, of: plain) == nil)
        // A lowest of 0 is a figure.
        #expect(D.stored(0, Self.link("steps", "min"), of: plain) == 0)
        #expect(D.stored(3, steps, of: Self.tracker(["inputMethod": "toggle"])) == 1)
        #expect(D.stored(0, Self.link("steps", "mean"), of: Self.tracker(["inputMethod": "toggle"])) == nil)
        // A measured tracker holds its base unit: litres in millilitres, kg in grams.
        let weight = Self.tracker(["dimension": "mass", "unit": "g", "scale": 1])
        #expect(D.stored(71_400, Self.link("bodyMass"), of: weight) == 714_000)
    }

    @Test func aMoodIsARating() {
        let mood = Self.tracker(["inputMethod": "rating", "rating": ["min": 1, "max": 5]]), link = Self.link("stateOfMind")
        #expect([-1, -0.5, 0, 0.5, 1].map { D.stored($0, link, of: mood) } == [1, 2, 3, 4, 5])
        #expect(D.stored(0, link, of: Self.tracker(["inputMethod": "rating", "rating": ["min": 0, "max": 10]])) == 5)
    }

    @Test func howADayAddsUp() {
        #expect(D.aggregation(Self.link("steps")) == .sum && D.aggregation(Self.link("bodyMass")) == .latest)
        #expect(D.aggregation(Self.link("steps", "max")) == .max && D.aggregation(Self.link("unheardOf")) == nil)
        #expect(["sum", "count", "any"].allSatisfy { D.addsUp(Self.link("steps", $0)) })
        #expect(!["mean", "latest", "min", "max"].contains { D.addsUp(Self.link("steps", $0)) })
    }

    // MARK: The entry

    @Test func theDaysKey() {
        let tracker = Self.tracker()
        let entries = D.entries([HealthDayValue(day: "2026-10-18", value: 5), HealthDayValue(day: "2026-10-17", value: 0)], Self.link("steps"), of: tracker)
        #expect(entries == [AutoEntryDiff.Derived(rkey: deterministicEntryRkey(trackerUri: tracker.uri, date: "2026-10-18"), date: "2026-10-18",
                                                  fields: ["value": 5])])
        #expect(D.record(entries[0], of: tracker) == ["$type": "to.atpota.tracker.entry", "tracker": .string(tracker.uri), "trackerKind": "number",
                                                      "date": "2026-10-18", "value": 5, "visibility": "unlisted", "auto": true,
                                                      "createdAt": "2026-10-18T12:00:00.000Z"])
        #expect(D.record(entries[0], of: tracker, backfill: true)["backfill"] == true)
    }

    /// A sample's own: the same one twice is one entry.
    @Test func aSamplesKey() {
        let tracker = Self.tracker([:], "time")
        let one = D.eventRkey(trackerURI: tracker.uri, uuid: "8F4A2C1E-3B5D-4E6F-9A0B-1C2D3E4F5A6B")
        #expect(one == D.eventRkey(trackerURI: tracker.uri, uuid: "8F4A2C1E-3B5D-4E6F-9A0B-1C2D3E4F5A6B"))
        #expect(one == deterministicRkey("\(tracker.uri)|hk|8F4A2C1E-3B5D-4E6F-9A0B-1C2D3E4F5A6B"))
        #expect(one != D.eventRkey(trackerURI: tracker.uri + "x", uuid: "8F4A2C1E-3B5D-4E6F-9A0B-1C2D3E4F5A6B"))
        let session = AutoEntryDiff.Derived(rkey: one, date: "2026-10-18", fields: ["value": 600, "startedAt": "2026-10-18T07:00:00.000Z"])
        let record = D.record(session, of: tracker)
        #expect(record["createdAt"] == "2026-10-18T07:00:00.000Z" && record["trackerKind"] == "time")
    }

    // MARK: Read together

    @Test func theView() {
        let tracker = Self.tracker()
        func view(_ stored: [RepoRecord], _ overlay: [RepoRecord], of t: RepoRecord? = nil) -> [String] {
            HealthDerivation.view(stored: stored, overlay: overlay, of: t ?? tracker).map { "\($0.rkey) \($0.entry.value ?? 0)" }
        }
        let e = Self.entry
        // Copied: as Apple Health has it now. By hand: it stands, whatever its key.
        #expect(view([e("a", "2026-10-16", 1, true, "12:00"), e("b", "2026-10-17", 2, false, "12:00")],
                     [e("a", "2026-10-16", 10, true, "12:00"), e("c", "2026-10-17", 20, true, "12:00"), e("d", "2026-10-18", 30, true, "12:00")])
            == ["a 10", "b 2", "d 30"])
        // One copied that isn't in the overlay (days it hasn't read) stays.
        #expect(view([e("a", "2026-01-01", 1, true, "12:00")], [e("d", "2026-10-18", 30, true, "12:00")]) == ["a 1", "d 30"])
        #expect(view([e("a", "2026-01-01", 1, true, "12:00")], []) == ["a 1"] && view([], []).isEmpty)
        // Sessions stand side by side, in the order they were.
        #expect(view([e("a", "2026-10-18", 1, false, "09:00")], [e("b", "2026-10-18", 2, true, "08:00")], of: Self.tracker([:], "time")) == ["b 2", "a 1"])
        #expect(view([e("a", "2026-10-18", 1, false, "09:00")], [e("a", "2026-10-18", 2, true, "09:00")], of: Self.tracker([:], "time")) == ["a 1"])
    }

    /// Those of one moment come as they are kept: in another order each launch
    /// they would change places, and ten years of days be sorted anew.
    @Test func theOrderOfOneMoment() {
        let rows = (0 ..< 40).map { Self.entry("s\(($0 * 7) % 40)", "2026-10-18", 600, auto: true, time: "08:00") }
        let shown = HealthDerivation.view(stored: [], overlay: rows, of: Self.tracker([:], "time"))
        #expect(shown.map(\.rkey) == rows.map(\.rkey))
    }

    // MARK: What is saved of a day (invariant 5)

    @Test(arguments: [(1000, 700, 200, 500), (100, 700, 200, nil), (500, 500, 0, 0), (500, 0, 0, 500), (0, 200, 200, 0), (300, 100, 200, 300)] as [(Int, Int, Int, Int?)])
    func whatMakesUpADay(_ typed: Int, _ day: Int, _ ours: Int, _ save: Int?) {
        #expect(D.contribution(typed: typed, day: day, ours: ours, addsUp: true) == save)
        #expect(D.contribution(typed: typed, day: day, ours: ours, addsUp: false) == typed)
    }

    @Test func neverTraps() {
        for a in [Int.min, -1, 0, 1, .max] { for b in [Int.min, -1, 0, 1, .max] { for c in [Int.min, 0, .max] {
            let save = D.contribution(typed: a, day: b, ours: c, addsUp: true)
            #expect(save.map { $0 >= 0 } ?? true)
        } } }
        #expect(D.contribution(typed: .max, day: 0, ours: 0, addsUp: true) == .max)
    }
}
