// 03-services.md §5.10: the feeds off the AppView, the blocks they are built
// on, a row's likes and replies, and the notifications. The rows beyond it come
// from driving `src/services/feedService.js` and `notificationService.js`
// through supabase-js 2.108.2 with a fake `fetch` (node 22).

import Foundation
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// An AppView, and Bluesky beside it, that answer by table or method. Whatever
/// isn't given has no rows and no profiles. The blocks answer each side of them
/// with its own rows.
private struct Social {
    let net: MockTransport
    let feed: FeedService
    let notes: NotificationService
    let cache = UserLevelCache()
    let heard = HeardErrors()

    init(_ answers: [String: MockTransport.Answer] = [:], dark: Bool = false) throws {
        net = MockTransport { request in
            let name = request.url.lastPathComponent
            let none: MockTransport.Answer = name.hasPrefix("trackerapp_") ? .json([]) : .json(["profiles": []])
            let answer = try (answers[name] ?? none).get()
            guard name == blocks, answer.ok, let rows = try answer.json().foreign.arrayValue else { return answer }
            let params = (URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") }
            let some = try PreviewPostgREST.run(rows.compactMap(\.objectValue), params).rows
            return try MockTransport.Answer.json(.array(some.map(JSONValue.object))).get()
        }
        let db = dark ? nil : try AppViewClientTests.client(net)
        feed = FeedService(db: db, bsky: BskyService(appView: PublicAppView(hosts: HostSettings(kv: MemoryKeyValueStore()), transport: net)),
                           levels: LevelingService(db: db), levelCache: cache)
        notes = NotificationService(db: db, feed: feed)
    }

    /// What was asked for, in order.
    var asked: [String] { net.requests.map(\.url.lastPathComponent) }

    /// The query of the first request to `table`.
    func query(_ table: String) -> String? { queries(table).first }

    func queries(_ table: String) -> [String] {
        net.urls.filter { $0.contains("/\(table)?") }.map { String($0.split(separator: "?", maxSplits: 1)[1]) }
    }
}

private let entries = "trackerapp_feed_entries", trackers = "trackerapp_tracker_records", follows = "trackerapp_follow_edges"
private let likes = "trackerapp_like_records", comments = "trackerapp_comment_records", blocks = "trackerapp_block_edges"
private let discovery = "trackerapp_tracker_discovery", notifications = "trackerapp_notifications"
/// What a profile reads since sql/038 (web D-65): asked first, the feeds'
/// views where an index has none (`ModeratedViewsTests`).
private let profileEntries = "trackerapp_profile_entries", profileTrackers = "trackerapp_profile_trackers"

private let viewer = "did:plc:viewer", a = "did:plc:a", b = "did:plc:b", e = "did:plc:e"
/// The viewer blocked A; B blocked the viewer.
private let blockRows = MockTransport.Answer.json([["did": .string(viewer), "subject_did": .string(a)], ["did": .string(b), "subject_did": .string(viewer)]])
/// Who blocked the viewer, and whom they blocked.
private let blockedByQuery = "select=did&subject_did=eq.did%3Aplc%3Aviewer&order=did.asc&offset=0&limit=1000"
private let blockingQuery = "select=subject_did&did=eq.did%3Aplc%3Aviewer&order=subject_did.asc&offset=0&limit=1000"
private let publicRows = "visibility=eq.public&or=%28backfill.is.null%2Cbackfill.eq.false%29"

/// A plain entry row.
private func entry(_ id: String, by did: String = a, tracker: String = "T", _ more: JSONObject = [:]) -> JSONValue {
    .object(["uri": .string(id), "did": .string(did), "handle": "h.test", "tracker_uri": .string(tracker), "tracker_kind": "number",
             "entry_date": "2026-10-18", "value": 1, "created_at": "2026-10-18T08:00:00+00:00",
             "indexed_at": "2026-10-18T08:00:01+00:00", "record": [:]].merging(more) { _, new in new })
}

// MARK: - Blocks and follows

struct FeedServiceTests {
    @Test func blockEdges() async throws {
        let social = try Social([blocks: blockRows])
        #expect(await social.feed.loadBlockEdges(viewerDid: viewer, onError: social.heard.handler) == BlockEdges(outgoing: [a], incoming: [b]))
        #expect(social.net.requests.allSatisfy { $0.method == .GET })
        #expect(social.queries(blocks).sorted() == [blockedByQuery, blockingQuery])
        #expect(social.heard.count == 0)
        for nobody in [nil, ""] { #expect(await social.feed.loadBlockEdges(viewerDid: nobody) == BlockEdges()) }
        #expect(social.net.requests.count == 2)

        let failing = try Social([blocks: .status(500)])
        #expect(await failing.feed.loadBlockEdges(viewerDid: viewer, onError: failing.heard.handler) == BlockEdges())
        #expect(failing.heard.count == 1)
    }

    /// A row naming the viewer twice is a block of theirs; one naming nobody, or
    /// somebody else, is none.
    @Test func oddBlockRows() async throws {
        let social = try Social([blocks: .json([
            ["did": .string(viewer), "subject_did": .string(viewer)], ["did": .string(viewer), "subject_did": .null],
            ["did": .null, "subject_did": .string(viewer)], ["did": .string(a), "subject_did": .string(b)],
        ])])
        #expect(await social.feed.loadBlockEdges(viewerDid: viewer) == BlockEdges(outgoing: [viewer]))
    }

    /// A DID holding a comma is quoted, so it stays one value (00 C-49).
    @Test func aDidWithACommaInIt() async throws {
        let social = try Social()
        _ = await social.feed.loadBlockEdges(viewerDid: "did:web:x,y")
        #expect(social.queries(blocks).allSatisfy { $0.contains("did=eq.did%3Aweb%3Ax%2Cy&") })
        _ = await social.feed.loadGlobalFeed(viewerDid: nil, blockedDids: ["did:web:x,y", b])
        #expect(social.query(entries)?.contains("&did=not.in.%28%22did%3Aweb%3Ax%2Cy%22%2Cdid%3Aplc%3Ab%29&") == true)
    }

    @Test func whomToLeaveOut() async throws {
        let social = try Social([blocks: blockRows])
        #expect(await social.feed.loadBlockExclusion(viewerDid: viewer, extra: [e, ""], onError: social.heard.handler) == [e, a, b])
        // The store speaks for your own, so only who blocked you is asked.
        #expect(await social.feed.loadBlockExclusion(viewerDid: viewer, extra: [e], localOutgoing: true) == [e, b])
        #expect(social.queries(blocks).count == 3 && social.queries(blocks).last == blockedByQuery)
        #expect(await social.feed.loadBlockExclusion(viewerDid: nil, extra: [e]) == [e])
        #expect(social.net.requests.count == 3 && social.heard.count == 0)

        let dark = try Social(dark: true)
        #expect(await dark.feed.loadBlockExclusion(viewerDid: viewer, extra: [e], onError: dark.heard.handler) == [e])
        #expect(dark.net.requests.isEmpty && dark.heard.count == 0)

        let failing = try Social([blocks: .status(500)])
        #expect(await failing.feed.loadBlockExclusion(viewerDid: viewer, extra: [e], onError: failing.heard.handler) == [e])
        #expect(failing.heard.count == 1)
    }

    /// Every other read answers with no rows; only the blocks can't be read.
    @Test(arguments: [(MockTransport.Answer.status(500), 1), (.offline, 4)])
    func blocksFailClosed(_ answer: MockTransport.Answer, _ sends: Int) async throws {
        func failing() throws -> Social { try Social([blocks: answer, entries: .json([entry("e1")])]) }
        let blockReads = Array(repeating: blocks, count: 2 * sends)

        let global = try failing()
        #expect(await global.feed.loadGlobalFeed(viewerDid: viewer, onError: global.heard.handler) == [])
        #expect(global.heard.count == 1 && global.asked == blockReads)

        let following = try failing()
        let read = await following.feed.loadFollowingFeed(did: viewer, followees: [a, a, ""], onError: following.heard.handler)
        #expect(read.items == [] && read.followingCount == 2)
        #expect(following.heard.count == 1 && following.asked == blockReads)

        let user = try failing()
        #expect(await user.feed.loadUserFeed(did: a, viewerDid: viewer, onError: user.heard.handler) == [])
        #expect(user.heard.count == 1 && user.asked == blockReads)

        let thread = try failing()
        #expect(await thread.feed.loadEngagement(subjectUri: "e1", viewerDid: viewer, onError: thread.heard.handler) == EngagementCounts())
        #expect(thread.heard.count == 1 && thread.asked.sorted() == (blockReads + [comments, likes]).sorted())

        let notes = try Social([blocks: answer, notifications: .json([["actor_did": .string(e)]])])
        let result = await notes.notes.loadNotificationsResult(did: viewer, localOutgoing: true)
        #expect(!result.ok && result.items.isEmpty)
        #expect(await notes.notes.loadNotifications(did: viewer, localOutgoing: true) == [])
    }

    @Test func aRelationship() async throws {
        let net = MockTransport { request in
            let mine = request.url.absoluteString.contains("&did=eq.did%3Aplc%3Aviewer")
            return HTTPResponse(status: 200, headers: ["Content-Range": mine ? "*/1" : "*/0"])
        }
        let db = try AppViewClientTests.client(net)
        let feed = FeedService(db: db, bsky: BskyService(appView: PublicAppView(hosts: HostSettings(kv: MemoryKeyValueStore()), transport: net)),
                               levels: LevelingService(db: db), levelCache: UserLevelCache())
        #expect(await feed.loadRelationship(viewerDid: viewer, ownerDid: "did:plc:o")
            == Relationship(viewerFollowsOwner: true, ownerFollowsViewer: false))
        #expect(net.requests.allSatisfy { $0.method == .HEAD && $0.headers["Prefer"] == "count=exact" })
        #expect(Set(net.urls) == ["https://db.example/rest/v1/\(follows)?select=*&did=eq.did%3Aplc%3Aviewer&subject_did=eq.did%3Aplc%3Ao",
                                  "https://db.example/rest/v1/\(follows)?select=*&did=eq.did%3Aplc%3Ao&subject_did=eq.did%3Aplc%3Aviewer"])
    }

    @Test func aRelationshipWithNobodyToAskAbout() async throws {
        let social = try Social()
        for (one, other) in [(viewer, viewer), (nil, a), (a, nil), ("", a), (a, "")] as [(String?, String?)] {
            #expect(await social.feed.loadRelationship(viewerDid: one, ownerDid: other) == Relationship())
        }
        #expect(social.net.requests.isEmpty)
        #expect(await (try Social(dark: true)).feed.loadRelationship(viewerDid: viewer, ownerDid: a) == Relationship())
    }

    /// supabase-js hands back a request that never got through as an answer with
    /// no count, so either kind of failure reads as no follow.
    @Test(arguments: [MockTransport.Answer.status(500), .offline])
    func aRelationshipThatCouldNotBeRead(_ answer: MockTransport.Answer) async throws {
        let failing = try Social([follows: answer])
        #expect(await failing.feed.loadRelationship(viewerDid: viewer, ownerDid: a, onError: failing.heard.handler)
            == Relationship(viewerFollowsOwner: false, ownerFollowsViewer: false))
        // Heard, so that nobody keeps it.
        #expect(failing.heard.count == 1)
    }

    @Test func aProfilesFollows() async throws {
        let rows: JSONValue = [["did": .string(a), "subject_did": .string(b)], ["did": .string(a), "subject_did": .string(b)], ["did": .null], ["did": .string(e), "subject_did": .string(e)]]
        let social = try Social([follows: .json(rows)])
        #expect(await social.feed.loadFollowingDids(a, onError: social.heard.handler) == [b, e])
        #expect(await social.feed.loadFollowerDids(a, onError: social.heard.handler) == [a, e])
        #expect(social.net.urls.map { $0.split(separator: "?")[1] } == [
            "select=subject_did&did=eq.did%3Aplc%3Aa&order=indexed_at.desc", "select=did&subject_did=eq.did%3Aplc%3Aa&order=indexed_at.desc&limit=200",
        ])
        #expect(social.heard.count == 0)
    }

    @Test func profileReadsThatFailed() async throws {
        let social = try Social([follows: .status(500), profileTrackers: .status(500)])
        let counts = await social.feed.loadFollowCounts(a, onError: social.heard.handler)
        #expect(counts == (0, 0) && social.heard.count == 1)
        #expect(social.net.requests.count == 2 && social.net.requests.allSatisfy { $0.method == .HEAD })
        #expect(await social.feed.loadFollowingDids(a, onError: social.heard.handler) == [])
        #expect(social.heard.count == 2)
        #expect(await social.feed.loadFollowerDids(a, onError: social.heard.handler) == [])
        #expect(social.heard.count == 3)
        #expect(await social.feed.loadPublicTrackers(a, onError: social.heard.handler) == [])
        #expect(social.heard.count == 4)
        // The feed's own read of whom you follow says nothing when it fails.
        let feed = await social.feed.loadFollowingFeed(did: viewer, followees: [], onError: social.heard.handler)
        #expect(feed.items == [] && feed.followingCount == 0)
        #expect(social.heard.count == 4)
    }

    @Test func followCounts() async throws {
        let social = try Social([follows: .status(200, headers: ["Content-Range": "*/3"])])
        #expect(await social.feed.loadFollowCounts(a, onError: social.heard.handler) == (3, 3))
        #expect(social.heard.count == 0)
        #expect(Set(social.net.urls.map { $0.split(separator: "?")[1] })
            == ["select=*&subject_did=eq.did%3Aplc%3Aa", "select=*&did=eq.did%3Aplc%3Aa"])
    }

    @Test func aProfilesTrackers() async throws {
        let social = try Social([profileTrackers: .json([["uri": "at://x", "did": .string(a), "name": "Run", "save_count": 2, "record": ["name": "Run"]]])])
        #expect(await social.feed.loadPublicTrackers(a) == [DiscoveryRow(uri: "at://x", did: a, name: "Run", saveCount: 2, record: ["name": "Run"])])
        #expect(social.net.urls == [DiscoveryServiceTests.view.replacingOccurrences(of: discovery, with: profileTrackers)
            + "&did=eq.did%3Aplc%3Aa&order=created_at.desc&limit=30"])
    }

    @Test func supporters() async throws {
        let social = try Social(["trackerapp_supporters": .json([["did": .string(a)]])])
        #expect(await social.feed.loadSupporterSet([a, nil, "", b, a]) == [a])
        #expect(social.net.urls == ["https://db.example/rest/v1/trackerapp_supporters?select=did&status=eq.active"
                                    + "&did=in.%28did%3Aplc%3Aa%2Cdid%3Aplc%3Ab%29"])
        #expect(await social.feed.loadSupporterSet([nil, ""]) == [])
        #expect(social.net.requests.count == 1)
        #expect(await (try Social(["trackerapp_supporters": .status(500)])).feed.loadSupporterSet([a]) == [])
    }

    // MARK: The feeds' queries

    @Test func theGlobalFeedsQuery() async throws {
        let social = try Social([blocks: blockRows])
        #expect(await social.feed.loadGlobalFeed(viewerDid: viewer, before: "2026-10-18T19:20:00.123456+00:00", onError: social.heard.handler) == [])
        #expect(social.asked == [blocks, blocks, entries])
        #expect(social.query(entries) == "select=*&\(publicRows)&did=not.in.%28did%3Aplc%3Ab%2Cdid%3Aplc%3Aa%29&order=indexed_at.desc&limit=40"
            + "&indexed_at=lt.2026-10-18T19%3A20%3A00.123456%2B00%3A00")
        #expect(social.heard.count == 0)

        let signedOut = try Social()
        _ = await signedOut.feed.loadGlobalFeed(viewerDid: nil, limit: 5, before: "")
        #expect(signedOut.net.urls == ["https://db.example/rest/v1/\(entries)?select=*&\(publicRows)&order=indexed_at.desc&limit=5"])
    }

    @Test func theFollowingFeedsQuery() async throws {
        let social = try Social()
        let read = await social.feed.loadFollowingFeed(did: viewer, followees: [a, b, "", a, "x,y"], onError: social.heard.handler)
        #expect(read.items == [] && read.followingCount == 3 && social.heard.count == 0)
        #expect(social.query(entries) == "select=*&\(publicRows)&did=in.%28did%3Aplc%3Aa%2Cdid%3Aplc%3Ab%2C%22x%2Cy%22%29&order=indexed_at.desc&limit=40")
    }

    /// Without the store's list, whoever the AppView says you follow.
    @Test func aFollowingFeedWithoutAList() async throws {
        for followees in [nil, []] as [[String]?] {
            let social = try Social([follows: .json([["subject_did": .string(a)], ["subject_did": .string(b)], ["subject_did": .string(e)]]), blocks: blockRows])
            let read = await social.feed.loadFollowingFeed(did: viewer, followees: followees, localOutgoing: true, before: "2026-10-18")
            #expect(read.followingCount == 2)
            #expect(social.asked == [blocks, follows, entries])
            #expect(social.query(entries)?.contains("&did=in.%28did%3Aplc%3Aa%2Cdid%3Aplc%3Ae%29&order=indexed_at.desc&limit=40&indexed_at=lt.2026-10-18") == true)
        }
    }

    @Test func nobodyToFollow() async throws {
        let dark = await (try Social(dark: true)).feed.loadFollowingFeed(did: viewer, followees: ["a", "a", ""])
        #expect(dark.items == [] && dark.followingCount == 2)
        #expect(await (try Social(dark: true)).feed.loadFollowingFeed(did: viewer).followingCount == 0)

        let blocked = try Social([blocks: blockRows])
        let read = await blocked.feed.loadFollowingFeed(did: viewer, followees: [a, b], onError: blocked.heard.handler)
        #expect(read.items == [] && read.followingCount == 0 && blocked.heard.count == 0)
        #expect(blocked.asked == [blocks, blocks])
        // A list of nothing but blanks is still a list.
        let blank = try Social()
        #expect(await blank.feed.loadFollowingFeed(did: viewer, followees: [""]).followingCount == 0)
        #expect(blank.asked == [blocks, blocks])
    }

    @Test func oneAccountsFeed() async throws {
        let social = try Social()
        _ = await social.feed.loadUserFeed(did: a, viewerDid: nil, blockedDids: [e], before: "2026-10-18")
        #expect(social.net.urls == ["https://db.example/rest/v1/\(profileEntries)?select=*&did=eq.did%3Aplc%3Aa&\(publicRows)&order=indexed_at.desc&limit=30&indexed_at=lt.2026-10-18"])

        for (blockedBy, extra) in [(blockRows, []), (.json([]), [a, b])] as [(MockTransport.Answer, [String])] {
            for did in [a, b] {
                let hidden = try Social([blocks: blockedBy])
                #expect(await hidden.feed.loadUserFeed(did: did, viewerDid: viewer, blockedDids: extra, onError: hidden.heard.handler) == [])
                #expect(hidden.asked == [blocks, blocks] && hidden.heard.count == 0)
            }
        }
        let nobody = try Social()
        for did in [nil, ""] { #expect(await nobody.feed.loadUserFeed(did: did, viewerDid: viewer, onError: nobody.heard.handler) == []) }
        #expect(nobody.net.requests.isEmpty && nobody.heard.count == 0)
    }

    @Test func aPageThatCouldNotBeRead() async throws {
        let social = try Social([entries: .status(500), profileEntries: .status(500)])
        #expect(await social.feed.loadGlobalFeed(viewerDid: nil, onError: social.heard.handler) == [])
        #expect(await social.feed.loadUserFeed(did: a, viewerDid: nil, onError: social.heard.handler) == [])
        let read = await social.feed.loadFollowingFeed(did: nil, followees: [a, b], onError: social.heard.handler)
        #expect(read.items == [] && read.followingCount == 2)
        #expect(social.heard.count == 3 && social.asked == [entries, profileEntries, entries])
    }

    @Test func noAppView() async throws {
        let dark = try Social(dark: true), on = dark.heard.handler
        #expect(await dark.feed.loadGlobalFeed(viewerDid: viewer, onError: on) == [])
        #expect(await dark.feed.loadUserFeed(did: a, viewerDid: viewer, onError: on) == [])
        #expect(await dark.feed.loadEngagement(subjectUri: "e1", viewerDid: viewer, onError: on) == EngagementCounts())
        #expect(await dark.feed.loadFollowCounts(a, onError: on) == (0, 0))
        #expect(await dark.feed.loadFollowingDids(a, onError: on) == [])
        #expect(await dark.feed.loadFollowerDids(a, onError: on) == [])
        #expect(await dark.feed.loadPublicTrackers(a, onError: on) == [])
        #expect(await dark.feed.loadBlockEdges(viewerDid: viewer, onError: on) == BlockEdges())
        #expect(await dark.feed.loadSupporterSet([a]) == [])
        let notes = await dark.notes.loadNotificationsResult(did: viewer, localOutgoing: false)
        #expect(!notes.ok && notes.items.isEmpty)
        #expect(dark.net.requests.isEmpty && dark.heard.count == 0)
    }

    // MARK: Rows as items

    @Test func anItem() async throws {
        let u = "at://did:plc:m/app.ethogram.entry/1"
        let social = try Social([
            entries: .json([
                ["uri": .string(u), "did": "did:plc:m", "handle": "m.test", "tracker_uri": "T", "tracker_kind": .null, "entry_date": "2026-10-18",
                 "value": 5, "created_at": .null, "indexed_at": "2026-10-18T19:00:00+00:00", "record": ["images": [["alt": "a"]]]],
                // The query leaves a blocked account out; a row of theirs that came anyway is dropped here.
                entry("theirs", by: b),
            ]),
            trackers: .json([["uri": "T", "name": "Run", "kind": "number", "scale": 0, "unit": .null,
                              "record": ["scale": 1, "unit": "km", "color": "moss", "goal": ["type": "reach"]]]]),
            likes: .json([["subject": .string(u), "did": .string(viewer)], ["subject": .string(u), "did": .string(b)]]),
            comments: .json([["subject": .string(u), "did": "did:plc:s"]]),
        ])
        let items = await social.feed.loadGlobalFeed(viewerDid: viewer, blockedDids: [b])
        #expect(items == [FeedItem(
            id: u, uri: u, trackerUri: "T", actorDid: "did:plc:m", actorHandle: "m.test", actorName: "m.test", actorAvatar: "", actorXp: nil,
            actorFlair: "", actorSupporter: false, substrate: "number", inputMethod: nil, engagement: nil, name: "Run", color: "moss",
            unit: "km", scale: 1, goal: Goal(raw: ["type": "reach"]), date: "2026-10-18", createdAt: "2026-10-18T19:00:00+00:00",
            indexedAt: "2026-10-18T19:00:00+00:00", value: 5, fields: nil, images: [EntryImage(raw: ["alt": "a"])], likeCount: 1,
            likedByMe: true, commentCount: 1)])
        #expect(Set(social.asked) == [blocks, entries, trackers, likes, comments, "app.bsky.actor.getProfiles", "trackerapp_levels", "trackerapp_supporters"])
        // The blocks twice: yours, and who blocked you.
        #expect(social.asked.count == 9)
        #expect(social.query(trackers) == "select=uri%2Cname%2Cicon%2Ckind%2Cinput_method%2Cunit%2Cscale%2Ccolor%2Cfields%2Cengagement%2Crecord&uri=in.%28T%29")
        #expect(social.query(likes) == "select=subject%2Cdid&subject=in.%28at%3A%2F%2Fdid%3Aplc%3Am%2Fapp.ethogram.entry%2F1%29")
        #expect(social.query(comments) == "select=subject%2Cdid&visibility=eq.public&subject=in.%28at%3A%2F%2Fdid%3Aplc%3Am%2Fapp.ethogram.entry%2F1%29")
    }

    /// The columns first, then the record; the profile first, then the row.
    @Test func whatAnItemPrefers() async throws {
        let social = try Social([
            entries: .json([
                entry("e1", ["tracker_kind": "time", "title": "T", "note": "N", "choice": "Papers", "value": .null,
                             "started_at": "2026-10-18T07:00:00+00:00", "record": ["startedAt": "x", "endedAt": "2026-10-18T08:00:00Z"]]),
                entry("e2", by: e, ["handle": .null]), entry("e3", ["tracker_uri": .null]),
            ]),
            trackers: .json([["uri": "T", "name": "Read", "icon": "📚", "kind": "number", "input_method": "clock", "unit": "min", "scale": 2,
                              "color": "slate", "engagement": "followers", "fields": .null,
                              "record": ["unit": "h", "scale": 1, "color": "moss", "rating": ["max": 5]]]]),
            "app.bsky.actor.getProfiles": .json(["profiles": [["did": .string(a), "handle": "a.test", "displayName": "A", "avatar": "https://cdn/a.jpg"]]]),
            "trackerapp_levels": .json([["did": .string(a), "xp": 340, "equipped_badge": "starter"]]),
            "trackerapp_supporters": .json([["did": .string(a)]]),
        ])
        let items = await social.feed.loadGlobalFeed(viewerDid: nil)
        #expect(items.map(\.id) == ["e1", "e2", "e3"])
        #expect(items[0] == FeedItem(
            id: "e1", uri: "e1", trackerUri: "T", actorDid: a, actorHandle: "a.test", actorName: "A", actorAvatar: "https://cdn/a.jpg",
            actorXp: 340, actorFlair: "starter", actorSupporter: true, substrate: "time", inputMethod: "clock", engagement: "followers",
            name: "Read", icon: "📚", color: "slate", unit: "min", scale: 2, rating: RatingDef(raw: ["max": 5]), date: "2026-10-18",
            createdAt: "2026-10-18T08:00:00+00:00", startedAt: "2026-10-18T07:00:00+00:00", endedAt: "2026-10-18T08:00:00Z",
            indexedAt: "2026-10-18T08:00:01+00:00", value: nil, title: "T", note: "N", choice: "Papers", likeCount: 0, likedByMe: false,
            commentCount: 0))
        #expect(items[1].actorHandle == nil && items[1].actorName == nil && items[1].actorXp == nil && items[1].actorSupporter == false)
        #expect(items[2].name == "a tracker" && items[2].substrate == "number" && items[2].trackerUri == nil)
        // The levels read for the page answer the chips of its replies.
        #expect(await social.cache.cached(a) == .some(UserLevel(did: a, xp: 340, equippedBadge: "starter")))
        #expect(await social.cache.cached(e) == nil)
    }

    /// Whatever of the six can't be read is left out, and the page stands.
    @Test func aPageMissingItsParts() async throws {
        let down = MockTransport.Answer.status(500)
        let social = try Social([entries: .json([entry("e1", ["tracker_kind": .null])]), trackers: down, likes: down, comments: down,
                                 "trackerapp_levels": down, "trackerapp_supporters": down, "app.bsky.actor.getProfiles": down])
        let items = await social.feed.loadGlobalFeed(viewerDid: viewer, onError: social.heard.handler)
        #expect(items.count == 1 && social.heard.count == 0)
        let item = try #require(items.first)
        #expect(item.name == "a tracker" && item.substrate == "number" && item.actorName == "h.test")
        #expect(item.likeCount == 0 && item.commentCount == 0 && item.likedByMe == false && item.actorXp == nil)
        #expect(await social.cache.cached(a) == nil)
    }

    /// The trackers weren't read, so nothing says which columns are off their
    /// owner's profile: a card shows none, where the web shows them all.
    @Test func columnsWaitForTheirTracker() async throws {
        let row = entry("e", ["fields": [Self.field("cadence", 172)], "record": ["fields": [Self.field("cadence", 172)]]])
        for answer in [.status(500), .offline] as [MockTransport.Answer] {
            let social = try Social([entries: .json([row]), trackers: answer])
            let item = try #require(await social.feed.loadGlobalFeed(viewerDid: nil).first)
            #expect(item.fields == nil && item.name == "a tracker")
        }
    }

    // MARK: Phase 8

    static let line = #"_p~iF~ps|U_ulLnnqC_mqNvxq`@"#
    static let trimmed: JSONValue = ["polyline": .string(line), "trimmed": 500]

    static func field(_ key: String, _ value: Int) -> JSONValue { ["key": .string(key), "value": .int(value)] }

    /// The six records the vectors are read against.
    static let phase8: JSONValue = {
        let distance: JSONValue = ["key": "distance", "label": "Distance", "type": "number", "dimension": "distance", "unit": "m", "scale": 3]
        func row(_ uri: String, _ kind: String, _ record: JSONValue, _ more: JSONObject = [:]) -> JSONValue {
            .object(["uri": .string(uri), "name": .string(uri), "kind": .string(kind), "fields": .null, "record": record].merging(more) { _, new in new })
        }
        return [
            row("Running", "dataset", ["entryMode": "workout", "sport": "run", "routes": ["visibility": "public"], "fields": [
                distance, ["key": "moving", "label": "Moving time", "type": "duration", "unit": "s"],
                ["key": "hr", "label": "Average heart rate", "type": "number", "unit": "bpm", "visibility": "private"],
                ["key": "cadence", "label": "Cadence", "type": "number", "unit": "spm", "visibility": "unlisted"],
            ]]),
            row("Cycling", "dataset", ["entryMode": "workout", "sport": "ride", "routes": ["visibility": "private"], "fields": [distance]]),
            row("Walks", "dataset", ["entryMode": "workout", "fields": []]),
            row("Lifts", "dataset", ["entryMode": "generic", "routes": ["visibility": "public"],
                                     "fields": [["key": "w", "label": "Weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1]]]),
            row("Swim", "number", ["dimension": "distance", "unitOverride": "yd"], ["unit": "m", "scale": 3]),
            row("Posts", "number", ["dimension": "distance", "unitOverride": "km", "connection": ["collection": "app.bsky.feed.post", "metric": "count"]]),
        ]
    }()

    @Test(arguments: [
        ("Running", ["fields": [field("distance", 10_200_000), field("moving", 3130), field("hr", 152), field("cadence", 172), field("extra", 1)], "route": trimmed],
         ["fields": [field("distance", 10_200_000), field("moving", 3130), field("extra", 1)], "entryMode": "workout", "sport": "run", "route": .string(line)]),
        // Never trimmed: not one to draw.
        ("Running", ["fields": [field("distance", 5_000_000)], "route": ["polyline": .string(line)]],
         ["fields": [field("distance", 5_000_000)], "entryMode": "workout", "sport": "run"]),
        // Its owner keeps routes private now, or never turned them on.
        ("Cycling", ["fields": [field("distance", 40_000_000)], "route": trimmed],
         ["fields": [field("distance", 40_000_000)], "entryMode": "workout", "sport": "ride"]),
        ("Walks", ["fields": [], "route": trimmed], ["fields": [], "entryMode": "workout"]),
        ("Lifts", ["fields": [field("w", 600_000)], "route": trimmed], ["fields": [field("w", 600_000)]]),
        ("Swim", [:], ["dimension": "distance", "unitOverride": "yd"]),
        // Connected: it never measures, and says what it counts.
        ("Posts", [:], ["connection": ["collection": "app.bsky.feed.post", "metric": "count"]]),
        // No tracker row: nothing says what to drop, and nothing says the route is public.
        ("Gone", ["fields": [field("hr", 150)], "route": trimmed], ["fields": [field("hr", 150)]]),
    ] as [(String, JSONObject, JSONObject)])
    func whatAnItemMayShow(_ tracker: String, _ record: JSONObject, _ expected: JSONObject) async throws {
        let social = try Social([entries: .json([entry("e", by: "did:plc:m", tracker: tracker, ["record": .object(record)])]), trackers: .json(Self.phase8)])
        let item = try #require(await social.feed.loadGlobalFeed(viewerDid: "did:plc:me").first)
        let json = try #require(try TrackerJSON.decode(TrackerJSON.encoder.encode(item)).objectValue)
        #expect(json.filter { ["fields", "dimension", "unitOverride", "entryMode", "sport", "connection", "route"].contains($0.key) } == expected)
        #expect(item.name == (tracker == "Gone" ? "a tracker" : tracker))
        #expect(item.fieldSchema == nil)
    }

    /// The form as the AppView's own column has it comes before the record's.
    @Test func theColumnsTheRowNames() async throws {
        let form: JSONValue = [["key": "hr", "type": "number", "visibility": "private"], ["key": "km", "type": "number"]]
        let social = try Social([
            entries: .json([entry("e", ["fields": [Self.field("hr", 150), Self.field("km", 5)], "record": ["fields": [Self.field("km", 9)]]])]),
            trackers: .json([["uri": "T", "name": "Run", "kind": "dataset", "fields": form, "record": ["fields": []]]]),
        ])
        let item = try #require(await social.feed.loadGlobalFeed(viewerDid: nil).first)
        #expect(item.fields == [FieldValue(raw: ["key": "km", "value": 5])])
        #expect(item.fieldSchema?.map(\.key) == ["hr", "km"])
    }

    // MARK: Likes and replies

    @Test func likesAndReplies() async throws {
        let social = try Social([
            blocks: blockRows,
            likes: .json([["did": .string(viewer)], ["did": .string(a)], ["did": .string(e)], ["did": .string(b)]]),
            comments: .json([
                ["uri": "c1", "did": .string(e), "handle": "e.test", "text": "Nice", "created_at": .null, "indexed_at": "2026-10-18T08:00:01+00:00"],
                ["uri": "c2", "did": .string(b), "handle": "b.test", "text": "Hidden", "created_at": "x", "indexed_at": "y"],
                ["uri": "c3", "did": .string(viewer), "handle": .null, "text": "Thanks", "created_at": "2026-10-18T09:00:00+00:00", "indexed_at": "z"],
            ]),
        ])
        let read = await social.feed.loadEngagement(subjectUri: "at://did:plc:e/x/1", viewerDid: viewer, onError: social.heard.handler)
        #expect(read == EngagementCounts(likeCount: 2, likedByMe: true, comments: [
            ThreadComment(uri: "c1", did: e, handle: "e.test", text: "Nice", createdAt: "2026-10-18T08:00:01+00:00"),
            ThreadComment(uri: "c3", did: viewer, text: "Thanks", createdAt: "2026-10-18T09:00:00+00:00"),
        ]))
        #expect(social.heard.count == 0)
        #expect(social.query(likes) == "select=did&subject=eq.at%3A%2F%2Fdid%3Aplc%3Ae%2Fx%2F1")
        #expect(social.query(comments) == "select=uri%2Cdid%2Chandle%2Ctext%2Ccreated_at%2Cindexed_at&visibility=eq.public"
            + "&subject=eq.at%3A%2F%2Fdid%3Aplc%3Ae%2Fx%2F1&order=indexed_at.asc")
        // Signed out nobody's like is yours, and A, whom the viewer blocked, is back.
        let visitor = await social.feed.loadEngagement(subjectUri: "at://did:plc:e/x/1", viewerDid: nil)
        #expect(visitor.likeCount == 4 && !visitor.likedByMe && visitor.comments.count == 3)
    }

    @Test func aThreadThatCouldNotBeRead() async throws {
        func read(_ answers: [String: MockTransport.Answer]) async throws -> [String] {
            let social = try Social(answers)
            #expect(await social.feed.loadEngagement(subjectUri: "e1", viewerDid: viewer, onError: social.heard.handler) == EngagementCounts())
            return social.heard.all.compactMap { ($0 as? PostgRESTError)?.message }
        }
        func down(_ word: String) -> MockTransport.Answer { .json(["message": .string(word)], status: 500) }
        #expect(try await read([likes: down("likes")]) == ["likes"])
        #expect(try await read([comments: down("comments"), likes: .json([["did": .string(a)]])]) == ["comments"])
        // One of them is heard: the blocks', then the likes'.
        #expect(try await read([blocks: down("blocks"), likes: down("likes"), comments: down("comments")]) == ["blocks"])
        #expect(try await read([likes: down("likes"), comments: down("comments")]) == ["likes"])
        let social = try Social()
        for subject in [nil, ""] {
            #expect(await social.feed.loadEngagement(subjectUri: subject, viewerDid: viewer, onError: social.heard.handler) == EngagementCounts())
        }
        #expect(social.net.requests.isEmpty && social.heard.count == 0)
    }

    @Test func theRecordALikeNames() {
        #expect(FeedService.subjectCollection == "app.ethogram.entry")
    }
}

