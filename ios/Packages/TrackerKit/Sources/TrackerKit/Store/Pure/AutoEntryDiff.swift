// The diff of trackerStore.js#syncConnectedTracker (02 §2.11, §5.20), made
// the one diff for connections and Apple Health (00 C-9; 20 §7.3;
// 25 §9.5 step 2).
//
// A tracker that logs itself keeps real entry records, marked `auto: true`
// (`backfill: true` too for a day before it was connected). A sync reads
// the source, derives what the entries should be, and queues only the
// difference: new and changed entries as puts, vanished ones as deletes.
// Only `auto` entries are ever put over or deleted, so a hand-logged entry
// is never touched, and on a substrate with one entry a day (`number`) a
// day with a hand-logged entry is left alone: it shares the day's
// deterministic key, so a put would overwrite it.
//
// What the store does around the diff (the reads, the checks that the
// tracker is still there, the outbox, the optimistic entry list) is the
// store's: connections in unit 3o, Health in unit 3p.

/// The puts and deletes that bring a tracker's `auto` entries to what its
/// source derives.
public enum AutoEntryDiff {
    /// One entry a source derives. 00 C-9 names the type and no spec gives
    /// its fields (02 Build corrections).
    public struct Derived: Sendable, Hashable {
        /// The entry's record key: `deterministicEntryRkey(trackerUri:date:)`
        /// for a day of a number tracker; `deterministicRkey` of the
        /// tracker, `hk` and the sample's id for a Health sample (00 C-8).
        public var rkey: String
        /// The local day the entry belongs to.
        public var date: String
        /// The keys of the entry record the source decides, as the record
        /// holds them: `value` for a connection's day (scaled), and for a
        /// Health session also `startedAt`, `endedAt` and `choice`. The
        /// store builds the rest of the record.
        public var fields: JSONObject

        public init(rkey: String, date: String, fields: JSONObject) {
            self.rkey = rkey
            self.date = date
            self.fields = fields
        }
    }

    /// One change to queue. 00 C-9 names the type and no spec gives its
    /// cases (02 Build corrections).
    public enum Op: Sendable, Hashable {
        /// Delete the `auto` entry with this key, of this day (nil for an
        /// entry with no date).
        case delete(rkey: String, date: String?)
        /// Put this entry, at `derived.rkey`.
        case put(Derived)

        /// The record key the op writes.
        public var rkey: String {
            switch self {
            case .delete(let rkey, _): rkey
            case .put(let derived): derived.rkey
            }
        }
    }

    /// Which `auto` entries a diff may delete. Every mode puts the same.
    public enum Mode: Sendable, Hashable {
        /// A connection's forward sync (`history: false`): an `auto` entry
        /// the source no longer derives is deleted, except one of a day
        /// before `connectedDay` (history from before it was connected,
        /// which a forward read does not see).
        case forward(connectedDay: String)
        /// A connection's history import: additive when the read stopped at
        /// the page cap (`capped`), since it may not have seen the oldest
        /// days; a read of the whole collection deletes every `auto` entry
        /// it no longer derives.
        case history(capped: Bool)
        /// Apple Health: an `auto` entry Health no longer derives is deleted
        /// only on a day of `deletableDays`, the days Health vouches for
        /// (20 §7.3; 25 §9.5 step 2).
        case health(deletableDays: Set<String>)
    }

    /// The keys a connection's diff compares: the day's value, as the JS
    /// compares `Number(prev.value.value)` with the derived value.
    public static let connectionCompareKeys = ["value"]

