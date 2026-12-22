// Services/FriendsService.swift (owner 03; docs/ios/port/03-services.md §2.8.6,
// §3.8; `src/services/friendsService.js`): the reads behind "You follow them on
// Bluesky": who you follow there, and which of them keep a public tracker here.
//
// Nothing here throws. `answered` says the host replied at all, so the card can
// stay hidden rather than say nobody you follow is here.

import Foundation

public struct FriendsService: Sendable {
    /// Accounts per AppView query (they go in its address).
    public static let inChunk = 50
    /// Rows asked for per account.
    private static let rowsEach = 8

    private let appView: PublicAppView
    private let db: AppViewClient?

    public init(appView: PublicAppView, db: AppViewClient?) {
        self.appView = appView
        self.db = db
    }

    /// The accounts `did` follows on Bluesky, the latest follow first, at most
    /// `max`, a page of up to 100 at a time. A page that fails ends the read
    /// with what had come.
    public func loadBskyFollows(did: String?, max: Int = 200) async -> (follows: [ActorSummary], answered: Bool) {
        guard let did, !did.isEmpty else { return ([], false) }
        var follows: [ActorSummary] = [], answered = false
        var cursor: String?, seen: Set<String> = []
        while follows.count < max {
            guard let answer = try? await appView.get("app.bsky.graph.getFollows", [
                ("actor", .string(did)), ("limit", .int(min(100, max - follows.count))), ("cursor", cursor.map(QueryValue.string)),
            ]), (200..<300).contains(answer.status), let json = answer.json else { break }
            answered = true
            guard let page = try? BskyService.list("follows", in: json) else { break }
            follows += page.compactMap(ActorSummary.init(actor:))
            // A cursor seen before would ask for the same pages forever.
            guard let next = SocialRows.text(json.objectValue, "cursor"), !page.isEmpty, seen.insert(next).inserted else { break }
            cursor = next
        }
        return (follows, answered)
    }

    /// Each account's public trackers, the oldest first, from the AppView's
    /// discovery view. Someone in it uses the app; someone with none isn't in
    /// it. A group that fails reads as nobody and the rest still count.
    public func loadPublicTrackerNames(_ dids: [String]) async
        -> (byDid: [String: [(name: String, createdAt: String?)]], answered: Bool) {
        var byDid: [String: [(name: String, createdAt: String?)]] = [:]
        guard let db else { return (byDid, false) }
        var answered = false
        for chunk in SocialRows.chunks(SocialRows.dids(dids), of: Self.inChunk) {
            let answer = await db.execute(PostgRESTQuery("trackerapp_tracker_discovery").select("did,name,created_at")
                .in("did", chunk).order("created_at").limit(chunk.count * Self.rowsEach))
            guard answer.error == nil, answer.data?.arrayValue != nil else { continue }
            answered = true
            for row in answer.rows {
                guard let did = SocialRows.text(row, "did"), let name = SocialRows.text(row, "name") else { continue }
                byDid[did, default: []].append((name, SocialRows.text(row, "created_at")))
            }
        }
        return (byDid, answered)
    }
}
