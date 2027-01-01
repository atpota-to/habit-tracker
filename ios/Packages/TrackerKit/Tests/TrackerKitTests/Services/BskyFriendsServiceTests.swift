// 03-services.md §5.9: Bluesky's public lookups, who you follow there, and
// Discover (§2.8.9, §5.4's row). The rows beyond them come from driving
// `src/services/bskyService.js`, `friendsService.js` and `discoveryService.js`
// with a fake `fetch` (node 22).

import Foundation
import Synchronization
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private let web = "https://public.api.bsky.app/xrpc/"
private let index = "https://typeahead.waow.tech/xrpc/"

private func appView(_ net: MockTransport) -> PublicAppView {
    PublicAppView(hosts: HostSettings(kv: MemoryKeyValueStore()), transport: net)
}

private func dids(_ range: Range<Int>) -> [String] { range.map { "did:plc:\($0)" } }

struct BskyServiceTests {
    static func service(_ net: MockTransport) -> BskyService { BskyService(appView: appView(net)) }

    // MARK: Search

    @Test func aSearch() async {
        let net = MockTransport(.json(["actors": [
            ["did": "did:plc:a", "handle": "mira.test", "displayName": "Mira", "avatar": "https://cdn/a.jpg", "labels": []],
            ["did": "did:plc:b", "handle": "miro.test"],
            ["did": "did:plc:c", "handle": "c.test", "displayName": .null, "avatar": ""],
            ["handle": "nobody.test"],
        ]]))
        let heard = HeardErrors()
        #expect(await Self.service(net).searchActorsTypeahead("  mira é ", onError: heard.handler) == [
            ActorSummary(did: "did:plc:a", handle: "mira.test", displayName: "Mira", avatar: "https://cdn/a.jpg"),
            ActorSummary(did: "did:plc:b", handle: "miro.test"), ActorSummary(did: "did:plc:c", handle: "c.test"),
        ])
        // Somebody found: Bluesky isn't asked.
        #expect(net.urls == [index + "app.bsky.actor.searchActorsTypeahead?q=mira+%C3%A9&limit=8"])
        #expect(net.requests[0].headers.isEmpty && net.requests[0].timeout == 2)
        #expect(heard.count == 0)
    }

    @Test(arguments: [nil, "", "  ", "\n\u{A0}"])
    func nothingTyped(_ query: String?) async {
        let net = MockTransport(), heard = HeardErrors()
        #expect(await Self.service(net).searchActorsTypeahead(query, onError: heard.handler) == [])
        #expect(net.requests.isEmpty && heard.count == 0)
    }

    /// Both hosts, each with an answer of its own; `net.urls` says who was asked.
    private static func two(_ first: MockTransport.Answer, _ bluesky: MockTransport.Answer) -> MockTransport {
        MockTransport { try ($0.url.absoluteString.hasPrefix(index) ? first : bluesky).get() }
    }

    private static func actors(_ handles: String...) -> MockTransport.Answer {
        .json(["actors": .array(handles.map { ["did": .string("did:plc:\($0)"), "handle": .string($0)] })])
    }

    private static func asked(_ net: MockTransport) -> [String] { net.urls.map { $0.hasPrefix(index) ? "index" : "bluesky" } }

    @Test(arguments: [MockTransport.Answer.status(429), .status(503), .offline, .text("<html>"), .json(["actors": "x"])])
    func blueskyIsAskedWhereTheIndexFails(_ failing: MockTransport.Answer) async {
        let net = Self.two(failing, Self.actors("from.bluesky")), heard = HeardErrors(), clock = Mutex(Date(timeIntervalSince1970: 1_000))
        let service = BskyService(appView: appView(net), now: { clock.withLock { $0 } })
        #expect(await service.searchActorsTypeahead("mira", onError: heard.handler).map(\.handle) == ["from.bluesky"])
        #expect(Self.asked(net) == ["index", "bluesky"] && heard.count == 0)
        #expect(net.requests.map(\.timeout) == [2, nil])
        // Left alone for a minute, then asked again.
        clock.withLock { $0 += 59 }
        _ = await service.searchActorsTypeahead("miran")
        #expect(Self.asked(net) == ["index", "bluesky", "bluesky"])
        clock.withLock { $0 += 2 }
        _ = await service.searchActorsTypeahead("mirand")
        #expect(Self.asked(net) == ["index", "bluesky", "bluesky", "index", "bluesky"])
    }

    @Test func anAccountTheIndexLacks() async {
        let net = Self.two(Self.actors(), Self.actors("new.here")), service = Self.service(net)
        for _ in 0..<2 { #expect(await service.searchActorsTypeahead("new").map(\.handle) == ["new.here"]) }
        // Finding nobody is an answer: it isn't left alone for it.
        #expect(Self.asked(net) == ["index", "bluesky", "index", "bluesky"])
    }

    @Test func aSearchNobodyAnswered() async {
        let heard = HeardErrors()
        // Nobody matches, by both, or by the one that answered.
        for (first, bluesky) in [(Self.actors(), Self.actors()), (.json([:]), .json(.null)), (Self.actors(), .offline), (.offline, Self.actors())] {
            #expect(await Self.service(Self.two(first, bluesky)).searchActorsTypeahead("mira", onError: heard.handler) == [])
        }
        #expect(heard.count == 0)
        let service = Self.service(Self.two(.offline, .status(502)))
        for _ in 0..<2 { #expect(await service.searchActorsTypeahead("mira", onError: heard.handler) == []) }
        #expect(heard.count == 2)
        #expect((heard.all.first as? HTTPStatusError) == HTTPStatusError(status: 502, message: "HTTP 502"))
        #expect(await Self.service(Self.two(.offline, .offline)).searchActorsTypeahead("mira", onError: heard.handler) == [])
        #expect((heard.all.last as? URLError)?.code == .notConnectedToInternet)
    }

    /// The next letter takes the last one's search away: the index is asked that letter's.
    @Test func aSearchTakenAwayRestsNobody() async {
        let net = MockTransport { _ in
            if Task.isCancelled { throw CancellationError() }
            return try Self.actors("from.index").get()
        }
        let service = Self.service(net)
        let gone = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await service.searchActorsTypeahead("m")
        }
        #expect(await gone.value == [])
        #expect(await service.searchActorsTypeahead("mi").map(\.handle) == ["from.index"])
        #expect(Self.asked(net) == ["index", "index"])
    }

    @Test func anAppViewChosenHereIsAskedAlone() async {
        let kv = MemoryKeyValueStore(), net = MockTransport(Self.actors("from.view"), Self.actors())
        HostSettings(kv: kv).setAppViewURL("https://view.test/")
        let service = BskyService(appView: PublicAppView(hosts: HostSettings(kv: kv), transport: net))
        #expect(await service.searchActorsTypeahead("mira").map(\.handle) == ["from.view"])
        #expect(await service.searchActorsTypeahead("mira") == [])
        #expect(net.urls.allSatisfy { $0.hasPrefix("https://view.test/xrpc/") } && net.urls.count == 2)
    }

    // MARK: Profiles

    @Test func profilesTwentyFiveAtATime() async {
        let net = MockTransport(
            .json(["profiles": [
                ["did": "did:plc:3", "handle": "three.test", "displayName": "Three", "description": "A bio"],
                ["did": "did:plc:0", "handle": "zero.test", "avatar": "https://cdn/0.jpg"], ["handle": "nobody.test"],
            ]]),
            .json(["profiles": [["did": "did:plc:25", "handle": "last.test"]]]))
        let found = await Self.service(net).getProfiles([nil, "", "did:plc:0"] + dids(0..<26))
        #expect(found.order == ["did:plc:3", "did:plc:0", "did:plc:25"])
        #expect(found["did:plc:3"] == BskyProfile(did: "did:plc:3", handle: "three.test", displayName: "Three", description: "A bio"))
        #expect(found["did:plc:0"] == BskyProfile(did: "did:plc:0", handle: "zero.test", avatar: "https://cdn/0.jpg"))
        #expect(found["did:plc:1"] == nil)
        #expect(net.urls == [
            web + "app.bsky.actor.getProfiles?" + (0..<25).map { "actors=did%3Aplc%3A\($0)" }.joined(separator: "&"),
            web + "app.bsky.actor.getProfiles?actors=did%3Aplc%3A25",
        ])
    }

    @Test(arguments: [MockTransport.Answer.status(500), .offline, .text("<html>"), .json(["profiles": 5])])
    func aCallThatFailsIsLeftOut(_ answer: MockTransport.Answer) async {
        let net = MockTransport(answer, .json(["profiles": [["did": "did:plc:25", "handle": "last.test"]]]))
        #expect(await Self.service(net).getProfiles(dids(0..<26)).order == ["did:plc:25"])
        #expect(net.requests.count == 2)
    }

    @Test func nobodyToLookUp() async {
        let net = MockTransport()
        #expect(await Self.service(net).getProfiles([nil, ""]) == OrderedProfiles())
        #expect(net.requests.isEmpty)
    }

    @Test func theLastOfTwoWithOneDidInTheFirstPlace() {
        let two = OrderedProfiles([BskyProfile(did: "a", handle: "1"), BskyProfile(did: "b"), BskyProfile(did: "a", handle: "2")])
        #expect(two.order == ["a", "b"])
        #expect(two["a"]?.handle == "2")
    }
}