// MARK: - Notifications

struct NotificationServiceTests {
    private static let rows: [JSONObject] = [
        ["id": 1, "kind": "like", "actor_did": .string(a)], ["id": 2, "kind": "follow", "actor_did": .string(b)],
        ["id": 3, "kind": "comment", "actor_did": .string(e)], ["id": 4, "kind": "referral", "actor_did": .null],
    ]
    private static let answer = MockTransport.Answer.json(.array(rows.map(JSONValue.object)))

    @Test func lessThoseAcrossABlock() async throws {
        let social = try Social([notifications: Self.answer, blocks: blockRows])
        let read = await social.notes.loadNotificationsResult(did: viewer, localOutgoing: false)
        #expect(read.ok && read.items == [Self.rows[2], Self.rows[3]])
        #expect(social.query(notifications) == "select=*&recipient_did=eq.did%3Aplc%3Aviewer&order=indexed_at.desc&limit=50")
        #expect(social.queries(blocks).sorted() == [blockedByQuery, blockingQuery] && social.net.requests.count == 3)
        // The store has your blocks, and A is not among them any more.
        #expect(await social.notes.loadNotifications(did: viewer, limit: 9, blockedDids: [e], localOutgoing: true) == [Self.rows[0], Self.rows[3]])
        #expect(social.net.urls.contains { $0.hasSuffix("&limit=9") })
    }

    @Test func noneIsAnAnswer() async throws {
        let read = await (try Social()).notes.loadNotificationsResult(did: viewer, localOutgoing: true)
        #expect(read.ok && read.items.isEmpty)
    }

    @Test(arguments: [MockTransport.Answer.status(500), .offline, .text("<html>")])
    func aReadThatFailed(_ answer: MockTransport.Answer) async throws {
        let social = try Social([notifications: answer])
        let read = await social.notes.loadNotificationsResult(did: viewer, localOutgoing: true)
        #expect(!read.ok && read.items.isEmpty)
        #expect(await social.notes.loadNotifications(did: viewer, localOutgoing: true) == [])
    }

    @Test func nobodyToReadFor() async throws {
        let social = try Social([notifications: Self.answer])
        for did in [nil, ""] {
            let read = await social.notes.loadNotificationsResult(did: did, localOutgoing: true)
            #expect(!read.ok && read.items.isEmpty)
        }
        #expect(social.net.requests.isEmpty)
    }
}
