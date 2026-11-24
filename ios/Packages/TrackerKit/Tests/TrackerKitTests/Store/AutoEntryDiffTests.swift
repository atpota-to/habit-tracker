import Foundation
import Testing
import TrackerKit

/// The one diff for connections and Apple Health (00 C-9): 02 §5.20's
/// connected-tracker cases as pure diffs, Health's modes, the rules C-9
/// adds, and every row of `js-store-pure-connection.json`, which ran
/// trackerStore.js's own `syncConnectedTracker` and kept the ops it queued.
///
/// §5.20's last two rows (a tracker deleted while the source was read, a
/// tracker that is not a number tracker) are the store's checks around the
/// diff, not the diff: unit 3o's `TrackerStore+Connections` holds them.
@Suite struct AutoEntryDiffTests {
    private static let me = "did:plc:me"
    private static let trackerUri = "at://did:plc:me/to.atpota.tracker.number/posts"
    private static let entryNSID = "to.atpota.tracker.entry"
    private static let london = JSCoreFixture.london

    private static func entry(_ date: String, _ value: Int?, auto: Bool, rkey: String? = nil, extra: JSONObject = [:]) -> EntryRef {
        let key = rkey ?? deterministicEntryRkey(trackerUri: trackerUri, date: date)
        var record: JSONObject = ["tracker": .string(trackerUri), "trackerKind": "number", "date": .string(date), "createdAt": .string("\(date)T12:00:00.000Z")]
        if let value { record["value"] = .int(value) }
        if auto { record["auto"] = true }
        record.merge(extra) { _, new in new }
        return RepoRecord(uri: "at://\(me)/\(entryNSID)/\(key)", rkey: key, collection: entryNSID, value: record)
    }

    private static func derived(_ days: [(String, Int)]) -> [AutoEntryDiff.Derived] {
        AutoEntryDiff.connectionDerived(days.map { SyntheticEntry(date: $0.0, value: $0.1) }, trackerUri: trackerUri)
    }

    private static let tracker = RepoRecord(uri: trackerUri, rkey: "posts", collection: "to.atpota.tracker.number",
                                            value: ["connection": ["collection": "app.bsky.feed.post", "connectedAt": "2026-10-15T10:00:00.000Z"]])

    /// 02 §5.20's existing entries: manual 10-16 (5); auto 10-15 (2), 10-14 (1, before connecting), 10-17 (3).
    private static let existing = [
        entry("2026-10-14", 1, auto: true), entry("2026-10-15", 2, auto: true), entry("2026-10-16", 5, auto: false), entry("2026-10-17", 3, auto: true),
    ]

    private static func diff(_ derived: [AutoEntryDiff.Derived], _ mode: AutoEntryDiff.Mode, existing: [EntryRef] = existing) -> [AutoEntryDiff.Op] {
        AutoEntryDiff.diff(derived: derived, existing: existing, mode: mode, compareKeys: AutoEntryDiff.connectionCompareKeys, dayKeyed: true)
    }

    private static func puts(_ ops: [AutoEntryDiff.Op]) -> [JSONObject] {
        ops.compactMap { if case .put(let d) = $0 { AutoEntryDiff.connectionRecord(d, tracker: tracker, connectedDay: "2026-10-15") } else { nil } }
    }

    private static func deletes(_ ops: [AutoEntryDiff.Op]) -> [String?] {
        ops.compactMap { if case .delete(_, let date) = $0 { date } else { nil } }
    }

    // MARK: 02 §5.20

    @Test func forward() {
        let ops = Self.diff(Self.derived([("2026-10-15", 2), ("2026-10-16", 4), ("2026-10-17", 7), ("2026-10-18", 1)]), .forward(connectedDay: "2026-10-15"))
        #expect(ops.count == 2)
        #expect(Self.deletes(ops).isEmpty)
        let records = Self.puts(ops)
        #expect(records.map { [$0["date"], $0["value"], $0["backfill"]] } == [["2026-10-17", 7, nil], ["2026-10-18", 1, nil]])
        for record in records {
            #expect(record["auto"] == true)
            #expect(record["createdAt"] == .string("\(record["date"]?.stringValue ?? "")T12:00:00.000Z"))
        }
        #expect(ops.map(\.rkey) == ["2026-10-17", "2026-10-18"].map { deterministicEntryRkey(trackerUri: Self.trackerUri, date: $0) })
    }

