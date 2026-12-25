// Two devices' copies of one check-in occurrence (docs/ios/port/
// 04-utils-core.md §2.3, §3.11; vectors §5.5; `src/utils/checkinFlowMerge.js`;
// D-2). An occurrence's rkey is deterministic, so two devices write the same
// record. Before the store's drain puts one it reads the server's copy and
// writes `merge(local:server:base:)`, never a blind overwrite: a phone that
// opened tonight's check-in from a stale snapshot can't erase what another
// device answered, listed or finished.
//
// The values stay raw JSON objects, so `$type`, `updatedAt` and keys this
// build doesn't know keep this device's value. A list reads as its distinct
// non-empty strings; a time compares by the instant it names.

import Foundation

public enum OccurrenceMerge {
    /// The most trackers the lexicon has in `answered` or `skipped`.
    public static let maxTrackers = 64
    /// The most entries it has. The web stops these at 64 too, and a long
    /// day's last ones go (I-41 (a)).
    public static let maxEntries = 128

    private static let lists = ["answered", "skipped", "entries"]

    /// One value from this device's copy (`local`, about to be written), the
    /// server's (`server`) and the server copy this device last saw, which
    /// `local` was built from (`base`; nil when it never saw one, so all the
    /// server has counts as added there).
    ///
    /// - The lists are three-way set merges. A tracker left both answered and
    ///   skipped keeps this device's own choice, else the server's.
    /// - `startedAt` and `createdAt` are the earliest.
    /// - `finishedAt` is this device's, unless the server's changed since
    ///   `base`: then the earliest of the two, since when you checked in first
    ///   stands.
    /// - Every other key is this device's.
    ///
    /// `cal` reads a time with no offset as `Date.parse` does; every writer
    /// gives one.
    public static func merge(local: JSONObject?, server: JSONObject?, base: JSONObject?, cal: JSCalendar) -> JSONObject? {
        guard let server else { return local }
        guard let local else { return server }
        let base = base ?? [:]
        var out = local
        var merged: [String: [String]] = [:]
        for key in lists {
            merged[key] = threeWay(
                strings(local[key]), strings(server[key]), strings(base[key]), most: key == "entries" ? maxEntries : maxTrackers)
        }
        var answered = merged["answered"] ?? []
        var skipped = merged["skipped"] ?? []
        let entries = merged["entries"] ?? []

        let localAnswered = strings(local["answered"])
        let localSkipped = strings(local["skipped"])
        let serverAnswered = strings(server["answered"])
        for uri in answered where holds(skipped, uri) {
            let keepAnswer = holds(localAnswered, uri) || (!holds(localSkipped, uri) && holds(serverAnswered, uri))
            if keepAnswer {
                skipped.removeAll { JSText.utf8Equal($0, uri) }
            } else {
                answered.removeAll { JSText.utf8Equal($0, uri) }
            }
        }
        out["answered"] = answered.json
        out["skipped"] = skipped.json
        out["entries"] = entries.isEmpty ? nil : entries.json

        func earliest(_ key: String) -> JSONValue? {
            let ours = JSDate.parseMs(local[key]?.stringValue, cal: cal)
            let theirs = JSDate.parseMs(server[key]?.stringValue, cal: cal)
            guard let ours else { return theirs == nil ? nil : server[key] }
            guard let theirs else { return local[key] }
            return theirs < ours ? server[key] : local[key]
        }
        for key in ["startedAt", "createdAt"] {
            if let time = earliest(key) { out[key] = time }
        }
        if !sameText(server["finishedAt"], base["finishedAt"]) {
            out["finishedAt"] = earliest("finishedAt")
        } else if !jsTruthy(local["finishedAt"]) {
            out["finishedAt"] = nil
        }
        return out
    }

    /// Do two values say the same thing: the lists as sets, and the two times?
    public static func same(_ a: JSONObject?, _ b: JSONObject?) -> Bool {
        guard let a, let b else { return a == nil && b == nil }
        return lists.allSatisfy { key in
            let (x, y) = (strings(a[key]), strings(b[key]))
            return x.count == y.count && x.allSatisfy { holds(y, $0) }
        } && sameText(a["startedAt"], b["startedAt"]) && sameText(a["finishedAt"], b["finishedAt"])
    }

    /// This device's, less what the server removed since `base`, plus what it
    /// added since.
    private static func threeWay(_ local: [String], _ server: [String], _ base: [String], most: Int) -> [String] {
        var out = local.filter { !holds(base, $0) || holds(server, $0) }
        out += server.filter { !holds(base, $0) && !holds(out, $0) }
        return Array(out.prefix(most))
    }

    private static func strings(_ v: JSONValue?) -> [String] {
        CheckinModel.unique((v?.arrayValue ?? []).compactMap(\.stringValue))
    }

    private static func holds(_ list: [String], _ s: String) -> Bool {
        list.contains { JSText.utf8Equal($0, s) }
    }

    /// `(a || null) === (b || null)`. Two objects or lists are two values
    /// there, however alike: two reads of a mistyped time never agree, so the
    /// merge takes it for a change and clears it.
    private static func sameText(_ a: JSONValue?, _ b: JSONValue?) -> Bool {
        let x = jsTruthy(a) ? a : nil
        let y = jsTruthy(b) ? b : nil
        if x?.objectValue != nil || x?.arrayValue != nil { return false }
        if let x = x?.stringValue, let y = y?.stringValue { return JSText.utf8Equal(x, y) }
        return x == y
    }
}
