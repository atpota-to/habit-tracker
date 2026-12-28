// The reads behind counting your Bluesky follows and blocks here
// (docs/ios/port/27-bluesky-graph.md §2; `src/services/bskyGraphService.js`),
// and the edges the feeds read once others count theirs (the same;
// `scripts/check-bsky-graph.mjs`, the feeds).

import Foundation
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private let me = "did:plc:me", mira = "did:plc:mira", jo = "did:plc:jo", kim = "did:plc:kim", far = "did:plc:far", rude = "did:plc:rude"

@Suite struct BskyGraphServiceTests {
    /// A host with `pages` of one list: each answered at the cursor before it.
    private func service(_ pages: [MockTransport.Answer]) -> (BskyGraphService, MockTransport) {
        let net = MockTransport { request in
            let name = request.url.lastPathComponent
            if name.hasPrefix("did:") {
                return try MockTransport.Answer.json(["id": .string(name), "service": [["id": "#atproto_pds", "type": "AtprotoPersonalDataServer",
                                                                                         "serviceEndpoint": "https://pds.example"]]]).get()
            }
            return try pages[Int(SocialWorld.Net.query(request)["cursor"] ?? "0") ?? 0].get()
        }
        return (BskyGraphService(identity: IdentityResolver(hosts: HostSettings(kv: MemoryKeyValueStore()), transport: net), db: nil), net)
    }

    private func page(_ subjects: [JSONValue], next: String? = nil) -> MockTransport.Answer {
        var body: JSONObject = ["records": .array(subjects.map { ["uri": "at://x", "value": ["subject": $0]] })]
        body["cursor"] = next.map(JSONValue.string)
        return .json(.object(body))
    }

    @Test func everyPageOfAList() async throws {
        let (service, net) = service([page([.string(mira), .string(me), "nobody", 5], next: "1"), page([.string(jo), .string(mira)], next: "2"), page([])])
        #expect(try await service.readList(me, .follow) == [mira, jo], "each once, never yourself")
        let asked = net.requests.filter { $0.url.lastPathComponent == "com.atproto.repo.listRecords" }.map(SocialWorld.Net.query)
        #expect(asked.map { $0["cursor"] } == [nil, "1", "2"] && asked.allSatisfy { $0["collection"] == "app.bsky.graph.follow" && $0["repo"] == me })
        #expect(net.requests.allSatisfy { $0.bearer == nil }, "public records: nothing signed in reads them")
    }

    /// Part of a list is no list.
    @Test func aPageThatDidNotCome() async {
        for bad in [MockTransport.Answer.status(502), .offline, .json(["records": .null]), .json([:])] {
            let (service, _) = service([page([.string(mira)], next: "1"), bad])
            await #expect(throws: (any Error).self) { try await service.readList(me, .block) }
        }
    }

    @Test func aCursorThatGoesRound() async throws {
        let (service, net) = service([page([.string(mira)], next: "1"), page([.string(jo)], next: "1")])
        #expect(try await service.readList(me, .block) == [mira, jo])
        #expect(net.requests.count { $0.url.lastPathComponent == "com.atproto.repo.listRecords" } == 2)
    }

    // MARK: Who is here

    private func asking(_ net: MockTransport) throws -> BskyGraphService {
        BskyGraphService(identity: IdentityResolver(hosts: HostSettings(kv: MemoryKeyValueStore()), transport: net), db: try AppViewClientTests.client(net))
    }

    private static func asked(_ request: HTTPRequest) -> [String] {
        let body = request.body.flatMap { try? TrackerJSON.decode($0) }
        return body?.objectValue?["p_dids"]?.arrayValue?.compactMap(\.stringValue) ?? ["?"]
    }

    @Test func whoIsHere() async throws {
        let net = MockTransport(.json([.string(jo)]))
        #expect(await (try asking(net)).accountsHere([mira, jo, mira]) == [jo])
        let sent = try #require(net.requests.first)
        #expect(sent.method == .POST && sent.url.absoluteString == "https://db.example/rest/v1/rpc/trackerapp_accounts_here")
        #expect(sent.headers["Content-Profile"] == "trackerapp" && sent.headers["Accept-Profile"] == nil && sent.headers["Content-Type"] == "application/json")
        #expect(sent.headers["apikey"] == "anon" && Self.asked(sent) == [mira, jo])
    }

