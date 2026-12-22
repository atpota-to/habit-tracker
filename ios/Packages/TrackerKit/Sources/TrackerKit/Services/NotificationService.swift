// Services/NotificationService.swift (owner 03; docs/ios/port/03-services.md
// §2.8.11, §3.8; `src/services/notificationService.js`): what others did that
// concerns you, as the consumer derived it: rows of `trackerapp_notifications`,
// newest first. Which of them are read is kept on the device, not here.

import Foundation

public struct NotificationService: Sendable {
    private let db: AppViewClient?
    private let feed: FeedService

    public init(db: AppViewClient?, feed: FeedService) {
        self.db = db
        self.feed = feed
    }

    /// The latest `limit`, less those from anyone on either side of a block.
    /// `ok` is false, with nothing, when there is no AppView, or when the
    /// notifications or the blocks couldn't be read: a list that can't say
    /// whom to leave out isn't one, and the caller keeps what it shows.
    /// `blockedDids` and `localOutgoing` are `FeedService.loadBlockExclusion`'s.
    public func loadNotificationsResult(did: String?, limit: Int = 50, blockedDids: [String] = [], localOutgoing: Bool) async
        -> (ok: Bool, items: [JSONObject]) {
        guard let db, let did, !did.isEmpty else { return (false, []) }
        async let excluded = feed.blockExclusionRead(viewerDid: did, extra: blockedDids, localOutgoing: localOutgoing)
        async let read = db.execute(PostgRESTQuery("trackerapp_notifications").select().eq("recipient_did", did)
            .order("indexed_at", ascending: false).limit(limit))
        let (answer, (exclude, failure)) = await (read, excluded)
        guard answer.error == nil, failure == nil else { return (false, []) }
        return (true, answer.rows.filter { row in row["actor_did"]?.stringValue.map { !exclude.contains($0) } ?? true })
    }

    /// `loadNotificationsResult` as a plain list: `[]` for a read that failed.
    public func loadNotifications(did: String?, limit: Int = 50, blockedDids: [String] = [], localOutgoing: Bool) async
        -> [JSONObject] {
        await loadNotificationsResult(did: did, limit: limit, blockedDids: blockedDids, localOutgoing: localOutgoing).items
    }
}