struct FriendsServiceTests {
    static func service(_ net: MockTransport, dark: Bool = false) throws -> FriendsService {
        FriendsService(appView: appView(net), db: dark ? nil : try AppViewClientTests.client(net))
    }

    /// A page of `getFollows`.
    static func page(_ range: Range<Int>, cursor: String?) -> MockTransport.Answer {
        var json: JSONObject = ["follows": .array(dids(range).map { ["did": .string($0), "handle": "h.test"] })]
        json["cursor"] = cursor.map(JSONValue.string)
        return .json(.object(json))
    }

    // MARK: Whom you follow

    @Test func followsAPageAtATime() async throws {
        let net = MockTransport(Self.page(0..<100, cursor: "c 1"), Self.page(100..<200, cursor: "c2"))
        let read = await (try Self.service(net)).loadBskyFollows(did: "did:plc:me")
        #expect(read.answered && read.follows.map(\.did) == dids(0..<200))
        #expect(net.urls == [web + "app.bsky.graph.getFollows?actor=did%3Aplc%3Ame&limit=100",
                             web + "app.bsky.graph.getFollows?actor=did%3Aplc%3Ame&limit=100&cursor=c+1"])
    }

    @Test func atMostSoMany() async throws {
        let net = MockTransport(Self.page(0..<100, cursor: "c1"), Self.page(100..<150, cursor: "c2"))
        #expect(await (try Self.service(net)).loadBskyFollows(did: "did:plc:me", max: 150).follows.count == 150)
        #expect(net.urls[1].hasSuffix("&limit=50&cursor=c1"))
        #expect(net.requests.count == 2)
    }

    @Test(arguments: [
        ([FriendsServiceTests.page(0..<3, cursor: nil)], 3, true), ([FriendsServiceTests.page(0..<0, cursor: "c1")], 0, true),
        ([.status(500)], 0, false), ([.offline], 0, false), ([.text("<html>")], 0, false), ([.json([:])], 0, true),
        ([FriendsServiceTests.page(0..<100, cursor: "c1"), .offline], 100, true),
        ([FriendsServiceTests.page(0..<100, cursor: "c1"), .status(500)], 100, true),
        // The same cursor back would be asked for forever.
        ([FriendsServiceTests.page(0..<9, cursor: "c1"), FriendsServiceTests.page(9..<12, cursor: "c1")], 12, true),
        // And so would two that name each other, on pages that name nobody.
        ([.json(["follows": [[:]], "cursor": "c1"]), .json(["follows": [[:]], "cursor": "c2"]), .json(["follows": [[:]], "cursor": "c1"])], 0, true),
    ] as [([MockTransport.Answer], Int, Bool)])
    func whereAReadStops(_ answers: [MockTransport.Answer], _ count: Int, _ answered: Bool) async throws {
        let net = MockTransport()
        for answer in answers { net.enqueue(answer) }
        let read = await (try Self.service(net)).loadBskyFollows(did: "did:plc:me")
        #expect(read.follows.count == count && read.answered == answered)
        #expect(net.unused == 0)
    }

    @Test func aFollowWithoutADid() async throws {
        let net = MockTransport(.json(["follows": [["handle": "x.test"], ["did": "did:plc:a", "displayName": "A"], .null]]))
        #expect(await (try Self.service(net)).loadBskyFollows(did: "did:plc:me").follows
            == [ActorSummary(did: "did:plc:a", displayName: "A")])
    }

    @Test func nobodyToAskAbout() async throws {
        let net = MockTransport()
        for did in [nil, ""] {
            let read = await (try Self.service(net)).loadBskyFollows(did: did)
            #expect(read.follows.isEmpty && !read.answered)
        }
        #expect(net.requests.isEmpty)
    }

    // MARK: Which of them are here

    @Test func theirTrackersFiftyAccountsAtATime() async throws {
        let net = MockTransport(
            .json([["did": "did:plc:1", "name": "Run", "created_at": "2026-10-01T00:00:00Z"],
                   ["did": "did:plc:2", "name": "Read", "created_at": .null],
                   ["did": "did:plc:1", "name": "Swim", "created_at": "2026-10-02T00:00:00Z"],
                   ["did": "did:plc:3", "name": .null], ["name": "Nobody’s"]]),
            .status(500),
            .json([["did": "did:plc:101", "name": "Sleep", "created_at": "2026-10-03T00:00:00Z"]]))
        let read = await (try Self.service(net)).loadPublicTrackerNames(["", "x", "did:plc:0"] + dids(0..<120))
        #expect(read.answered)
        #expect(read.byDid.mapValues { $0.map(\.name) } == ["did:plc:1": ["Run", "Swim"], "did:plc:2": ["Read"], "did:plc:101": ["Sleep"]])
        #expect(read.byDid["did:plc:1"]?.map(\.createdAt) == ["2026-10-01T00:00:00Z", "2026-10-02T00:00:00Z"])
        #expect(read.byDid["did:plc:2"]?.map(\.createdAt) == [nil])
        #expect(net.requests.count == 3)
        for (url, tail) in zip(net.urls, ["%3A49%29&order=created_at.asc&limit=400", "%3A99%29&order=created_at.asc&limit=400",
                                          "%3A119%29&order=created_at.asc&limit=160"]) {
            #expect(url.hasSuffix(tail))
        }
        #expect(net.urls[0].hasPrefix("https://db.example/rest/v1/trackerapp_tracker_discovery"
            + "?select=did%2Cname%2Ccreated_at&did=in.%28did%3Aplc%3A0%2Cdid%3Aplc%3A1%2C"))
        #expect(FriendsService.inChunk == 50)
    }

    @Test func nobodyAnswered() async throws {
        let net = MockTransport(.status(500), .json([]))
        let service = try Self.service(net)
        #expect(await service.loadPublicTrackerNames(["did:plc:a"]).answered == false)
        let none = await service.loadPublicTrackerNames(["did:plc:a"])
        #expect(none.answered && none.byDid.isEmpty)
        #expect(await service.loadPublicTrackerNames(["", "x"]).answered == false)
        #expect(await (try Self.service(net, dark: true)).loadPublicTrackerNames(["did:plc:a"]).answered == false)
        #expect(net.requests.count == 2)
    }
}

