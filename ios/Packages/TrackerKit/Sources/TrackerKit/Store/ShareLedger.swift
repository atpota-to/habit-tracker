// Per-tracker auto-share bookkeeping (docs/ios/port/02-store.md §1.17, §2.22,
// §3.8; `src/state/shareStore.js`): how many new logs have gone toward a
// tracker's "post every N logs", whether its first post was previewed, which
// milestones have already been shared, and the posts that are due and haven't
// gone yet. On this device only and never a record: each device paces its own
// logs, and nothing public says you auto-post. Keyed by DID, so accounts never
// share a count.
//
// `tracker-share-<did>` holds the web's JSON: `{ counts: { uri: n }, posted:
// { uri: true }, milestones: { "uri::event": true }, waiting: { "uri::event":
// { uri, event, entry?, step?, day, post } } }`. Unreadable, it is empty.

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

    // MARK: Posts that are due

    /// A post that is due: held before it is sent, so one that fails for want
    /// of a connection goes at the next chance. The words aren't kept: they
    /// are written when it goes, from what is logged then.
    public struct Waiting: Sendable, Hashable {
        /// The tracker's.
        public var uri: String
        /// What it is of: a milestone's own key (`goal`, `streak-30`), or
        /// `log:` or `record:` and the entry or step.
        public var event: String
        /// The rkey of the entry it came with.
        public var entry: String?
        /// The id of the project's step it is about.
        public var step: String?
        /// The local day it became due.
        public var day: String
        /// The Bluesky record's rkey, the same however often it is tried, so
        /// it can never be there twice.
        public var post: String

        public init(uri: String, event: String, entry: String? = nil, step: String? = nil, day: String, post: String) {
            self.uri = uri
            self.event = event
            self.entry = entry
            self.step = step
            self.day = day
            self.post = post
        }

        init?(_ json: JSONValue) {
            func text(_ key: String) -> String? { json.objectValue?[key]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } }
            guard let uri = text("uri"), let event = text("event"), let post = text("post") else { return nil }
            self.init(uri: uri, event: event, entry: text("entry"), step: text("step"), day: text("day") ?? "", post: post)
        }

        var json: JSONValue {
            var out: JSONObject = ["uri": .string(uri), "event": .string(event), "day": .string(day), "post": .string(post)]
            if let entry { out["entry"] = .string(entry) }
            if let step { out["step"] = .string(step) }
            return .object(out)
        }

        /// Posted once, whatever is logged after it.
        var isMilestone: Bool { event.hasPrefix("goal") || event.hasPrefix("streak-") }
    }

    /// Holds a post until it has gone. One due already for the same thing
    /// keeps the key it was tried with.
    public func hold(_ share: Waiting, did: String) {
        guard !did.isEmpty, !share.uri.isEmpty else { return }
        update(did, "waiting") { waiting in
            let key = "\(share.uri)::\(share.event)"
            var share = share
            if let held = waiting[key].flatMap(Waiting.init) { share.post = held.post }
            waiting[key] = share.json
        }
    }

    /// The posts that are due, the first due first: their keys are in the
    /// order they were made.
    public func waiting(did: String) -> [Waiting] {
        (read(did)["waiting"]?.objectValue ?? [:]).values.compactMap(Waiting.init).sorted { $0.post < $1.post }
    }

    /// It has gone, or never will.
    public func drop(_ share: Waiting, did: String) {
        let key = "\(share.uri)::\(share.event)"
        guard read(did)["waiting"]?.objectValue?[key] != nil else { return }
        update(did, "waiting") { $0[key] = nil }
    }

    private func read(_ did: String) -> JSONObject {
        kv.string(forKey: Self.key(did: did)).flatMap { try? TrackerJSON.decode(Data($0.utf8)) }?.objectValue ?? [:]
    }

    /// Changes one of the ledger's maps and writes the whole ledger.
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