    @Test func aLongListInSeveralQuestions() async throws {
        let net = MockTransport { try MockTransport.Answer.json(.array([.string(Self.asked($0)[0])])).get() }
        let crowd = (0 ..< 2300).map { "did:plc:c\($0)" }
        #expect(await (try asking(net)).accountsHere(crowd) == ["did:plc:c0", "did:plc:c1000", "did:plc:c2000"])
        #expect(net.requests.map { Self.asked($0).count } == [1000, 1000, 300])
    }

    /// Nobody to ask about still asks, since the answer says whether to offer it.
    @Test func whenItCannotSay() async throws {
        let nobody = MockTransport(.json([]))
        #expect(await (try asking(nobody)).accountsHere([]) == [])
        #expect(nobody.requests.map(Self.asked) == [[]])
        for no in [MockTransport.Answer.json(["code": "PGRST202", "message": "no such function"], status: 404), .status(500), .offline, .json(.null)] {
            let net = MockTransport(no)
            #expect(await (try asking(net)).accountsHere([mira]) == nil)
            #expect(net.requests.count == 1, "a question put by POST is put once")
        }
        #expect(await BskyGraphService(identity: IdentityResolver(hosts: HostSettings(kv: MemoryKeyValueStore()), transport: MockTransport()), db: nil)
            .accountsHere([]) == nil)
    }
}

/// Follows and blocks from both sources (`trackerapp_*_edges`).
@Suite struct FeedEdgesTests {
    /// An AppView with these tables and no others: a read of one that isn't
    /// there says so, and a count of one can't.
    private func feed(_ tables: [String: [JSONObject]]) throws -> (FeedService, MockTransport) {
        let net = MockTransport { request in
            let name = request.url.lastPathComponent
            guard name.hasPrefix("trackerapp_") else { return try MockTransport.Answer.json(["profiles": []]).get() }
            guard let rows = tables[name] else {
                if request.method == .HEAD { return HTTPResponse(status: 404) }
                return try MockTransport.Answer.json(["code": "PGRST205", "message": "no table"], status: 404).get()
            }
            let params = (URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") }
            let read = try PreviewPostgREST.run(rows, params)
            let range = ["content-range": "\(read.rows.isEmpty ? "*" : "0-\(read.rows.count - 1)")/\(read.total)"]
            return try MockTransport.Answer.json(.array(read.rows.map(JSONValue.object)), headers: range).get()
        }
        let db = try AppViewClientTests.client(net), levels = LevelingService(db: db)
        let bsky = BskyService(appView: PublicAppView(hosts: HostSettings(kv: MemoryKeyValueStore()), transport: net))
        return (FeedService(db: db, bsky: bsky, levels: levels, levelCache: UserLevelCache()), net)
    }

    private static func pair(_ did: String, _ subject: String) -> JSONObject { ["did": .string(did), "subject_did": .string(subject)] }
    private static let rest: [String: [JSONObject]] = ["trackerapp_like_records": [], "trackerapp_comment_records": [], "trackerapp_supporters": [],
                                                       "trackerapp_tracker_records": [], "trackerapp_levels": []]
    private static let own = ["trackerapp_follow_records": [pair(me, kim)], "trackerapp_block_records": [pair(rude, me)]]

    @Test func bothSources() async throws {
        let (feed, _) = try feed(Self.own.merging([
            "trackerapp_follow_edges": [Self.pair(me, kim), Self.pair(mira, me)],
            "trackerapp_block_edges": [Self.pair(rude, me), Self.pair(jo, me), Self.pair(me, far)],
        ]) { $1 })
        #expect(await feed.loadBlockExclusion(viewerDid: me) == [jo, rude, far])
        #expect(await feed.loadBlockExclusion(viewerDid: me, extra: [kim], localOutgoing: true) == [jo, rude, kim], "your own as the device has them")
        #expect(await feed.loadRelationship(viewerDid: me, ownerDid: mira) == Relationship(viewerFollowsOwner: false, ownerFollowsViewer: true))
        #expect(await feed.loadFollowCounts(me) == (1, 1))
    }

    /// Before sql/032 there is no view: this app's own records, and the view
    /// isn't asked for again.
    @Test func thisAppsOwnBeforeTheViews() async throws {
        let (feed, net) = try feed(Self.own)
        #expect(await feed.loadBlockExclusion(viewerDid: me) == [rude])
        #expect(await feed.loadRelationship(viewerDid: me, ownerDid: kim) == Relationship(viewerFollowsOwner: true, ownerFollowsViewer: false),
                "a count alone says a view is missing with no word")
        func views() -> Int { net.requests.count { $0.url.lastPathComponent.hasSuffix("_edges") } }
        let before = views()
        _ = await feed.loadBlockExclusion(viewerDid: me)
        _ = await feed.loadRelationship(viewerDid: me, ownerDid: kim)
        _ = await feed.loadFollowerDids(me)
        #expect(before > 0 && views() == before)
    }

