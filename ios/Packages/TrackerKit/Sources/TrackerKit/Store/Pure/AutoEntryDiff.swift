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

    /// What a read of another app's records that stopped at its limit can say.
    /// It proves nothing about the day it stopped in or the days before: what
    /// was counted there stays as it is, and no other day is taken away either.
    public struct Cut: Sendable, Hashable {
        /// The day it stopped in (`Connections.reachedDay`); nil when that
        /// can't be told, and then nothing is written.
        public var reached: String?
        /// For a count of first times (`distinct`), the day it counts from, ""
        /// for all of them; nil for any other. A value first seen before what
        /// was read looks new on the next day it comes up: up to the last day
        /// counted, the count made when the read still reached further is the
        /// right one, and a day can only come down.
        public var firstTimesFrom: String?
        /// The owner has just changed what is counted: every day read whole is
        /// counted again, and one with nothing left to count goes.
        public var isRecount: Bool

        public init(reached: String?, firstTimesFrom: String? = nil, isRecount: Bool = false) {
            self.reached = reached
            self.firstTimesFrom = firstTimesFrom
            self.isRecount = isRecount
        }

        func mayDelete(_ date: String) -> Bool {
            reached.map { isRecount && Analytics.precedes($0, date) } ?? false
        }
    }

    /// How much of the past the source was read for, which decides what may be
    /// changed and taken away.
    public enum Mode: Sendable, Hashable {
        /// From the day it was connected on: an earlier day is left alone.
        /// `cut`: the read stopped at its limit.
        case forward(connectedDay: String, cut: Cut? = nil)
        /// The whole collection, `cut` likewise. Days before the one it stopped
        /// in are still brought in, never changed. `from`: the day `derived`
        /// was worked out from, so that one counted before it stays.
        case history(cut: Cut? = nil, from: String? = nil)
        /// Health: only the days its data can vouch for. None: it only adds.
        case health(deletableDays: Set<String>)

        func mayDelete(_ date: String) -> Bool {
            switch self {
            case .forward(let connected, let cut): !Analytics.precedes(date, connected) && cut?.mayDelete(date) != false
            case .history(let cut, let from):
                from.map { Analytics.precedes(date, $0) } != true && cut?.mayDelete(date) != false
            case .health(let days): days.contains(date)
            }
        }

        /// Is a derived day left as it is, whatever it now comes to?
        ///
        /// - Parameter lastDay: the latest day counted already.
        func leaves(_ entry: Derived, over held: RepoRecord?, lastDay: String?) -> Bool {
            let cut: Cut?, bringsIn: Bool
            switch self {
            case .forward(_, let c): (cut, bringsIn) = (c, false)
            case .history(let c, _): (cut, bringsIn) = (c, true)
            case .health: return false
            }
            guard let cut else { return false }
            guard let reached = cut.reached, entry.date != reached else { return true }
            if Analytics.precedes(entry.date, reached) { return !bringsIn || held != nil }
            guard let from = cut.firstTimesFrom, let lastDay, !Analytics.precedes(entry.date, from),
                  Analytics.precedes(entry.date, lastDay) else { return false }
            return held.map { jsNumber(entry.fields["value"]) >= jsNumber($0.value["value"]) } ?? true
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
        let lastDay = auto.values.compactMap { $0.value["date"]?.stringValue }.max()
        let puts = wanted.values.filter { entry in
            if heldRkeys.contains(entry.rkey) || heldDays.contains(entry.date) { return false }
            if mode.leaves(entry, over: auto[entry.rkey], lastDay: lastDay) { return false }
            guard let previous = auto[entry.rkey]?.value else { return true }
            return (compareKeys ?? Array(entry.fields.keys)).contains { !same(previous[$0], entry.fields[$0], key: $0) }
        }
        let deletes = auto.values.compactMap { entry -> Op? in
            let date = entry.value["date"]?.stringValue ?? ""
            return wanted[entry.rkey] == nil && mode.mayDelete(date) ? .delete(rkey: entry.rkey, date: date) : nil
        }
        return ordered(deletes) + ordered(puts.map(Op.put))
    }

    /// The days a save of the source's records changed, `from` what they came to
    /// before it `to` what they come to now: only those whose counted entry
    /// still says what they came to before it. Any other has been counted from
    /// a newer read.
    public static func changed(from before: [SyntheticEntry], to after: [SyntheticEntry], counted: [RepoRecord]) -> Set<String> {
        let was = Dictionary(before.map { ($0.date, Double($0.value)) }) { $1 }, now = Dictionary(after.map { ($0.date, Double($0.value)) }) { $1 }
        let said = Dictionary(counted.filter { jsTruthy($0.value["auto"]) }.map { ($0.value["date"]?.stringValue ?? "", jsNumber($0.value["value"])) }) { $1 }
        return Set(was.keys).union(now.keys).filter { day in
            let before = was[day] ?? 0
            return before != now[day] ?? 0 && before == said[day] ?? 0
        }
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
