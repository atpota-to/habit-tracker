// What a derived count changes in the entries it keeps (docs/ios/port/
// 00-conventions.md C-9; 02-store.md §2.11, vectors §5.20; 20-healthkit.md
// §7.3; `src/state/trackerStore.js#syncConnectedTracker`): the one pure diff
// behind a tracker connected to another app's records, a Books or Films
// count, and one copied from Health.
//
// Only an `auto` entry is ever put over or deleted: what someone logged by
// hand is theirs, and where a tracker keeps one entry a day, its day is too.

import Foundation

public enum AutoEntryDiff {
    /// An entry the source says there should be.
    public struct Derived: Sendable, Hashable {
        /// Deterministic: the day's, or the sample's.
        public var rkey: String
        /// Its local day, `YYYY-MM-DD`.
        public var date: String
        /// The record's fields the source decides (`value`, a session's
        /// times, a row's `fields`).
        public var fields: JSONObject

        public init(rkey: String, date: String, fields: JSONObject) {
            self.rkey = rkey
            self.date = date
            self.fields = fields
        }

        /// A connected number's day (`Connections.deriveEntries`), under the
        /// rkey `trackerUri`'s entry of that day has.
        public init(_ entry: SyntheticEntry, of trackerUri: String) {
            self.init(rkey: deterministicEntryRkey(trackerUri: trackerUri, date: entry.date), date: entry.date,
                      fields: ["value": .int(entry.value)])
        }
    }

    public enum Op: Sendable, Hashable {
        case delete(rkey: String, date: String)
        case put(Derived)

        public var rkey: String {
            switch self {
            case .delete(let rkey, _): rkey
            case .put(let entry): entry.rkey
            }
        }

        public var date: String {
            switch self {
            case .delete(_, let date): date
            case .put(let entry): entry.date
            }
        }
    }

    /// How much of the past the source was read for, which decides what may be
    /// taken away.
    public enum Mode: Sendable, Hashable {
        /// From the day it was connected on: an earlier day is left alone.
        case forward(connectedDay: String)
        /// The whole collection. `capped`: the read stopped at its limit, so a
        /// day it didn't see proves nothing and nothing is deleted.
        case history(capped: Bool)
        /// Health: only the days its data can vouch for. None: it only adds.
        case health(deletableDays: Set<String>)

        func mayDelete(_ date: String) -> Bool {
            switch self {
            case .forward(let connected): !Analytics.precedes(date, connected)
            case .history(let capped): !capped
            case .health(let days): days.contains(date)
            }
        }
    }

    /// What to write so that `existing`'s auto entries say what `derived`
    /// does: the deletes, then the puts, each by date, then rkey.
    ///
    /// - Parameters:
    ///   - derived: every entry there should be; the last of two under one
    ///     rkey stands.
    ///   - existing: the tracker's entries, by hand and auto.
    ///   - compareKeys: the fields whose change makes a put; nil compares each
    ///     entry's own `fields`, as Health does.
    public static func diff(derived: [Derived], existing: [RepoRecord], mode: Mode,
                            compareKeys: [String]? = ["value"]) -> [Op] {
        let wanted = Dictionary(derived.map { ($0.rkey, $0) }, uniquingKeysWith: { _, last in last })
        var auto: [String: RepoRecord] = [:]
        var heldRkeys: Set<String> = []
        var heldDays: Set<String> = []
        for entry in existing {
            if jsTruthy(entry.value["auto"]) {
                auto[entry.rkey] = entry
                continue
            }
            heldRkeys.insert(entry.rkey)
            let kind = entry.value["trackerKind"]?.stringValue.flatMap(Substrate.init(rawValue:))
            if kind?.usesDayRkey ?? true, let day = entry.value["date"]?.stringValue { heldDays.insert(day) }
        }
        let puts = wanted.values.filter { entry in
            if heldRkeys.contains(entry.rkey) || heldDays.contains(entry.date) { return false }
            guard let previous = auto[entry.rkey]?.value else { return true }
            return (compareKeys ?? Array(entry.fields.keys)).contains { !same(previous[$0], entry.fields[$0], key: $0) }
        }
        let deletes = auto.values.compactMap { entry -> Op? in
            let date = entry.value["date"]?.stringValue ?? ""
            return wanted[entry.rkey] == nil && mode.mayDelete(date) ? .delete(rkey: entry.rkey, date: date) : nil
        }
        return ordered(deletes) + ordered(puts.map(Op.put))
    }

    /// `value` is compared as JS compares two numbers; anything else as JSON.
    private static func same(_ a: JSONValue?, _ b: JSONValue?, key: String) -> Bool {
        key == "value" && a != nil && b != nil ? jsNumber(a) == jsNumber(b) : a == b
    }

    private static func ordered(_ ops: [Op]) -> [Op] {
        ops.sorted { a, b in
            a.date != b.date ? Analytics.precedes(a.date, b.date) : Analytics.precedes(a.rkey, b.rkey)
        }
    }
}
