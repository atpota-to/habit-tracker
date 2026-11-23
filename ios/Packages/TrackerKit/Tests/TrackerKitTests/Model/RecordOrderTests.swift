import Foundation
import Testing
import TrackerKit

/// `Model/RecordOrder.swift` (01 §3.10, §4.14) against trackerService.js's
/// own comparators and sorts (`js-model-order.json`), and 01 §6.10's
/// vectors. The `jsLocaleCompare` rows of §6.10 are in `JSCollationTests`.
@Suite struct RecordOrderTests {
    // MARK: The fixture

    struct Fixture: Decodable {
        var entryTime: [Row]
        var occurrence: [Row]
        var newest: [Row]

        /// A list of records as the store holds one it has just made
        /// (`{ rkey, value }`), and its sorted order: the places the
        /// records came from, counted from 0. One row of each table has
        /// `signs` too: character b of `signs[a]` is `<` where the
        /// comparator puts record a before record b, `>` where after, `=`
        /// where it does not order them.
        struct Row: Decodable {
            var records: [JSONObject]
            var order: String
            var signs: [String]?
        }

        static func load() throws -> Fixture {
            try JSCoreFixture.load("js-model-order")
        }
    }

    private static func records(_ row: Fixture.Row, _ collection: TrackerCollection) throws -> [RepoRecord] {
        try row.records.map { try RepoRecord(persisted: $0, defaultCollection: collection.nsid, did: "did:plc:me") }
    }

    /// Runs every row of a table: the sorted order, and the comparator for
    /// every pair of the row that has signs.
    private static func run(
        _ rows: [Fixture.Row], _ collection: TrackerCollection, _ what: String, by areInOrder: (RepoRecord, RepoRecord) -> Bool
    ) throws {
        var found = Mismatches()
        var pairs = 0
        var longest = 0
        for (number, row) in rows.enumerated() {
            let records = try records(row, collection)
            longest = max(longest, records.count)
            let sorted = Array(records.enumerated()).stableSorted { areInOrder($0.element, $1.element) }
            found.check(sorted.map { String($0.offset) }.joined(separator: " "), row.order, "list \(number) of \(records.count)")

            guard let signs = row.signs else { continue }
            #expect(signs.count == records.count)
            for (a, line) in signs.enumerated() {
                let line = Array(line)
                #expect(line.count == records.count)
                for (b, sign) in line.enumerated() {
                    pairs += 1
                    found.check(areInOrder(records[a], records[b]), sign == "<", "list \(number): is record \(a) before record \(b)")
                    found.check(areInOrder(records[b], records[a]), sign == ">", "list \(number): is record \(b) before record \(a)")
                }
            }
        }
        found.report(what)
        #expect(rows.count > 40)
        #expect(pairs > 1900, "\(what): no row has signs")
        // Long enough that the sort merges runs, and does not just insert.
        #expect(longest >= 70)
    }

    // MARK: Against trackerService.js

    @Test func byEntryTimeMatchesJS() throws {
        try Self.run(try Fixture.load().entryTime, .entry, "trackerService.js#byEntryTime", by: byEntryTime)
    }

    @Test func byOccurrenceMatchesJS() throws {
        try Self.run(try Fixture.load().occurrence, .checkin, "trackerService.js#byOccurrence", by: byOccurrence)
    }

    /// The module keeps `byNewest` to itself. The rows are the order its
    /// loaders return records in.
    @Test func byNewestMatchesJS() throws {
        try Self.run(try Fixture.load().newest, .folder, "trackerService.js's newest-first loaders", by: byNewest)
    }

    // MARK: 01 §6.10

    private static func record(_ rkey: String, _ value: JSONObject, _ collection: TrackerCollection = .entry) -> RepoRecord {
        RepoRecord(uri: buildAtUri(did: "did:plc:me", collection: collection.nsid, rkey: rkey), rkey: rkey, collection: collection.nsid, value: value)
    }

    @Test func theSpecsEntryOrder() {
        let entries = [
            Self.record("a", ["date": "2026-10-02", "createdAt": "2026-10-02T09:00"]),
            Self.record("b", ["date": "2026-10-01", "createdAt": "2026-10-01T20:00"]),
            Self.record("c", ["date": "2026-10-01", "createdAt": "2026-10-01T08:00"]),
            Self.record("d", ["createdAt": "z"]),
            Self.record("e", ["date": "2026-10-01"]),
        ]
        // (nil, z), (2026-10-01, nil), (2026-10-01, T08:00), (2026-10-01, T20:00), (2026-10-02, …)
        #expect(entries.stableSorted(by: byEntryTime).map(\.rkey) == ["d", "e", "c", "b", "a"])
    }

