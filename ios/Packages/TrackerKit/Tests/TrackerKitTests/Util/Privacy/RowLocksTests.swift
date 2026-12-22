// RowLocks: `src/utils/rowLocks.js` (docs/ios/port/08-utils-privacy-areas.md
// §2.2, §3.3, vectors §5.2; check-checkin-flow's rowLocks groups).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct RowLocksTests {
    typealias F = PrivacyFixtures
    typealias R = RowLocks
    private static let u = "Kept in your private space, which isn’t available here."
    private let off = RowLocksTests.locks("hr")
    private let defs = ["distance", "moving", "hr", "kcal"].map { FieldDef(raw: ["key": .string($0)]) }

    private static func locks(_ keys: String...) -> InputLocks {
        InputLocks(keys.map { InputLock(key: $0, words: u) })
    }
    private func kv(_ key: String, _ value: JSONValue) -> JSONValue { F.kv(key, value) }
    private func keys(_ defs: [FieldDef]) -> [String] { defs.compactMap(\.key) }

    @Test func lockedKeys() {
        #expect(R.lockedKeys(off) == ["hr"])
        #expect(R.lockedKeys(InputLocks([InputLock(key: "hr", words: Self.u), InputLock(key: "kcal", words: "")])) == ["hr"])
        #expect(R.lockedKeys(Self.locks("moving", "hr")) == ["moving", "hr"])
        #expect(R.lockedKeys(.empty) == [] && R.lockedKeys(nil) == [])
    }

    @Test func unlockedDefs() {
        #expect(keys(R.unlockedDefs(defs, off)) == ["distance", "moving", "kcal"])
        #expect(R.unlockedDefs(defs, Self.locks("gone")) == defs && R.unlockedDefs(defs, .empty) == defs)
        #expect(R.unlockedDefs(nil, off) == [])
    }

    @Test func withoutLocked() {
        let row = [kv("distance", 24100), kv("moving", 61), kv("hr", 151), kv("kcal", 540)]
        #expect(R.withoutLocked(row, off) == [kv("distance", 24100), kv("moving", 61), kv("kcal", 540)])
        #expect(R.withoutLocked(row, .empty) == row && R.withoutLocked(nil, off) == [])
    }

    @Test func heldDraft() {
        let held: RowDraft = ["distance": .text("24.1"), "moving": .text("61"), "hr": .text("148"), "kcal": .text("512")]
        let blank = held.mapValues { _ in RowDraftValue.text("") }
        func with(_ d: RowDraft, hr: String) -> RowDraft { d.merging(["hr": .text(hr)]) { $1 } }
        // Same again on a new row leaves the locked column empty.
        #expect(R.heldDraft(held, from: blank, off) == with(held, hr: ""))
        // A locked input shows what is held.
        #expect(R.heldDraft(with(held, hr: "99"), from: held, off) == held)
        #expect(R.heldDraft(held, from: held, off) == held)
        // A column that just unlocked.
        #expect(R.heldDraft(with(held, hr: ""), from: held, .empty, keys: ["hr"]) == held)
        #expect(R.heldDraft(held, from: ["distance": .text("1")], off) == held)
        #expect(R.heldDraft(["rest": .flag(true)], from: ["rest": .flag(false)], Self.locks("rest")) == ["rest": .flag(false)])
        #expect(R.heldDraft([:], from: ["hr": .text("1")], off) == ["hr": .text("1")])
        #expect(R.heldDraft(held, from: nil, off) == held)
    }

    @Test func seedWith() throws {
        func row(_ rkey: String, _ fields: [JSONValue]) -> EntryRef { F.entryRow(F.ride, rkey, fields) }
        func fields(_ e: EntryRef?) -> [JSONValue]? { e?.value["fields"]?.arrayValue }
        let seed = row("a", [kv("distance", 1), kv("moving", 2)])
        let joined = try #require(FieldPrivacy.joinPart(seed, F.partRow(F.ride, "a", [kv("hr", 148)])))
        #expect(fields(joined) == [kv("distance", 1), kv("moving", 2), kv("hr", 148)] && joined.part != nil)
        let merged = R.seedWith(seed, row: joined, keys: ["hr"])
        #expect(fields(merged) == [kv("distance", 1), kv("moving", 2), kv("hr", 148)])
        #expect(merged?.rkey == "a" && merged?.value["tracker"] == seed.value["tracker"] && merged?.part == nil)
        #expect(R.seedWith(seed, row: joined, keys: []) == seed)
        #expect(R.seedWith(nil, row: joined, keys: ["hr"]) == joined)
        #expect(R.seedWith(nil, row: nil, keys: ["hr"]) == nil)
        #expect(fields(R.seedWith(seed, row: row("b", [kv("hr", 9), kv("moving", 99)]), keys: ["moving", "hr"]))
            == [kv("distance", 1), kv("hr", 9), kv("moving", 99)])
    }

    @Test func lockedOnce() {
        let first = [kv("distance", 1), kv("hr", 140)], second = [kv("distance", 2)]
        #expect(R.lockedOnce([first, second, [kv("distance", 3), kv("hr", 150), kv("kcal", 400)]], off)
            == [first, second, [kv("distance", 3), kv("kcal", 400)]])
        for rows in [[[kv("distance", 1)], [kv("kcal", 4)]], [[kv("hr", 1)], second], []] {
            #expect(R.lockedOnce(rows, off) == rows)
        }
    }

    // MARK: The bench, over 04's form helpers

    private let schema = DatasetSchema(cal: JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!),
                                       locale: Locale(identifier: "en_US"),
                                       words: DateWords(locale: Locale(identifier: "en_US"),
                                                        cal: JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)),
                                       viewer: UnitsViewer(system: .metric, did: PrivacyFixtures.me))

    private func columns(_ t: TrackerRef) -> [FieldDef] {
        (t.value["fields"]?.arrayValue ?? []).compactMap { FieldDef(json: $0) }
    }

    @Test func aRequiredPrivateColumnNeverBlocks() {
        let t = F.ride(cols: [F.distance, F.moving, F.setting("required", true, F.hr), F.kcal])
        let cols = columns(t)
        let draft = DatasetSchema.blankDraft(cols).merging([
            "distance": .text("24.1"), "moving": .text("61"), "kcal": .text("540"),
        ]) { $1 }
        #expect(schema.missingRequired(cols, draft: draft, tracker: t).map(\.key) == ["hr"])
        #expect(schema.missingRequired(R.unlockedDefs(cols, off), draft: draft, tracker: t).isEmpty)
        let typed = draft.merging(["hr": .text("151")]) { $1 }
        #expect(schema.draftToFields(R.unlockedDefs(cols, off), draft: typed, tracker: t).map(\.key)
            == ["distance", "moving", "kcal"])
        let only = DatasetSchema.blankDraft(cols).merging(["hr": .text("151")]) { $1 }
        #expect(schema.draftToFields(R.unlockedDefs(cols, off), draft: only, tracker: t).isEmpty)
        let whole = schema.draftToFields(cols, draft: typed, tracker: t).map { JSONValue.object($0.raw) }
        #expect(R.withoutLocked(whole, off).last == kv("kcal", 540) && R.withoutLocked(whole, off).count == 3)
    }

    @Test func aWorkoutsPrivateColumns() throws {
        let elevation = F.col("elevation", "Elevation gain", ["unit": "m", "scale": 3, "dimension": "elevation"])
        let cols = [F.wcols[0], F.setting("visibility", "private", F.wcols[1]), elevation, F.hrPrivate[2]]
        let t = F.workout(nil, "3kwp", cols)
        let locks = FieldPrivacy.privateInputLocks(t, writable: false)
        #expect(locks == Self.locks("moving", "hr"))
        let open = R.unlockedDefs(columns(t), locks)
        #expect(keys(open) == ["distance", "elevation"])
        #expect(DatasetSchema.movingError(open, draft: ["moving": .text("5:75")], tracker: t) == "")
        let typed: RowDraft = ["distance": .text("10.2"), "moving": .text("52:10"), "hr": .text("151")]
        let whole = schema.draftToFields(columns(t), draft: typed, tracker: t).map { JSONValue.object($0.raw) }
        #expect(whole.count == 3 && R.withoutLocked(whole, locks) == [kv("distance", 10_200_000)])
        let joined = FieldPrivacy.joinPart(F.entryRow(t, "3kw1", [kv("distance", 10_200_000)]),
                                           F.partRow(t, "3kw1", [kv("moving", 3130), kv("hr", 148)]), tracker: t)
        let held = schema.rowToDraft(columns(t), entry: joined, tracker: t)
        #expect(held["moving"] == .text("52:10") && held["hr"] == .text("148"))
        #expect(R.heldDraft(held, from: DatasetSchema.blankDraft(columns(t)), locks)["moving"] == .text(""))
        #expect(FieldPrivacy.privateInputLocks(F.offRun, writable: false) == .empty)
    }
}
