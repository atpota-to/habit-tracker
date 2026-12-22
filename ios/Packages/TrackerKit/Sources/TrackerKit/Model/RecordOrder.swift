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

/// The first non-zero `jsLocaleCompare` of two records' keys, as the JS `||`
/// chain of `localeCompare`s.
private func compareKeys(_ a: [String], _ b: [String]) -> Int {
    for (x, y) in zip(a, b) {
        let c = jsLocaleCompare(x, y)
        if c != 0 { return c }
    }
    return 0
}

private func entryKeys(_ value: JSONObject) -> [String] {
    [sortKey(value["date"]), sortKey(value["createdAt"])]
}

private func occurrenceKeys(_ r: RepoRecord) -> [String] {
    [sortKey(r.value["date"]), sortKey(r.value["startedAt"]), r.rkey]
}

private func newestKeys(_ r: RepoRecord) -> [String] {
    [jsTruthy(r.value["updatedAt"]) ? jsString(r.value["updatedAt"]) : sortKey(r.value["createdAt"])]
}

/// Chronological entry order: the civil `date`, then `createdAt` within a
/// day (`""` when absent). A strict "a before b".
public func byEntryTime(_ a: EntryRef, _ b: EntryRef) -> Bool {
    compareKeys(entryKeys(a.value), entryKeys(b.value)) < 0
}

/// Chronological occurrence order: `date`, then `startedAt` (a morning
/// check-in before the evening one), then the rkey.
public func byOccurrence(_ a: OccurrenceRef, _ b: OccurrenceRef) -> Bool {
    compareKeys(occurrenceKeys(a), occurrenceKeys(b)) < 0
}

/// Newest first: `updatedAt || createdAt || ''`, descending.
public func byNewest(_ a: RepoRecord, _ b: RepoRecord) -> Bool {
    compareKeys(newestKeys(b), newestKeys(a)) < 0
}

/// The same orders for a whole read: each record's keys are looked up once,
/// not once a comparison.
extension [RepoRecord] {
    /// `stableSorted(by: byEntryTime)`.
    func inEntryOrder() -> [RepoRecord] { sorted(on: { entryKeys($0.value) }) { compareKeys($0, $1) < 0 } }
    /// `stableSorted(by: byOccurrence)`.
    func inOccurrenceOrder() -> [RepoRecord] { sorted(on: occurrenceKeys) { compareKeys($0, $1) < 0 } }
    /// `stableSorted(by: byNewest)`.
    func newestFirst() -> [RepoRecord] { sorted(on: newestKeys) { compareKeys($1, $0) < 0 } }
}

extension Array {
    /// A read's entries by the tracker each names, every list in entry-time
    /// order. `value` is an element's record; one that names no tracker is left out.
    func byTracker(_ value: (Element) -> JSONObject?) -> [String: [Element]] {
        var out: [String: [Element]] = [:]
        for entry in self {
            guard let tracker = value(entry)?["tracker"]?.stringValue, !tracker.isEmpty else { continue }
            out[tracker, default: []].append(entry)
        }
        return out.mapValues { list in list.sorted(on: { entryKeys(value($0) ?? [:]) }) { compareKeys($0, $1) < 0 } }
    }

    fileprivate func sorted(on keys: (Element) -> [String], by before: ([String], [String]) -> Bool) -> [Element] {
        let keyed = map { (element: $0, keys: keys($0)) }
        guard zip(keyed.dropFirst(), keyed).contains(where: { before($0.keys, $1.keys) }) else { return self }
        return keyed.stableSorted { before($0.keys, $1.keys) }.map(\.element)
    }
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
