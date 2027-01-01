// What a derived count changes in the entries it keeps (docs/ios/port/
// 00-conventions.md C-9; 02-store.md vectors §5.20's pure half; 20-healthkit.md
// §7.3). The records the store writes from it are `ConnectedSyncTests`'.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AutoEntryDiffTests {
    typealias V = StoreVectors
    typealias Diff = AutoEntryDiff
    static let run = V.uri("number", "run1")

    private func rkey(_ day: String) -> String { deterministicEntryRkey(trackerUri: Self.run, date: "2026-10-\(day)") }

    private func entry(_ day: String, _ value: JSONValue, auto: Bool = true, kind: String = "number") -> RepoRecord {
        var record: JSONObject = ["tracker": .string(Self.run), "trackerKind": .string(kind),
                                  "date": .string("2026-10-\(day)"), "value": value]
        if auto { record["auto"] = true }
        return V.row("entry", rkey(day), record)
    }

    private func derived(_ days: [(String, Int)]) -> [Diff.Derived] {
        days.map { .init(SyntheticEntry(rkey: "conn-2026-10-\($0.0)", date: "2026-10-\($0.0)", value: $0.1), of: Self.run) }
    }

    /// "17 = 7" for a put, "- 14" for a delete.
    private func say(_ ops: [Diff.Op]) -> [String] {
        ops.map { op in
            #expect(op.rkey == rkey(String(op.date.suffix(2))), "the day's own rkey")
            return switch op {
            case .delete(_, let date): "- \(date.suffix(2))"
            case .put(let entry): "\(entry.date.suffix(2)) = \(entry.fields["value"].map(jsString) ?? "?")"
            }
        }
    }

    /// A manual 16th; auto 15th, 14th (before it was connected) and 17th.
    private var existing: [RepoRecord] {
        [entry("16", 5, auto: false), entry("15", 2), entry("14", 1), entry("17", 3)]
    }

    @Test func forward() {
        let ops = Diff.diff(derived: derived([("15", 2), ("16", 4), ("17", 7), ("18", 1)]), existing: existing,
                            mode: .forward(connectedDay: "2026-10-15"))
        #expect(say(ops) == ["17 = 7", "18 = 1"])
        let none = Diff.diff(derived: [], existing: existing, mode: .forward(connectedDay: "2026-10-15"))
        #expect(say(none) == ["- 15", "- 17"], "a day the source no longer has, since it was connected")
    }

    @Test func history() {
        let days = derived([("13", 1), ("15", 2), ("17", 7)])
        #expect(say(Diff.diff(derived: days, existing: existing, mode: .history())) == ["- 14", "13 = 1", "17 = 7"])
        #expect(say(Diff.diff(derived: days, existing: existing, mode: .history(cut: Diff.Cut(reached: "2026-10-12")))) == ["13 = 1", "17 = 7"])
        // Worked out from a day on, an earlier one that was counted stays.
        #expect(say(Diff.diff(derived: derived([("15", 2), ("17", 7)]), existing: existing, mode: .history(from: "2026-10-15"))) == ["17 = 7"])
        #expect(say(Diff.diff(derived: days, existing: existing, mode: .history(from: "2026-10-13"))) == ["- 14", "13 = 1", "17 = 7"])
    }

    // MARK: A read cut short

    /// The day it stopped in was read in part, and the days before it weren't:
    /// what was counted there stays, and no other day goes.
    @Test func cutShort() {
        let days = derived([("13", 1), ("14", 9), ("15", 1), ("17", 7), ("18", 1)])
        func ops(_ days: [Diff.Derived], _ mode: Diff.Mode) -> [String] { say(Diff.diff(derived: days, existing: existing, mode: mode)) }
        let cut = Diff.Cut(reached: "2026-10-15")
        #expect(ops(days, .forward(connectedDay: "2026-10-01", cut: cut)) == ["17 = 7", "18 = 1"])
        #expect(ops([], .forward(connectedDay: "2026-10-01", cut: cut)).isEmpty)
        #expect(ops(days, .history(cut: cut)) == ["13 = 1", "17 = 7", "18 = 1"], "an import still brings in a day it finds")
        #expect(ops([], .history(cut: cut)).isEmpty)
        for mode in [Diff.Mode.forward(connectedDay: "2026-10-01", cut: Diff.Cut(reached: nil)), .history(cut: Diff.Cut(reached: nil))] {
            #expect(ops(days, mode).isEmpty, "where it stopped can't be told")
        }
    }

    /// Told to count another way, the days it read whole are counted again,
    /// those with nothing left too.
    @Test func cutShortAndCountedAnotherWay() {
        let cut = Diff.Cut(reached: "2026-10-14", isRecount: true)
        for mode in [Diff.Mode.forward(connectedDay: "2026-10-01", cut: cut), .history(cut: cut)] {
            let ops = Diff.diff(derived: derived([("14", 9), ("17", 1)]), existing: existing, mode: mode)
            #expect(say(ops) == ["- 15", "17 = 1"])
        }
    }

    /// A value first seen before what was read looks new on the next day it
    /// comes up. The last day counted, and those after, may grow.
    @Test func firstTimesCutShort() {
        let held = [entry("12", 4), entry("15", 2), entry("17", 3), entry("20", 1)]
        let days = derived([("12", 6), ("15", 1), ("17", 5), ("18", 2), ("20", 3), ("21", 1)])
        func ops(from day: String?) -> [String] {
            say(Diff.diff(derived: days, existing: held, mode: .history(cut: Diff.Cut(reached: "2026-10-10", firstTimesFrom: day))))
        }
        #expect(ops(from: "") == ["15 = 1", "20 = 3", "21 = 1"])
        #expect(ops(from: "2026-10-15") == ["12 = 6", "15 = 1", "20 = 3", "21 = 1"], "nothing was counted before that")
        #expect(ops(from: nil) == ["12 = 6", "15 = 1", "17 = 5", "18 = 2", "20 = 3", "21 = 1"], "not a count of first times")
    }

    /// The 3rd holds two books, then one; the 20th only a whole read.
    @Test func booksAndFilms() {
        func ops(_ days: [(String, Int)], _ held: [RepoRecord], _ mode: Diff.Mode) -> [String] {
            say(Diff.diff(derived: derived(days), existing: held, mode: mode))
        }
        let connected = Diff.Mode.forward(connectedDay: "2026-10-01")
        #expect(ops([("03", 2)], [], connected) == ["03 = 2"])
        #expect(ops([("03", 2)], [entry("03", 2)], connected).isEmpty)
        #expect(ops([("03", 1)], [entry("03", 2)], connected) == ["03 = 1"])
        #expect(ops([("03", 1)], [entry("03", 2), entry("02", 1)], .history(cut: Diff.Cut(reached: "2026-10-01"))) == ["03 = 1"])
        #expect(ops([("03", 1)], [entry("03", 1), entry("02", 1)], .history()) == ["- 02"])
    }

    /// `Number(prev) !== Number(value)`.
    @Test func valuesAsNumbers() {
        let forward = Diff.Mode.forward(connectedDay: "2026-10-01")
        #expect(Diff.diff(derived: derived([("03", 2)]), existing: [entry("03", "2")], mode: forward).isEmpty)
        #expect(Diff.diff(derived: derived([("03", 2)]), existing: [entry("03", 2.0)], mode: forward).isEmpty)
        #expect(Diff.diff(derived: derived([("03", 0)]), existing: [entry("03", "x")], mode: forward).count == 1)
    }

    // MARK: Health

    @Test func onlyTheDaysHealthVouchesFor() {
        let mode = Diff.Mode.health(deletableDays: ["2026-10-17"])
        #expect(say(Diff.diff(derived: [], existing: existing, mode: mode, compareKeys: nil)) == ["- 17"])
        #expect(Diff.diff(derived: [], existing: existing, mode: .health(deletableDays: []), compareKeys: nil).isEmpty)
        let days = derived([("16", 9), ("17", 3), ("18", 2)])
        #expect(say(Diff.diff(derived: days, existing: existing, mode: mode, compareKeys: nil)) == ["18 = 2"],
                "the 16th was logged by hand")
    }

    /// Sleep: many a day, each under its sample's rkey, compared by all it
    /// says.
    @Test func manyADay() {
        func night(_ rkey: String, _ value: Int, end: String) -> Diff.Derived {
            .init(rkey: rkey, date: "2026-10-17", fields: ["value": .int(value), "endedAt": .string(end)])
        }
        func held(_ rkey: String, _ value: Int, end: String, auto: Bool = true) -> RepoRecord {
            var record: JSONObject = ["trackerKind": "time", "date": "2026-10-17", "value": .int(value), "endedAt": .string(end)]
            if auto { record["auto"] = true }
            return V.row("entry", rkey, record)
        }
        let existing = [held("a", 60, end: "x"), held("b", 60, end: "x"), held("c", 60, end: "x"), held("mine", 5, end: "x", auto: false)]
        let ops = Diff.diff(derived: [night("a", 60, end: "x"), night("b", 60, end: "y"), night("d", 30, end: "x"), night("mine", 9, end: "x")],
                            existing: existing, mode: .health(deletableDays: ["2026-10-17"]), compareKeys: nil)
        #expect(ops == [.delete(rkey: "c", date: "2026-10-17"), .put(night("b", 60, end: "y")), .put(night("d", 30, end: "x"))],
                "one logged by hand that day doesn't hold the day, only its own rkey")
        let byValue = Diff.diff(derived: [night("b", 60, end: "y")], existing: [held("b", 60, end: "x")], mode: .history(cut: Diff.Cut(reached: "2026-10-01")))
        #expect(byValue.isEmpty)
    }

    @Test func theLastOfTwo() {
        let ops = Diff.diff(derived: derived([("03", 1), ("03", 4)]), existing: [], mode: .history())
        #expect(say(ops) == ["03 = 4"])
        #expect(Diff.diff(derived: [], existing: [], mode: .history()).isEmpty)
    }
}
