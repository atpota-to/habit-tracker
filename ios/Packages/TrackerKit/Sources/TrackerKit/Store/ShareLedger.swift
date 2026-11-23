import Foundation

// state/shareStore.js (02 §1.17, §2.22, §3.8): the bookkeeping of auto-share
// to Bluesky, kept on this device and never in a record.
//
// For each account, one JSON text under `tracker-share-<did>`:
//
//     { counts: { <tracker uri>: n }, posted: { <tracker uri>: true }, milestones: { "<tracker uri>::<event>": true } }
//
// `counts` paces "post every N logs", `posted` says a tracker has had its
// first auto-post (that one opens a preview; later ones post silently), and
// `milestones` latches an event-triggered share so it fires once. It is
// device-local on purpose: each device paces its own logs, and nothing says
// "I auto-post this" on the firehose.
//
// Only this ledger writes the key, so a text it could not have written is
// read as empty where the JS would throw on it: a text that is not JSON (as
// in the JS), a value that is not an object, a `counts`, `posted` or
// `milestones` that is not an object. A count that is not a whole number
// is read as 0; the JS would add 1 to whatever is there. Keys of the text
// this ledger does not know are kept.

/// The auto-share counters and latches of each account on this device.
@MainActor public final class ShareLedger {
    private let kv: any KeyValueStore

    public init(kv: any KeyValueStore) {
        self.kv = kv
    }

    /// `tracker-share-<did>`.
    public nonisolated static func key(did: String) -> String {
        "tracker-share-\(did)"
    }

    /// `bumpAndShouldShare`: counts one more new log for a tracker and says
    /// whether it completes a window of `every` logs, which is when to
    /// post.
    ///
    /// `every` is read as `Math.max(1, Math.floor(every) || 1)`: 0, a
    /// fraction below 1, a negative number and NaN are every log, and 2.9
    /// is every second one. With no account or no tracker nothing is
    /// counted and the answer is `(0, false)`.
    public func bumpAndShouldShare(did: String, trackerUri: String, every: Double = 1) -> (count: Int, fire: Bool) {
        guard !did.isEmpty, !trackerUri.isEmpty else { return (0, false) }
        var data = read(did)
        var counts = Self.object(data["counts"])
        let before = counts[trackerUri]?.intValue ?? 0
        let (sum, overflowed) = before.addingReportingOverflow(1)
        let n = overflowed ? before : sum
        counts[trackerUri] = .int(n)
        data["counts"] = .object(counts)
        write(did, data)
        let floored = every.rounded(.down)
        let step = floored.isNaN || floored == 0 ? 1 : jsMathMax(1, floored)
        return (n, Double(n).truncatingRemainder(dividingBy: step) == 0)
    }

    /// `hasSharedBefore`: whether this tracker has had its first auto-post.
    public func hasSharedBefore(did: String, trackerUri: String) -> Bool {
        jsTruthy(Self.object(read(did)["posted"])[trackerUri])
    }

    /// `markSharedBefore`.
    public func markSharedBefore(did: String, trackerUri: String) {
        mark(did: did, trackerUri: trackerUri, in: "posted", key: trackerUri)
    }

    /// `hasFiredMilestone`: whether an event-triggered share has already
    /// fired for this milestone. `event` is a stable name (`goal`,
    /// `streak-30`).
    public func hasFiredMilestone(did: String, trackerUri: String, event: String) -> Bool {
        jsTruthy(Self.object(read(did)["milestones"])["\(trackerUri)::\(event)"])
    }

    /// `markMilestone`.
    public func markMilestone(did: String, trackerUri: String, event: String) {
        mark(did: did, trackerUri: trackerUri, in: "milestones", key: "\(trackerUri)::\(event)")
    }

    // MARK: Storage

    private func mark(did: String, trackerUri: String, in slice: String, key: String) {
        guard !did.isEmpty, !trackerUri.isEmpty else { return }
        var data = read(did)
        var marks = Self.object(data[slice])
        marks[key] = true
        data[slice] = .object(marks)
        write(did, data)
    }

    /// The account's text as an object: `{ counts: {}, posted: {} }` when
    /// there is none, or none that reads.
    private func read(_ did: String) -> JSONObject {
        guard let text = kv.string(forKey: Self.key(did: did)), !text.isEmpty,
              let stored = try? TrackerJSON.decode(Data(text.utf8)), case .object(let data) = stored
        else { return ["counts": [:], "posted": [:]] }
        return data
    }

    private func write(_ did: String, _ data: JSONObject) {
        guard let text = try? TrackerJSON.encode(.object(data)) else { return }
        kv.setString(String(decoding: text, as: UTF8.self), forKey: Self.key(did: did))
    }

    private static func object(_ value: JSONValue?) -> JSONObject {
        value?.objectValue ?? [:]
    }
}
