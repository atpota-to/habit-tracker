import Foundation

// utils/checkinFlowMerge.js (04 §2.3): merging two devices' copies of one
// check-in occurrence. The occurrence's key is deterministic (D-2), so two
// devices write the same record. The store's drain reads the PDS copy
// before it puts an occurrence and writes `merge(local:server:base:cal:)`
// instead of a blind overwrite, so a phone that opened tonight's check-in
// from a stale snapshot cannot erase what the desktop already answered,
// listed (D-19 `entries`) or finished.
//
// It works on the raw value, not a lens, so every key of this device's
// copy that is not merged survives: `updatedAt`, `$type`, and keys this
// app does not know.
//
// Narrower than the JS in one way: a timestamp is what `JSDate.parse`
// reads (01 §3.6), and a value that is not a string is no time, where V8
// reads a date in some numbers.

/// checkinFlowMerge.js.
public enum OccurrenceMerge {
    /// MAX_LIST: the lexicon caps each list at 64.
    public static let maxList = 64

    private static let lists = ["answered", "skipped", "entries"]

    /// One occurrence value from this device's copy (`local`, the record
    /// about to be written), the PDS copy (`server`) and `base`: the PDS
    /// copy this device last saw, which `local` was built from. nil for
    /// `base` means never seen, so everything on the PDS counts as added
    /// there.
    ///
    /// - `answered`, `skipped`, `entries`: three-way set merges. A tracker
    ///   that ends up both answered and skipped keeps this device's own
    ///   choice, else the PDS's.
    /// - `startedAt`, `createdAt`: the earliest.
    /// - `finishedAt`: this device's, unless the PDS changed it since
    ///   `base`; then the earliest of the two (when you checked in first
    ///   stands).
    /// - everything else: this device's (the same key, so the same
    ///   check-in, day and n).
    ///
    /// `local` itself when there is no PDS copy, and the PDS copy when
    /// there is no local one.
    ///
    /// `cal` is the zone a timestamp with no offset is read in, as
    /// `Date.parse` reads one (04 §3.11 first had no such parameter).
    public static func merge(local: JSONObject?, server: JSONObject?, base: JSONObject?, cal: JSCalendar) -> JSONObject? {
        guard let server else { return local }
        guard let local else { return server }
        let base = base ?? [:]
        var out = local

        var answered = threeWay(strings(local["answered"]), strings(server["answered"]), strings(base["answered"]))
        var skipped = threeWay(strings(local["skipped"]), strings(server["skipped"]), strings(base["skipped"]))
        let entries = threeWay(strings(local["entries"]), strings(server["entries"]), strings(base["entries"]))

        let localAnswered = strings(local["answered"])
        let localSkipped = strings(local["skipped"])
        let serverAnswered = strings(server["answered"])
        for uri in answered.filter({ CheckinText.contains(skipped, $0) }) {
            let keepAnswer = CheckinText.contains(localAnswered, uri)
                ? true
                : CheckinText.contains(localSkipped, uri) ? false : CheckinText.contains(serverAnswered, uri)
            if keepAnswer {
                skipped.removeAll { JSText.utf8Equal($0, uri) }
            } else {
                answered.removeAll { JSText.utf8Equal($0, uri) }
            }
        }

        out["answered"] = answered.json
        out["skipped"] = skipped.json
        out["entries"] = entries.isEmpty ? nil : entries.json

        if let started = earliest(local["startedAt"], server["startedAt"], cal), jsTruthy(started) { out["startedAt"] = started }
        if let created = earliest(local["createdAt"], server["createdAt"], cal), jsTruthy(created) { out["createdAt"] = created }

        let remoteFinishChanged = !jsStrictEquals(orNull(server["finishedAt"]), orNull(base["finishedAt"]))
        if remoteFinishChanged {
            if let finished = earliest(local["finishedAt"], server["finishedAt"], cal), jsTruthy(finished) {
                out["finishedAt"] = finished
            } else {
                out["finishedAt"] = nil
            }
        } else if !jsTruthy(local["finishedAt"]) {
            out["finishedAt"] = nil
        }
        return out
    }

    /// Do two occurrence values say the same thing: the three lists as
    /// sets, `startedAt` and `finishedAt`? With either missing, only two
    /// missing ones are the same.
    public static func same(_ a: JSONObject?, _ b: JSONObject?) -> Bool {
        guard let a, let b else { return a == nil && b == nil }
        for key in lists {
            let first = strings(a[key])
            let second = strings(b[key])
            // Each is a list of different strings, so the same count and
            // every one found is the same set.
            guard first.count == second.count, first.allSatisfy({ CheckinText.contains(second, $0) }) else { return false }
        }
        return jsStrictEquals(orNull(a["startedAt"]), orNull(b["startedAt"]))
            && jsStrictEquals(orNull(a["finishedAt"]), orNull(b["finishedAt"]))
    }

    // MARK: -

    /// checkinFlowMerge.js#strings: the strings of a list that are not
    /// empty, each once. `[]` for anything that is not a list.
    private static func strings(_ value: JSONValue?) -> [String] {
        CheckinText.uniqueStrings(value)
    }

    /// JS `x || null`: nil for a value that is falsy.
    private static func orNull(_ value: JSONValue?) -> JSONValue? {
        jsTruthy(value) ? value : nil
    }

    /// checkinFlowMerge.js#time: `Date.parse(s || '')`, nil where it is
    /// NaN.
    private static func time(_ value: JSONValue?, _ cal: JSCalendar) -> Double? {
        guard jsTruthy(value), let text = value?.stringValue else { return nil }
        return JSDate.parse(text, cal: cal).map(JSTime.ms)
    }

    /// checkinFlowMerge.js#earliest: the earlier of two timestamps, as the
    /// value that held it. One that is no time loses to one that is, a tie
    /// goes to the first (this device's), and nil when neither is a time.
    private static func earliest(_ a: JSONValue?, _ b: JSONValue?, _ cal: JSCalendar) -> JSONValue? {
        let timeA = time(a, cal)
        let timeB = time(b, cal)
        guard let timeA else { return timeB == nil ? nil : b }
        guard let timeB else { return a }
        return timeB < timeA ? b : a
    }

    /// checkinFlowMerge.js#threeWay: a three-way set merge. What this
    /// device has, less what the other side removed since `base`, plus what
    /// the other side added since `base`. At most `maxList`.
    private static func threeWay(_ local: [String], _ server: [String], _ base: [String]) -> [String] {
        let removed = base.filter { !CheckinText.contains(server, $0) }
        var out = local.filter { !CheckinText.contains(removed, $0) }
        for item in server where !CheckinText.contains(base, item) && !CheckinText.contains(out, item) {
            out.append(item)
        }
        return Array(out.prefix(maxList))
    }
}