    /// The diff (00 C-9).
    ///
    /// - Parameters:
    ///   - derived: what the source derives. Two items of one key (below)
    ///     are one, the later winning.
    ///   - existing: the tracker's entries as the store holds them.
    ///   - mode: which `auto` entries may be deleted.
    ///   - compareKeys: the keys of `Derived.fields` an existing `auto`
    ///     entry must match for no put to be made: `connectionCompareKeys`
    ///     for a connection, the derived keys of the record for Health. A
    ///     key whose derived value is a number matches by JS `Number()`
    ///     (`3`, `3.0` and `"3"` are one; a missing value is NaN and matches
    ///     nothing); any other matches when the two are the same JSON, text
    ///     by code unit, a missing key matching only a missing key.
    ///   - dayKeyed: `Substrate.usesDayRkey`: whether the substrate keeps one
    ///     entry a day. Then a derived entry and an existing one are the same
    ///     entry when their `date` is (as the JS's maps by date), and a day
    ///     with an entry that is not `auto` is skipped; else they are the same
    ///     when their `rkey` is.
    ///
    /// An existing entry is `auto` when its `auto` is truthy. A derived
    /// entry is skipped when a hand-logged entry has its key, or its
    /// `rkey`: only `auto` entries are put over. It is put when no `auto`
    /// entry has its key, or the one that has differs on a compared key. An
    /// `auto` entry of a key nothing derives is deleted where `mode` allows,
    /// under its own `rkey`.
    ///
    /// The ops are the deletes, then the puts, each by date and then by
    /// rkey, by code unit (an entry with no date first).
    ///
    /// Two differences from the JS, both where the store's lists break
    /// their own rules. The JS deletes the deterministic key of a vanished
    /// day; this deletes the `auto` entry's own key, which is that key for
    /// every `auto` entry this app writes, and for an entry written under
    /// another key deletes it, where the JS's delete would miss it and
    /// repeat on every sync. And a `date` that is not a string is no date.
    public static func diff(derived: [Derived], existing: [EntryRef], mode: Mode, compareKeys: [String],
                            dayKeyed: Bool) -> [Op] {
        func key(rkey: String, date: String?) -> OutboxKey? {
            dayKeyed ? date.map(OutboxKey.init) : OutboxKey(rkey)
        }
        func dateOf(_ entry: EntryRef) -> String? {
            entry.value["date"]?.stringValue
        }

        var manualKeys = Set<OutboxKey?>()
        var manualRkeys = Set<OutboxKey>()
        var autoByKey: [OutboxKey?: EntryRef] = [:]
        for entry in existing {
            let entryKey = key(rkey: entry.rkey, date: dateOf(entry))
            if jsTruthy(entry.value["auto"]) {
                autoByKey[entryKey] = entry
            } else {
                manualKeys.insert(entryKey)
                manualRkeys.insert(OutboxKey(entry.rkey))
            }
        }
        var wanted: [OutboxKey?: Derived] = [:]
        for item in derived { wanted[key(rkey: item.rkey, date: item.date)] = item }

        var puts: [Derived] = []
        for (itemKey, item) in wanted {
            if manualKeys.contains(itemKey) || manualRkeys.contains(OutboxKey(item.rkey)) { continue }
            if let prev = autoByKey[itemKey], matches(prev, item, compareKeys) { continue }
            puts.append(item)
        }

        // The days Health vouches for, by code unit, as the rest of the diff
        // keys days: a Swift `Set<String>` would join two spellings of one
        // canonical string.
        let deletable: Set<OutboxKey> = if case .health(let days) = mode { Set(days.map(OutboxKey.init)) } else { [] }
        var deletes: [(rkey: String, date: String?)] = []
        for (entryKey, entry) in autoByKey where wanted[entryKey] == nil {
            let date = dateOf(entry)
            switch mode {
            case .forward(let connectedDay):
                // `date < connectedDate`, which is false for no date.
                if let date, jsTextAfter(connectedDay, date) { continue }
            case .history(let capped):
                if capped { continue }
            case .health:
                guard let date, deletable.contains(OutboxKey(date)) else { continue }
            }
            deletes.append((entry.rkey, date))
        }

        let deleteOps = deletes.sorted { precedes(($0.date, $0.rkey), ($1.date, $1.rkey)) }.map { Op.delete(rkey: $0.rkey, date: $0.date) }
        let putOps = puts.sorted { precedes(($0.date, $0.rkey), ($1.date, $1.rkey)) }.map(Op.put)
        return deleteOps + putOps
    }

    // MARK: Connections

    /// A connection's derived days (`Connections.deriveEntries`) as the
    /// diff takes them: each at `deterministicEntryRkey(trackerUri:date:)`,
    /// its scaled `value` the one field.
    public static func connectionDerived(_ entries: [SyntheticEntry], trackerUri: String) -> [Derived] {
        entries.map { Derived(rkey: deterministicEntryRkey(trackerUri: trackerUri, date: $0.date), date: $0.date, fields: ["value": .int($0.value)]) }
    }

    /// The entry record a connection's put writes (02 §2.9, "connected"):
    /// `{ $type, tracker, trackerKind: 'number', date, value, visibility,
    /// auto: true, createdAt: '<date>T12:00:00.000Z' }`, and `backfill:
    /// true` for a day before `connectedDay` (by code unit).
    ///
    /// `visibility` is the tracker's when it is truthy, else `unlisted`;
    /// `createdAt` is noon UTC of the day, so a timeline orders the entry by
    /// its day and not by when it was synced. Connections are number-only,
    /// so `trackerKind` is a constant.
    public static func connectionRecord(_ put: Derived, tracker: TrackerRef, connectedDay: String) -> JSONObject {
        let visibility = tracker.value["visibility"]
        var record: JSONObject = [
            "$type": .string(TrackerCollection.entry.nsid),
            "tracker": .string(tracker.uri),
            "trackerKind": .string(Substrate.number.rawValue),
            "date": .string(put.date),
            "value": put.fields["value"] ?? .null,
            "visibility": jsTruthy(visibility) ? (visibility ?? .null) : .string(TrackerVisibility.unlisted.rawValue),
            "auto": .bool(true),
            "createdAt": .string("\(put.date)T12:00:00.000Z"),
        ]
        if jsTextAfter(connectedDay, put.date) { record["backfill"] = .bool(true) }
        return record
    }

    // MARK: Comparing

    /// Whether an `auto` entry already holds what was derived.
    private static func matches(_ entry: EntryRef, _ item: Derived, _ keys: [String]) -> Bool {
        keys.allSatisfy { key in
            let want = item.fields[key]
            switch want {
            case .int?, .double?:
                // `Number(prev.value[key]) !== Number(value)`, negated: NaN matches nothing.
                return jsNumber(entry.value[key]) == jsNumber(want)
            default:
                return sameJSON(entry.value[key], want)
            }
        }
    }

    /// Two JSON values the same, text by code unit, a missing value only
    /// the same as a missing one.
    private static func sameJSON(_ a: JSONValue?, _ b: JSONValue?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case (.array(let x)?, .array(let y)?): x.count == y.count && zip(x, y).allSatisfy { sameJSON($0, $1) }
        case (.object(let x)?, .object(let y)?):
            x.count == y.count && x.allSatisfy { key, value in y[key].map { sameJSON(value, $0) } ?? false }
        default: jsStrictEquals(a, b)
        }
    }

    /// By date (none first), then by rkey, each by code unit.
    private static func precedes(_ a: (date: String?, rkey: String), _ b: (date: String?, rkey: String)) -> Bool {
        switch (a.date, b.date) {
        case (nil, .some): return true
        case (.some, nil): return false
        case let (x?, y?) where !JSText.utf8Equal(x, y): return x.utf16.lexicographicallyPrecedes(y.utf16)
        default: return a.rkey.utf16.lexicographicallyPrecedes(b.rkey.utf16)
        }
    }
}
