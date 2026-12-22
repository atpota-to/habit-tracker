// Per-tracker auto-share bookkeeping (docs/ios/port/02-store.md §1.17, §2.22,
// §3.8; `src/state/shareStore.js`): how many new logs have gone toward a
// tracker's "post every N logs", whether its first post was previewed, and
// which milestones have already been shared. On this device only and never a
// record: each device paces its own logs, and nothing public says you
// auto-post. Keyed by DID, so accounts never share a count.
//
// `tracker-share-<did>` holds the web's JSON: `{ counts: { uri: n }, posted:
// { uri: true }, milestones: { "uri::event": true } }`. Unreadable, it is
// empty.

import Foundation

@MainActor public final class ShareLedger {
    private let kv: any KeyValueStore

    public init(kv: any KeyValueStore) {
        self.kv = kv
    }

    /// The key an account's ledger is kept under.
    public static func key(did: String) -> String { "tracker-share-\(did)" }

    /// Counts one more new log, and says whether it completes a window of
    /// `every` (its whole part, at least 1): time to post.
    public func bumpAndShouldShare(did: String, trackerUri: String, every: Double = 1) -> (count: Int, fire: Bool) {
        guard !did.isEmpty, !trackerUri.isEmpty else { return (0, false) }
        var count = 0
        update(did, "counts") { counts in
            count = (counts[trackerUri]?.intValue ?? 0) + 1
            counts[trackerUri] = .int(count)
        }
        let whole = every.rounded(.down)
        let step = whole.isNaN ? 1 : max(1, whole)
        return (count, Double(count).truncatingRemainder(dividingBy: step) == 0)
    }

    /// Has this tracker's first post been previewed?
    public func hasSharedBefore(did: String, trackerUri: String) -> Bool {
        jsTruthy(read(did)["posted"]?.objectValue?[trackerUri])
    }

    public func markSharedBefore(did: String, trackerUri: String) {
        guard !did.isEmpty, !trackerUri.isEmpty else { return }
        update(did, "posted") { $0[trackerUri] = true }
    }

    /// Has this milestone been shared? `event` is a stable key (`goal`,
    /// `streak-30`), so each is shared once, not on every log after it.
    public func hasFiredMilestone(did: String, trackerUri: String, event: String) -> Bool {
        jsTruthy(read(did)["milestones"]?.objectValue?["\(trackerUri)::\(event)"])
    }

    public func markMilestone(did: String, trackerUri: String, event: String) {
        guard !did.isEmpty, !trackerUri.isEmpty else { return }
        update(did, "milestones") { $0["\(trackerUri)::\(event)"] = true }
    }

    private func read(_ did: String) -> JSONObject {
        kv.string(forKey: Self.key(did: did)).flatMap { try? TrackerJSON.decode(Data($0.utf8)) }?.objectValue ?? [:]
    }

    /// Changes one of the ledger's three maps and writes the whole ledger.
    private func update(_ did: String, _ part: String, _ body: (inout JSONObject) -> Void) {
        var ledger = read(did)
        var map = ledger[part]?.objectValue ?? [:]
        body(&map)
        ledger[part] = .object(map)
        // The web's ledger always has these two.
        for key in ["counts", "posted"] where ledger[key]?.objectValue == nil { ledger[key] = .object([:]) }
        guard let data = try? TrackerJSON.encode(.object(ledger)) else { return }
        kv.setString(String(decoding: data, as: UTF8.self), forKey: Self.key(did: did))
    }
}
