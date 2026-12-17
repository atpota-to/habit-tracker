// The record comparators (docs/ios/port/01-model.md §3.10, §4.14):
// `trackerService.js`'s `byEntryTime`, `byOccurrence` and the private
// `byNewest`, over the one envelope (`RepoRecord`; 00 §5 removed
// `HasRecordValue`). Each compares as the JS does,
// `String(x || '').localeCompare(String(y || ''))`, through
// `jsLocaleCompare` (Util/Core/JSCollation.swift), and `Array#sort`'s
// stability is `stableSorted(by:)`.

import Foundation

/// JS `String(x || '')`: `""` for a falsy value, else `String(x)`.
private func sortKey(_ v: JSONValue?) -> String {
    jsTruthy(v) ? jsString(v) : ""
}

/// The first non-zero `jsLocaleCompare` of the key pairs, as the JS `||`
/// chain of `localeCompare`s.
private func compareKeys(_ pairs: [(String, String)]) -> Int {
    for (a, b) in pairs {
        let c = jsLocaleCompare(a, b)
        if c != 0 { return c }
    }
    return 0
}

/// Chronological entry order: the civil `date`, then `createdAt` within a
/// day (`""` when absent). A strict "a before b".
public func byEntryTime(_ a: EntryRef, _ b: EntryRef) -> Bool {
    compareKeys([
        (sortKey(a.value["date"]), sortKey(b.value["date"])),
        (sortKey(a.value["createdAt"]), sortKey(b.value["createdAt"])),
    ]) < 0
}

/// Chronological occurrence order: `date`, then `startedAt` (a morning
/// check-in before the evening one), then the rkey.
public func byOccurrence(_ a: OccurrenceRef, _ b: OccurrenceRef) -> Bool {
    compareKeys([
        (sortKey(a.value["date"]), sortKey(b.value["date"])),
        (sortKey(a.value["startedAt"]), sortKey(b.value["startedAt"])),
        (a.rkey, b.rkey),
    ]) < 0
}

/// Newest first: `updatedAt || createdAt || ''`, descending.
public func byNewest(_ a: RepoRecord, _ b: RepoRecord) -> Bool {
    func key(_ r: RepoRecord) -> String {
        if jsTruthy(r.value["updatedAt"]) { return jsString(r.value["updatedAt"]) }
        return sortKey(r.value["createdAt"])
    }
    return jsLocaleCompare(key(b), key(a)) < 0
}

public extension Array {
    /// `Array#sort`, which is stable: equal elements keep their input order.
    /// Sorts (index, element) pairs, so it holds whatever the standard
    /// library's sort guarantees; the comparator must be strict.
    func stableSorted(by areInIncreasingOrder: (Element, Element) throws -> Bool) rethrows -> [Element] {
        try enumerated()
            .sorted { lhs, rhs in
                if try areInIncreasingOrder(lhs.element, rhs.element) { return true }
                if try areInIncreasingOrder(rhs.element, lhs.element) { return false }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }
}