    @Test func historyNotCapped() {
        let ops = Self.diff(Self.derived([("2026-10-13", 1), ("2026-10-15", 2), ("2026-10-17", 7)]), .history(capped: false))
        #expect(ops.count == 3)
        #expect(Self.deletes(ops) == ["2026-10-14"])
        #expect(Self.puts(ops).map { [$0["date"], $0["value"], $0["backfill"]] } == [["2026-10-13", 1, true], ["2026-10-17", 7, nil]])
    }

    @Test func historyCapped() {
        let ops = Self.diff(Self.derived([("2026-10-13", 1), ("2026-10-15", 2), ("2026-10-17", 7)]), .history(capped: true))
        #expect(ops.count == 2 && Self.deletes(ops).isEmpty)
    }

    // MARK: The rules

    @Test func theConnectionRecord() {
        let put = AutoEntryDiff.Derived(rkey: "k", date: "2026-10-12", fields: ["value": 30])
        let record = AutoEntryDiff.connectionRecord(put, tracker: Self.tracker, connectedDay: "2026-10-15")
        #expect(record == ["$type": .string(Self.entryNSID), "tracker": .string(Self.trackerUri), "trackerKind": "number", "date": "2026-10-12",
                           "value": 30, "visibility": "unlisted", "auto": true, "createdAt": "2026-10-12T12:00:00.000Z", "backfill": true])
        var shared = Self.tracker
        shared.value["visibility"] = "public"
        #expect(AutoEntryDiff.connectionRecord(put, tracker: shared, connectedDay: "2026-10-12")["visibility"] == "public")
        #expect(AutoEntryDiff.connectionRecord(put, tracker: shared, connectedDay: "2026-10-12")["backfill"] == nil)
        shared.value["visibility"] = ""
        #expect(AutoEntryDiff.connectionRecord(put, tracker: shared, connectedDay: "2026-10-12")["visibility"] == "unlisted")
    }

    @Test func valuesCompareAsJSNumberDoes() {
        let existing = [
            Self.entry("2026-10-15", nil, auto: true, extra: ["value": "3"]),
            Self.entry("2026-10-16", nil, auto: true, extra: ["value": .double(4)]),
            Self.entry("2026-10-17", nil, auto: true),
            Self.entry("2026-10-18", 1, auto: false, extra: ["auto": 0]),
        ]
        let ops = Self.diff(Self.derived([("2026-10-15", 3), ("2026-10-16", 4), ("2026-10-17", 0), ("2026-10-18", 2)]), .forward(connectedDay: "2026-10-01"),
                            existing: existing)
        // "3" and 4.0 match; a missing value is NaN and matches nothing; a
        // falsy `auto` is a hand-logged day.
        #expect(ops == Self.derived([("2026-10-17", 0)]).map(AutoEntryDiff.Op.put))
    }

    @Test func anAutoEntryUnderAnotherKeyIsDeletedUnderItsOwn() {
        let stray = Self.entry("2026-10-16", 2, auto: true, rkey: "3kstray")
        let ops = Self.diff([], .forward(connectedDay: "2026-10-01"), existing: [stray])
        #expect(ops == [.delete(rkey: "3kstray", date: "2026-10-16")])
    }

    @Test func onADayKeyedTrackerADayIsOneEntryWhateverItsKey() {
        // An auto day under another key that already holds the value, and a
        // hand-logged day under another key: the JS's maps are by date.
        let existing = [Self.entry("2026-10-16", 2, auto: true, rkey: "3kauto"), Self.entry("2026-10-17", 5, auto: false, rkey: "3kmanual")]
        #expect(Self.diff(Self.derived([("2026-10-16", 2), ("2026-10-17", 1)]), .history(capped: false), existing: existing).isEmpty)
        // Keyed by rkey, the same entries are two others.
        let byRkey = AutoEntryDiff.diff(derived: Self.derived([("2026-10-16", 2), ("2026-10-17", 1)]), existing: existing, mode: .history(capped: false),
                                        compareKeys: ["value"], dayKeyed: false)
        #expect(byRkey.count == 3)
    }

    @Test func aDerivedEntryNeverPutsOverAHandLoggedOne() {
        // A hand-logged entry under the key a derived day would write, though
        // it says another day: C-9 puts over `auto` entries only.
        let rkey = deterministicEntryRkey(trackerUri: Self.trackerUri, date: "2026-10-18")
        let manual = Self.entry("2026-10-11", 9, auto: false, rkey: rkey)
        #expect(Self.diff(Self.derived([("2026-10-18", 1)]), .history(capped: false), existing: [manual]).isEmpty)
    }

    @Test func theOpsAreDeletesThenPutsEachByDateThenRkey() {
        let existing = [Self.entry("2026-10-17", 1, auto: true, rkey: "b"), Self.entry("2026-10-16", 1, auto: true, rkey: "z"),
                        Self.entry("2026-10-17", 1, auto: true, rkey: "a")]
        let derived = [AutoEntryDiff.Derived(rkey: "y", date: "2026-10-18", fields: ["value": 1]),
                       AutoEntryDiff.Derived(rkey: "x", date: "2026-10-18", fields: ["value": 1]),
                       AutoEntryDiff.Derived(rkey: "w", date: "2026-10-15", fields: ["value": 1])]
        let ops = AutoEntryDiff.diff(derived: derived, existing: existing, mode: .history(capped: false), compareKeys: ["value"], dayKeyed: false)
        #expect(ops.map(\.rkey) == ["z", "a", "b", "w", "x", "y"])
    }

    @Test func healthDeletesOnlyOnTheDaysItVouchesFor() {
        // A time tracker's Health sessions: one entry per sample, keyed by rkey.
        func session(_ rkey: String, _ date: String, seconds: Int, auto: Bool, choice: String? = nil) -> EntryRef {
            var value: JSONObject = ["tracker": .string(Self.trackerUri), "trackerKind": "time", "date": .string(date), "value": .int(seconds),
                                     "startedAt": .string("\(date)T07:00:00.000Z")]
            if auto { value["auto"] = true }
            if let choice { value["choice"] = .string(choice) }
            return RepoRecord(uri: "at://\(Self.me)/\(Self.entryNSID)/\(rkey)", rkey: rkey, collection: Self.entryNSID, value: value)
        }
        func derived(_ rkey: String, _ date: String, seconds: Int, choice: String? = nil) -> AutoEntryDiff.Derived {
            var fields: JSONObject = ["value": .int(seconds), "startedAt": .string("\(date)T07:00:00.000Z")]
            if let choice { fields["choice"] = .string(choice) }
            return AutoEntryDiff.Derived(rkey: rkey, date: date, fields: fields)
        }
        let existing = [
            session("m1", "2026-10-18", seconds: 60, auto: false),
            session("a1", "2026-10-18", seconds: 600, auto: true, choice: "Yoga"),
            session("a2", "2026-10-17", seconds: 300, auto: true),
            session("a3", "2026-10-10", seconds: 300, auto: true),
            session("a5", "2026-10-18", seconds: 900, auto: true),
        ]
        let ops = AutoEntryDiff.diff(
            derived: [derived("a1", "2026-10-18", seconds: 600, choice: "Yoga"), derived("a4", "2026-10-18", seconds: 120),
                      derived("m1", "2026-10-18", seconds: 60), derived("a5", "2026-10-18", seconds: 900, choice: "Run")],
            existing: existing, mode: .health(deletableDays: ["2026-10-17", "2026-10-18"]),
            compareKeys: ["value", "startedAt", "endedAt", "choice"], dayKeyed: false)
        // a1 is the same; a5's category changed; m1 is hand-logged; a2 has
        // gone on a day Health vouches for, a3 on one it does not; a manual
        // entry on a day does not stop a sample of that day.
        #expect(ops == [.delete(rkey: "a2", date: "2026-10-17"), .put(derived("a4", "2026-10-18", seconds: 120)),
                        .put(derived("a5", "2026-10-18", seconds: 900, choice: "Run"))])
        // A number tracker's day from Health skips a hand-logged day.
        let day = AutoEntryDiff.diff(derived: Self.derived([("2026-10-16", 4), ("2026-10-17", 3)]), existing: Self.existing,
                                     mode: .health(deletableDays: []), compareKeys: ["value"], dayKeyed: true)
        #expect(day.isEmpty)
    }

    /// Three years of Health sessions, three a day, all gone from Health,
    /// with Health vouching for every day: each vanished entry finds its day
    /// in the set at once (it once looked through every day for each).
    @Test func aLongHistoryVouchedForIsDiffedQuickly() {
        let cal = Self.london
        let start = cal.make(2023, 0, 1)
        let days = (0..<1095).map { cal.dayKey(cal.addingDays($0, to: start)) }
        var existing: [EntryRef] = []
        for (i, day) in days.enumerated() {
            for n in 0..<3 {
                let rkey = "hk\(i)-\(n)"
                existing.append(RepoRecord(uri: "at://\(Self.me)/\(Self.entryNSID)/\(rkey)", rkey: rkey, collection: Self.entryNSID,
                                           value: ["tracker": .string(Self.trackerUri), "trackerKind": "time", "date": .string(day), "value": 60, "auto": true]))
            }
        }
        // One day Health no longer vouches for keeps its three.
        let vouched = Set(days.filter { $0 != "2024-02-29" })
        let started = ContinuousClock.now
        let ops = AutoEntryDiff.diff(derived: [], existing: existing, mode: .health(deletableDays: vouched),
                                     compareKeys: ["value", "startedAt", "endedAt", "choice"], dayKeyed: false)
        let took = ContinuousClock.now - started
        #expect(ops.count == 3282)
        #expect(!ops.contains { if case .delete(_, "2024-02-29"?) = $0 { true } else { false } })
        #expect(ops.first == .delete(rkey: "hk0-0", date: "2023-01-01"))
        #expect(took < .seconds(1), "took \(took)")
    }

    // MARK: js-store-pure-connection.json

    @Test func everyRowOfTheJS() throws {
        let fixture = try JSStorePureFixture.load("js-store-pure-connection", as: JSStorePureFixture.Connection.self)
        var mismatches = Mismatches()
        for row in fixture.rows {
            let tracker = try JSStorePureFixture.record(row.tracker, collection: "to.atpota.tracker.number")
            let existing = try row.existing.map { try JSStorePureFixture.record($0, collection: Self.entryNSID) }
            let connection = try #require(tracker.tracker.connection)
            let connectedDay = try #require(Connections.localDateOf(connection.connectedAt, cal: Self.london))
            let days = try row.derived.map { pair -> SyntheticEntry in
                let parts = try #require(pair.arrayValue)
                return SyntheticEntry(date: try #require(parts.first?.stringValue), value: try #require(parts.last?.intValue))
            }
            // The days the store derives are deriveEntries' (Connections.swift), the same on both sides.
            let swiftDays = Connections.deriveEntries(row.records, connection, scale: tracker.tracker.scale ?? 0,
                                                      since: row.history ? nil : connectedDay, cal: Self.london)
            mismatches.check(swiftDays, days, "\(row.name) deriveEntries")

            let ops = AutoEntryDiff.diff(derived: AutoEntryDiff.connectionDerived(days, trackerUri: tracker.uri), existing: existing,
                                         mode: row.history ? .history(capped: row.capped) : .forward(connectedDay: connectedDay),
                                         compareKeys: AutoEntryDiff.connectionCompareKeys, dayKeyed: true)
            let queued = ops.map { op -> JSStorePureFixture.Connection.Op in
                switch op {
                case .delete(let rkey, _):
                    return .init(type: "delete", rkey: rkey, space: LeakRule.spaceOf(tracker), record: nil)
                case .put(let derived):
                    let record = AutoEntryDiff.connectionRecord(derived, tracker: tracker, connectedDay: connectedDay)
                    return .init(type: "put", rkey: derived.rkey, space: LeakRule.inferSpace(collection: Self.entryNSID, record: record), record: record)
                }
            }
            mismatches.check(queued, row.ops, "\(row.name) ops")
            mismatches.check(row.result.ok, true, "\(row.name) ok")
            mismatches.check(ops.count, row.result.changed ?? -1, "\(row.name) changed")
            mismatches.check(row.result.capped, Optional(row.capped), "\(row.name) capped")
        }
        #expect(fixture.rows.count >= 70)
        #expect(fixture.rows.contains { row in row.ops.contains { $0.type == "delete" } && row.ops.contains { $0.space != nil } })
        mismatches.report("js-store-pure-connection")
    }
}