struct DiscoveryServiceTests {
    static let view = "https://db.example/rest/v1/trackerapp_tracker_discovery"
        + "?select=uri%2Cdid%2Chandle%2Ckind%2Cname%2Cdescription%2Cicon%2Cunit%2Csave_count%2Ccreated_at%2Crecord"

    static func service(_ net: MockTransport) throws -> DiscoveryService {
        DiscoveryService(db: try AppViewClientTests.client(net))
    }

    @Test func theQueries() async throws {
        let net = MockTransport(.json([]), .json([]), .json([]), .json([]))
        let service = try Self.service(net)
        #expect(service.isConfigured)
        _ = try await service.loadDiscoverTrackers(kind: "time", search: " read ", sort: .popular)
        _ = try await service.loadDiscoverTrackers()
        _ = try await service.loadDiscoverTrackers(kind: "", search: "  ", sort: .recent, limit: 12)
        _ = try await service.loadDiscoverTrackers(search: "50% é")
        #expect(net.urls == [
            Self.view + "&kind=eq.time&name=ilike.%25read%25&order=save_count.desc%2Ccreated_at.desc&limit=60",
            Self.view + "&order=save_count.desc%2Ccreated_at.desc&limit=60", Self.view + "&order=created_at.desc&limit=12",
            Self.view + "&name=ilike.%2550%25+%C3%A9%25&order=save_count.desc%2Ccreated_at.desc&limit=60",
        ])
    }

    @Test func theRows() async throws {
        let net = MockTransport(.json([
            ["uri": "at://did:plc:a/app.ethogram.number/1", "did": "did:plc:a", "handle": "a.test", "kind": "number", "name": "Run",
             "description": "Miles", "icon": .null, "unit": "km", "save_count": 4, "created_at": "2026-10-01T00:00:00+00:00",
             "record": ["name": "Run", "goal": ["type": "reach"]]],
            ["uri": "at://did:plc:b/app.ethogram.time/1", "did": "did:plc:b", "save_count": .null, "record": .null], ["did": "did:plc:c"],
        ]))
        let read = try await (try Self.service(net)).loadDiscoverTrackers()
        #expect(read.configured)
        #expect(read.items == [
            DiscoveryRow(uri: "at://did:plc:a/app.ethogram.number/1", did: "did:plc:a", handle: "a.test", kind: "number", name: "Run",
                         description: "Miles", unit: "km", saveCount: 4, createdAt: "2026-10-01T00:00:00+00:00",
                         record: ["name": "Run", "goal": ["type": "reach"]]),
            DiscoveryRow(uri: "at://did:plc:b/app.ethogram.time/1", did: "did:plc:b"),
        ])
    }

    @Test func aReadThatFailedThrows() async throws {
        let net = MockTransport(.json(["code": "42P01", "message": "no such view"], status: 404), .json(["message": "down"], status: 500))
        let service = try Self.service(net)
        let first = await #expect(throws: PostgRESTError.self) { try await service.loadDiscoverTrackers() }
        #expect(first?.code == "42P01")
        let second = await #expect(throws: PostgRESTError.self) { try await service.loadTrackerSavers("at://x/y/z") }
        #expect(second?.message == "down")
    }

    @Test func whoMadeACopy() async throws {
        let rows: JSONValue = [["did": "did:plc:a", "handle": "a.test", "created_at": "2026-10-01T00:00:00+00:00"], ["did": "did:plc:b", "handle": .null]]
        let net = MockTransport(.json(rows))
        let service = try Self.service(net)
        #expect(try await service.loadTrackerSavers("at://did:plc:a/app.ethogram.number/1") == rows.arrayValue?.compactMap(\.objectValue))
        #expect(net.urls == ["https://db.example/rest/v1/trackerapp_tracker_records?select=did%2Chandle%2Ccreated_at"
                             + "&source_uri=eq.at%3A%2F%2Fdid%3Aplc%3Aa%2Fapp.ethogram.number%2F1&order=created_at.desc&limit=12"])
        #expect(try await service.loadTrackerSavers(nil) == [])
        #expect(try await service.loadTrackerSavers("") == [])
        #expect(net.requests.count == 1)
    }

    @Test func noAppView() async throws {
        let service = DiscoveryService(db: nil)
        #expect(!service.isConfigured)
        let read = try await service.loadDiscoverTrackers()
        #expect(!read.configured && read.items.isEmpty)
        #expect(try await service.loadTrackerSavers("at://x/y/z") == [])
    }
}
