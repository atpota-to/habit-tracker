// A form row's locked inputs applied (docs/ios/port/
// 08-utils-privacy-areas.md §2.2, §3.3, vectors §5.2;
// `src/utils/rowLocks.js`): what the required check and a write skip while a
// private column can't be written (D-26). The locks themselves are
// `FieldPrivacy.privateInputLocks`. Every function gives its input back when
// nothing is locked, so a form with no locked column reads as it did.
//
// Keys compare by code unit, as the JS's `Set` does.

import Foundation

public enum RowLocks {
    /// `lockedKeys(locks)`: the keys locked with a reason, in order.
    public static func lockedKeys(_ locks: InputLocks?) -> [String] {
        (locks?.locks ?? []).filter { !$0.words.isEmpty }.map(\.key)
    }

    /// `unlockedDefs(defs, locks)`: a form's columns without its locked
    /// ones, so a required column that can't be written here never blocks a
    /// row.
    public static func unlockedDefs(_ defs: [FieldDef]?, _ locks: InputLocks?) -> [FieldDef] {
        let list = defs ?? []
        let locked = lockedSet(locks)
        return locked.isEmpty ? list : list.filter { !holds(locked, $0.raw["key"]) }
    }

    /// `withoutLocked(fields, locks)`: a row's `#fieldValue[]` without its
    /// locked columns' values.
    public static func withoutLocked(_ fields: [JSONValue]?, _ locks: InputLocks?) -> [JSONValue] {
        let list = fields ?? []
        let locked = lockedSet(locks)
        return locked.isEmpty ? list : without(list, locked)
    }

    /// `heldDraft(draft, from, locks, keys)`: a draft with each locked key
    /// set as `from` holds it (the row being edited, read whole, or a blank
    /// draft for a new row): a locked input always shows what is held. `keys`
    /// names more to refresh (ones that were locked a moment ago).
    public static func heldDraft(_ draft: RowDraft, from: RowDraft?, _ locks: InputLocks?,
                                 keys: [String] = []) -> RowDraft {
        guard let from else { return draft }
        var next = draft
        for key in lockedKeys(locks) + keys {
            if let held = from[key], !same(next[key], held) { next[key] = held }
        }
        return next
    }

    /// `d[k] === src[k]`: typed text by code unit, a yes or no by value.
    private static func same(_ a: RowDraftValue?, _ b: RowDraftValue) -> Bool {
        if case .text(let x)? = a, case .text(let y) = b { return JSText.utf8Equal(x, y) }
        return a == b
    }

    /// `seedWith(seed, row, keys)`: the row a form's measured cells were
    /// seeded from, with `keys`' values taken from `row` instead, so a cell
    /// that just unlocked keeps its exact stored value when it is left as it
    /// reads. `row` itself when there was no seed.
    public static func seedWith(_ seed: EntryRef?, row: EntryRef?, keys: [String]) -> EntryRef? {
        guard !keys.isEmpty else { return seed }
        guard var out = seed else { return row }
        let taken = Set(keys.map(CodeUnits.init))
        let own = out.value["fields"]?.arrayValue ?? []
        let theirs = row?.value["fields"]?.arrayValue ?? []
        out.value["fields"] = .array(without(own, taken) + theirs.filter { holds(taken, $0.objectValue?["key"]) })
        return out
    }

    /// `lockedOnce(rows, locks)`: rows logged together, the locked values
    /// kept only in the first row that holds any, so the store says once
    /// that they weren't saved.
    public static func lockedOnce(_ rows: [[JSONValue]], _ locks: InputLocks?) -> [[JSONValue]] {
        let locked = lockedSet(locks)
        guard !locked.isEmpty else { return rows }
        var told = false
        return rows.map { fields in
            guard fields.contains(where: { holds(locked, $0.objectValue?["key"]) }) else { return fields }
            guard told else {
                told = true
                return fields
            }
            return without(fields, locked)
        }
    }

    private static func lockedSet(_ locks: InputLocks?) -> Set<CodeUnits> {
        Set(lockedKeys(locks).map(CodeUnits.init))
    }

    /// `set.has(key)`: only a string is ever in it.
    private static func holds(_ set: Set<CodeUnits>, _ key: JSONValue?) -> Bool {
        guard case .string(let s)? = key else { return false }
        return set.contains(CodeUnits(s))
    }

    private static func without(_ fields: [JSONValue], _ keys: Set<CodeUnits>) -> [JSONValue] {
        fields.filter { !holds(keys, $0.objectValue?["key"]) }
    }
}