    @Test func theSpecsOccurrenceOrder() {
        let occurrences = [
            Self.record("x", ["date": "2026-10-02", "startedAt": "a"], .checkin),
            Self.record("evening-2026-10-01-1", ["date": "2026-10-01", "startedAt": "2026-10-01T20:00:00Z"], .checkin),
            Self.record("morning-2026-10-01-1", ["date": "2026-10-01", "startedAt": "2026-10-01T07:00:00Z"], .checkin),
            Self.record("a-2026-10-01-1", ["date": "2026-10-01", "startedAt": "2026-10-01T07:00:00Z"], .checkin),
        ]
        #expect(occurrences.stableSorted(by: byOccurrence).map(\.rkey) == ["a-2026-10-01-1", "morning-2026-10-01-1", "evening-2026-10-01-1", "x"])
    }

    /// Equal keys keep the order they came in: five trackers with one
    /// `updatedAt`, sorted newest first.
    @Test func theSpecsStableSort() {
        let trackers = (0..<5).map { index in
            Self.record("t\(index)", ["name": .string("Tracker \(index)"), "updatedAt": "2026-10-20T08:00:00.000Z", "createdAt": .string("2026-10-0\(index + 1)T08:00:00.000Z")], .number)
        }
        #expect(trackers.stableSorted(by: byNewest) == trackers)
        #expect(trackers.reversed().stableSorted(by: byNewest) == trackers.reversed())
    }

    // MARK: 03 §5.5

    @Test func theServiceSpecsOrders() {
        let entries = [
            Self.record("a", ["date": "2026-10-18", "createdAt": "2026-10-18T10:00:00.000Z"]),
            Self.record("b", ["date": "2026-10-17", "createdAt": "2026-10-17T09:00:00.000Z"]),
            Self.record("c", ["date": "2026-10-18", "createdAt": "2026-10-18T08:00:00.000Z"]),
            Self.record("d", [:]),
        ]
        #expect(entries.stableSorted(by: byEntryTime).map(\.rkey) == ["d", "b", "c", "a"])

        let occurrences = [
            Self.record("evening-2026-10-18-2", ["date": "2026-10-18", "startedAt": "2026-10-18T19:00:00.000Z"], .checkin),
            Self.record("morning-2026-10-18-1", ["date": "2026-10-18", "startedAt": "2026-10-18T07:00:00.000Z"], .checkin),
            Self.record("b", ["date": "2026-10-17"], .checkin),
            Self.record("a", ["date": "2026-10-17"], .checkin),
        ]
        #expect(occurrences.stableSorted(by: byOccurrence).map(\.rkey) == ["a", "b", "morning-2026-10-18-1", "evening-2026-10-18-2"])

        let newest = [
            Self.record("A", ["updatedAt": "2026-10-18T10:00:00.000Z"], .folder),
            Self.record("B", ["createdAt": "2026-10-19T00:00:00.000Z"], .folder),
            Self.record("C", [:], .folder),
        ]
        #expect(newest.stableSorted(by: byNewest).map(\.rkey) == ["B", "A", "C"])
    }

    // MARK: What the comparators read

    /// Each comparator is a strict order: no record comes before itself,
    /// and of two records at most one comes before the other.
    @Test func noRecordComesBeforeItself() throws {
        let fixture = try Fixture.load()
        let tables: [(rows: [Fixture.Row], collection: TrackerCollection, order: (RepoRecord, RepoRecord) -> Bool)] = [
            (fixture.entryTime, .entry, byEntryTime), (fixture.occurrence, .checkin, byOccurrence), (fixture.newest, .folder, byNewest),
        ]
        for table in tables {
            for row in table.rows.prefix(12) {
                let records = try Self.records(row, table.collection)
                for a in records {
                    #expect(!table.order(a, a))
                    for b in records {
                        #expect(!(table.order(a, b) && table.order(b, a)))
                    }
                }
            }
        }
    }