    /// An entry each, `c0` the oldest.
    private static let crowd = (0 ..< 400).map { "did:plc:c\($0)" }
    private static let entries: [JSONObject] = crowd.enumerated().map { i, did in
        ["did": .string(did), "uri": .string("at://\(did)/e/\(i)"), "visibility": "public", "record": [:],
         "indexed_at": .string("2026-12-01T\(i / 60 < 10 ? "0" : "")\(i / 60):\(i % 60 < 10 ? "0" : "")\(i % 60):00Z")]
    }

    private static func named(_ request: HTTPRequest) -> Int {
        let list = request.url.query(percentEncoded: false)?.split(separator: "&").first { $0.hasPrefix("did=in.") || $0.hasPrefix("did=not.in.") }
        return list?.split(separator: ",").count ?? 0
    }

    @Test func aLongListOfPeopleGoesInSeveralReads() async throws {
        let tables = Self.rest.merging(["trackerapp_follow_edges": [], "trackerapp_block_edges": [], "trackerapp_entry_records": Self.entries]) { $1 }
        let (feed, net) = try feed(tables)
        let read = await feed.loadFollowingFeed(did: me, followees: Self.crowd, limit: 40)
        #expect(read.followingCount == 400 && read.items.map(\.id) == (360 ..< 400).reversed().map { "at://did:plc:c\($0)/e/\($0)" }, "the newest of all of them")
        let most = net.requests.map(Self.named).max() ?? 0
        #expect(most > 1 && most <= 150, "no read names more than fits an address (\(most))")
    }

    /// You block the 300 newest: more than one address names.
    @Test func aPageIsFilledPastThoseLeftOut() async throws {
        let tables = Self.rest.merging(["trackerapp_block_edges": [], "trackerapp_entry_records": Self.entries]) { $1 }
        let (feed, net) = try feed(tables)
        let blocked = Array(Self.crowd.dropFirst(100))
        let page = await feed.loadGlobalFeed(viewerDid: me, blockedDids: blocked, localOutgoing: true, limit: 40)
        #expect(page.map(\.id) == (60 ..< 100).reversed().map { "at://did:plc:c\($0)/e/\($0)" })
        let next = await feed.loadGlobalFeed(viewerDid: me, blockedDids: blocked, localOutgoing: true, limit: 40, before: page.last?.indexedAt)
        #expect(next.first?.id == "at://did:plc:c59/e/59" && next.count == 40, "and the next goes on from there")
        #expect(net.requests.allSatisfy { Self.named($0) <= 150 })
    }

    @Test func moreThanAPageOfPeopleWhoBlockedYou() async throws {
        let (feed, _) = try feed(["trackerapp_block_edges": (0 ..< 2300).map { Self.pair("did:plc:b\(10000 + $0)", me) }])
        #expect(await feed.loadBlockExclusion(viewerDid: me).count == 2300)
    }
}
