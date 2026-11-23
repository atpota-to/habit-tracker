// The orders the web keeps its records in (01 §3.10, §4.14; 00 C-19):
// trackerService.js's `byEntryTime`, `byOccurrence` and `byNewest`.
//
// Each compares strings with `localeCompare`, so each goes through
// `jsLocaleCompare`: one answer on every platform, and the web's own for
// the dates, timestamps and record keys the app writes. The store re-sorts
// a list with these after every write, and a load sorts with them too, so
// a list sorted here is in the order a fresh load would give it.
//
// The JS comparators return a number and these a Bool, "a comes before b",
// which is what `stableSorted(by:)` takes. Two records that tie are in
// order neither way, and keep the order they came in.

/// JS `String(x || '')` of a key of a record's value: `""` for a key that
/// is missing or falsy (`null`, `0`, `false`, `""`), the string itself,
/// and `String(x)` for anything else.
private func sortText(_ value: JSONValue?) -> String {
    if case .string(let text)? = value { return text }
    return jsTruthy(value) ? jsString(value) : ""
}

/// trackerService.js#byEntryTime: an entry list's order. By `date`, the
/// local day, then by `createdAt` within a day, both ascending. An entry
/// with no date sorts first.
public func byEntryTime(_ a: EntryRef, _ b: EntryRef) -> Bool {
    let byDate = jsLocaleCompare(sortText(a.value["date"]), sortText(b.value["date"]))
    if byDate != 0 { return byDate < 0 }
    return jsLocaleCompare(sortText(a.value["createdAt"]), sortText(b.value["createdAt"])) < 0
}

/// trackerService.js#byOccurrence: the order of check-in occurrences. By
/// `date`, then `startedAt` (a morning's before an evening's), then the
/// record key, all ascending.
public func byOccurrence(_ a: OccurrenceRef, _ b: OccurrenceRef) -> Bool {
    let byDate = jsLocaleCompare(sortText(a.value["date"]), sortText(b.value["date"]))
    if byDate != 0 { return byDate < 0 }
    let byStart = jsLocaleCompare(sortText(a.value["startedAt"]), sortText(b.value["startedAt"]))
    if byStart != 0 { return byStart < 0 }
    return jsLocaleCompare(a.rkey, b.rkey) < 0
}

/// trackerService.js#byNewest: newest first, by `updatedAt`, or `createdAt`
/// for a record with none. The order of trackers, folders, challenges,
/// participations, follows, likes, blocks, boards and charts. A record
/// with neither sorts last.
public func byNewest(_ a: RepoRecord, _ b: RepoRecord) -> Bool {
    jsLocaleCompare(newestKey(b), newestKey(a)) < 0
}

/// JS `String(value.updatedAt || value.createdAt || '')`.
private func newestKey(_ record: RepoRecord) -> String {
    let updatedAt = record.value["updatedAt"]
    return sortText(jsTruthy(updatedAt) ? updatedAt : record.value["createdAt"])
}

public extension Array {
    /// JS `Array#sort(compare)`: sorted, with items that tie left in the
    /// order they came in. Every port of a JS sort goes through this one
    /// spelling (00 §6.4 pitfall 31).
    ///
    /// The standard library's sort is documented as stable ("The sorting
    /// algorithm is guaranteed to be stable", Swift 6.4), so this is that
    /// sort. Pass a strict order, true only when the first item belongs
    /// before the second: a comparator that is true for a tie (`<=`) gives
    /// no order to keep.
    func stableSorted(by areInIncreasingOrder: (Element, Element) throws -> Bool) rethrows -> [Element] {
        try sorted(by: areInIncreasingOrder)
    }
}