    /// `updatedAt || createdAt`: a record that was never updated sorts by
    /// when it was made, and an empty or `null` `updatedAt` counts as none.
    @Test func newestReadsUpdatedAtThenCreatedAt() {
        let updated = Self.record("u", ["updatedAt": "2026-10-03T00:00:00.000Z", "createdAt": "2026-10-01T00:00:00.000Z"], .folder)
        let made = Self.record("m", ["createdAt": "2026-10-02T00:00:00.000Z"], .folder)
        let emptied = Self.record("e", ["updatedAt": "", "createdAt": "2026-10-04T00:00:00.000Z"], .folder)
        let nulled = Self.record("n", ["updatedAt": .null, "createdAt": "2026-10-05T00:00:00.000Z"], .folder)
        let neither = Self.record("x", [:], .folder)
        #expect([neither, updated, made, emptied, nulled].stableSorted(by: byNewest).map(\.rkey) == ["n", "e", "u", "m", "x"])
        #expect(byNewest(updated, made) && !byNewest(made, updated))
        #expect(!byNewest(neither, updated) && byNewest(updated, neither))
    }

    /// JS `String(x || '')`: a value that is not a string sorts as the text
    /// JS makes of it, and a falsy one as nothing.
    @Test func aValueThatIsNotAStringSortsAsItsText() {
        let five = Self.record("a", ["date": 5])
        let text = Self.record("b", ["date": "5"])
        let zero = Self.record("c", ["date": 0])
        let none = Self.record("d", [:])
        let yes = Self.record("e", ["date": true])
        // 5 and "5" tie; 0 and a missing date tie, and sort first.
        #expect(!byEntryTime(five, text) && !byEntryTime(text, five))
        #expect(!byEntryTime(zero, none) && !byEntryTime(none, zero))
        #expect(byEntryTime(zero, five) && byEntryTime(none, text))
        // `true` is the text "true", after any digit.
        #expect(byEntryTime(five, yes) && !byEntryTime(yes, five))
        #expect([yes, text, none, five, zero].stableSorted(by: byEntryTime).map(\.rkey) == ["d", "c", "b", "a", "e"])
    }

    /// The comparison is `localeCompare`'s, not byte order: `.000Z` sorts
    /// before `+01:00`, and a capital after its small letter.
    @Test func theOrderIsLocaleCompares() {
        let utc = Self.record("a", ["date": "2026-10-20", "createdAt": "2026-10-20T08:00:00.000Z"])
        let offset = Self.record("b", ["date": "2026-10-20", "createdAt": "2026-10-20T08:00:00+01:00"])
        #expect(byEntryTime(utc, offset) && !byEntryTime(offset, utc))
        #expect("+" < ".")

        let small = Self.record("3kabc", ["date": "2026-10-20", "startedAt": "s"], .checkin)
        let capital = Self.record("3kAbc", ["date": "2026-10-20", "startedAt": "s"], .checkin)
        #expect(byOccurrence(small, capital) && !byOccurrence(capital, small))
        #expect("3kAbc" < "3kabc")
    }

    // MARK: stableSorted

    /// Items that tie stay in the order they came in, for a list long
    /// enough that the sort merges runs.
    @Test func tiesKeepTheirOrder() {
        // 5,000 items in 7 groups, drawn by a fixed rule.
        var seed: UInt32 = 2026
        let items: [(group: Int, place: Int)] = (0..<5000).map { place in
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return (Int(seed >> 16) % 7, place)
        }
        let sorted = items.stableSorted { $0.group < $1.group }
        #expect(sorted.count == items.count)
        for (before, after) in zip(sorted, sorted.dropFirst()) {
            #expect(before.group < after.group || (before.group == after.group && before.place < after.place))
        }
        // The same as sorting on the group and then the place.
        #expect(sorted.map(\.place) == items.sorted { ($0.group, $0.place) < ($1.group, $1.place) }.map(\.place))
    }

    @Test func stableSortedOfLittle() {
        #expect([Int]().stableSorted(by: <) == [])
        #expect([1].stableSorted(by: <) == [1])
        #expect([3, 1, 2].stableSorted(by: <) == [1, 2, 3])
        #expect([3, 1, 2].stableSorted(by: >) == [3, 2, 1])
    }

    /// A comparator that throws is passed on.
    @Test func aThrowingComparator() {
        struct Stop: Error {}
        #expect(throws: Stop.self) {
            _ = try [2, 1].stableSorted { _, _ in throw Stop() }
        }
    }
}
