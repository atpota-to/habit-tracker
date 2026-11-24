// services/friendsService.js (03 §2.8.6, §3.8): the reads behind DD5's
// "You follow them on Bluesky" card. The people an account follows on
// Bluesky (the public Bluesky AppView, no sign-in), and which of them use
// this app: those with a public tracker in this app's AppView.
//
// Nothing here throws, as nothing in the JS does: no answer is an empty
// one, and `answered` says whether a host replied at all, so the card can
// stay hidden rather than claim nobody you follow is here.
//
// What a Swift value cannot hold, and so reads otherwise:
// - a follow whose `did` is truthy and not text is left out (the JS
//   lists it as it is); 2w's `ActorSummary(row:)` reads every follow.
// - a tracker row whose `did` is truthy and not text is left out (the JS
//   keys it under that value, which no caller asks for), and a truthy
//   `created_at` that is not text reads as nil (the JS hands it on).
// - DIDs are ASCII by the DID syntax, so `byDid`'s keys, which a Swift
//   dictionary compares by canonical equivalence, are the JS's.

import Foundation

/// One public tracker of someone's, as `loadPublicTrackerNames` lists it:
/// its name (`String(name)`) and when it was made (the AppView's
/// `created_at`, nil when it has none).
///
/// 03 §3.8 has a tuple here; a struct can be compared and kept (Build
/// corrections).
public struct PublicTrackerName: Sendable, Hashable, Codable {
    public var name: String
    public var createdAt: String?

    public init(name: String, createdAt: String? = nil) {
        self.name = name
        self.createdAt = createdAt
    }
}

public struct FriendsService: Sendable {
    /// `IN_CHUNK`: DIDs a query (they go in its address).
    public static let inChunk = 50
    /// `DISCOVERY`: the AppView's view of public, unarchived trackers.
    static let discoveryView = "trackerapp_tracker_discovery"
    /// `getFollows` answers at most 100 a page.
    static let followsPerPage = 100

    private let appView: PublicAppView
    private let db: AppViewClient?

    /// `db` nil is the dark AppView (`supabase === null`).
    public init(appView: PublicAppView, db: AppViewClient?) {
        self.appView = appView
        self.db = db
    }

    /// friendsService.js#loadBskyFollows: the accounts `did` follows on
    /// Bluesky, newest follow first, at most about `max`.
    ///
    /// Paged by `getFollows`' cursor, each page asking for
    /// `min(100, max - so far)`. It stops at `max`, at a page with no
    /// cursor or no follows, at an answer that is not 2xx, and at a
    /// request with no answer or an answer the JS cannot read, keeping
    /// what came before. `answered` is true once one page was read; no
    /// `did` is `([], false)` with no request. A follow with no `did` is
    /// left out.
    public func loadBskyFollows(did: String?, max: Int = 200) async -> (follows: [ActorSummary], answered: Bool) {
        guard let did, !did.isEmpty else { return ([], false) }
        var out: [ActorSummary] = []
        var cursor: JSONValue?
        var answered = false
        do {
            while out.count < max {
                let limit = min(Self.followsPerPage, max - out.count)
                // buildXrpcUrl writes a cursor as `String(cursor)`; the loop
                // only goes on with a truthy one, so it is never null here.
                let answer = try await appView.get("app.bsky.graph.getFollows", [
                    ("actor", .string(did)), ("limit", .int(limit)), ("cursor", cursor.map { .string(jsString($0)) }),
                ])
                guard let data = answer.json else { break }
                answered = true
                let page = try Self.followsPage(data.objectValue?["follows"])
                out.append(contentsOf: page.follows)
                cursor = data.objectValue?["cursor"]
                if !jsTruthy(cursor) || page.length == 0 { break }
            }
        } catch {
            // What came back so far stands.
        }
        return (out, answered)
    }

    /// `for (const p of data?.follows || [])`, and the page's
    /// `(data?.follows || []).length` that says whether to go on.
    ///
    /// A list gives its follows that have a `did` (a `null` among them is
    /// passed over: `p?.did`). Text is walked character by character, no
    /// follow in it, its length its UTF-16 count.
    ///
    /// - Throws: `URLError(.badServerResponse)` for anything else that is
    ///   truthy (an object, a number, `true`), which a `for…of` cannot walk.
    static func followsPage(_ follows: JSONValue?) throws -> (follows: [ActorSummary], length: Int) {
        guard jsTruthy(follows), let follows else { return ([], 0) }
        switch follows {
        case .array(let list):
            return (list.compactMap { $0.objectValue.flatMap(ActorSummary.init(row:)) }, list.count)
        case .string(let text):
            return ([], JSText.utf16Count(text))
        default:
            throw URLError(.badServerResponse)
        }
    }

    /// friendsService.js#loadPublicTrackerNames: the public trackers (name
    /// and when it was made) of each of `dids`, from the AppView's
    /// discovery view. Someone with one uses the app; a DID with none is
    /// not in `byDid`.
    ///
    /// Only texts starting `did:` are asked about, each once (by code
    /// unit, in the order they first come). No AppView, or none to ask
    /// about, is `([:], false)` with no request. Otherwise 50 DIDs a query,
    /// one after another (`select=did,name,created_at`, `did=in.(…)`,
    /// `order=created_at.asc`, `limit` 8 a DID). A query that fails, or
    /// answers no list, is passed over; `answered` is true once one
    /// answered. A row with no `did` or no `name` is left out; each name
    /// is added to its DID's list in the order the rows came.
    public func loadPublicTrackerNames(_ dids: [String]) async -> (byDid: [String: [PublicTrackerName]], answered: Bool) {
        var byDid: [String: [PublicTrackerName]] = [:]
        var seen = Set<[UInt8]>()
        let unique = dids.filter { did in
            let units = Array(did.utf8)
            return units.starts(with: "did:".utf8) && seen.insert(units).inserted
        }
        guard let db, !unique.isEmpty else { return (byDid, false) }
        var answered = false
        for start in stride(from: 0, to: unique.count, by: Self.inChunk) {
            let chunk = Array(unique[start..<min(start + Self.inChunk, unique.count)])
            let query = PostgRESTQuery(Self.discoveryView).select("did,name,created_at").in("did", chunk)
                .order("created_at", ascending: true).limit(chunk.count * 8)
            let response = await db.execute(query)
            guard response.error == nil, let rows = response.data?.arrayValue else { continue }
            answered = true
            for row in rows {
                // `if (!r?.did || !r.name) continue`
                guard let row = row.objectValue, jsTruthy(row["did"]), jsTruthy(row["name"]),
                      let did = row["did"]?.stringValue
                else { continue }
                let created = row["created_at"]
                byDid[did, default: []].append(PublicTrackerName(
                    name: jsString(row["name"]), createdAt: jsTruthy(created) ? created?.stringValue : nil))
            }
        }
        return (byDid, answered)
    }
}
