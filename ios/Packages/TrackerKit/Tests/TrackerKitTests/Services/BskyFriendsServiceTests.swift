import Foundation
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// `ActorSummary` (unit 2w): how an actor of Bluesky's search or follow
/// list is read (03 §2.8.5, §2.8.6; §5.9's "actors lacking
/// `displayName`"), then every actor of `js-value-types.json`, as
/// bskyService.js and friendsService.js mapped it.
///
/// Then the two services (unit 3f, 03 §5.9): `BskyService` and
/// `FriendsService` over a scripted transport, 03 §5.9's cases written
/// out, the readings the JS gives an odd answer, and every row of
/// `js-services-social.json`'s `search`, `profiles`, `follows` and
/// `trackerNames`, request by request.
@Suite struct BskyFriendsServiceTests {
    @Test func anActorLackingANameOrAnAvatarHasEmptyOnes() throws {
        let actor = try #require(ActorSummary(row: ["did": "did:plc:jonasberg", "handle": "jonasberg.bsky.social"]))
        #expect(actor == ActorSummary(did: "did:plc:jonasberg", handle: "jonasberg.bsky.social", displayName: "", avatar: ""))
        #expect(actor == ActorSummary(did: "did:plc:jonasberg", handle: "jonasberg.bsky.social"))
        // null reads as missing, and so does a value that is not text.
        #expect(ActorSummary(row: ["did": "did:plc:jonasberg", "handle": "jonasberg.bsky.social", "displayName": .null, "avatar": 7]) == actor)
    }

    @Test func anActorIsReadAsItIs() {
        let mira: JSONObject = [
            "did": "did:plc:miraokafor", "handle": "miraokafor.bsky.social", "displayName": "  Mira Okafor ",
            "avatar": "https://cdn.example/avatar/mira.jpg", "description": "Runs.", "viewer": ["muted": false],
        ]
        // Nothing is trimmed, and what a summary does not hold is dropped.
        #expect(ActorSummary(row: mira) == ActorSummary(
            did: "did:plc:miraokafor", handle: "miraokafor.bsky.social", displayName: "  Mira Okafor ", avatar: "https://cdn.example/avatar/mira.jpg"))
        #expect(ActorSummary(row: mira)?.row == [
            "did": "did:plc:miraokafor", "handle": "miraokafor.bsky.social", "displayName": "  Mira Okafor ",
            "avatar": "https://cdn.example/avatar/mira.jpg",
        ])
    }

    /// The follow list's `if (p?.did)`: an actor with no `did` is no one.
    @Test func anActorWithNoDidIsLeftOut() {
        #expect(ActorSummary(row: [:]) == nil)
        #expect(ActorSummary(row: ["handle": "nodid.test", "displayName": "No did"]) == nil)
        #expect(ActorSummary(row: ["did": "", "handle": "emptydid.test"]) == nil)
        #expect(ActorSummary(row: ["did": .null, "handle": "nulldid.test"]) == nil)
        #expect(ActorSummary(row: ["did": 5, "handle": "numberdid.test"]) == nil)
        // A missing handle is "", as friendsService's `handle || ''`.
        #expect(ActorSummary(row: ["did": "did:plc:nohandle"]) == ActorSummary(did: "did:plc:nohandle", handle: ""))
    }

    // MARK: Against bskyService.js and friendsService.js

    private struct Fixture: Decodable {
        var actors: Actors

        struct Actors: Decodable { var search: [Row]; var follows: [Row] }
        /// `out` is absent for an actor the follow list left out.
        struct Row: Decodable { var actor: JSONObject; var out: Mapped? }
        struct Mapped: Decodable { var did: String; var handle: String; var displayName: String; var avatar: String }
    }

    @Test func everyActorIsMappedAsTheJSMapsIt() throws {
        let js = try JSCoreFixture.load("js-value-types", as: Fixture.self).actors
        var wrong = Mismatches()
        for (list, rows) in [("searchActorsTypeahead", js.search), ("loadBskyFollows", js.follows)] {
            for (position, row) in rows.enumerated() {
                let got = ActorSummary(row: row.actor)
                let want = row.out.map { ActorSummary(did: $0.did, handle: $0.handle, displayName: $0.displayName, avatar: $0.avatar) }
                wrong.check(got, want, "\(list)[\(position)]")
                // Compared by code unit too: Swift's == would call two spellings of one name the same.
                wrong.checkText(got?.displayName, want?.displayName, "\(list)[\(position)].displayName")
                wrong.checkText(got?.handle, want?.handle, "\(list)[\(position)].handle")
            }
        }
        #expect(js.search.count >= 8 && js.follows.count >= 15)
        #expect(js.search.allSatisfy { $0.out != nil })
        #expect(js.follows.filter { $0.out == nil }.count >= 4)
        wrong.report("ActorSummary(row:)")
    }

    // MARK: Codable

    @Test func asJSONAnActorIsTheActor() throws {
        let text = Data(#"[{"did":"did:plc:a","handle":"a.test","displayName":"A","avatar":"https://x/a.jpg"},{"did":"did:plc:b","handle":"b.test","avatar":null}]"#.utf8)
        let actors = try JSONDecoder().decode([ActorSummary].self, from: text)
        #expect(actors == [
            ActorSummary(did: "did:plc:a", handle: "a.test", displayName: "A", avatar: "https://x/a.jpg"),
            ActorSummary(did: "did:plc:b", handle: "b.test"),
        ])
        #expect(try TrackerJSON.decode(JSONEncoder().encode(actors[1])) == ["did": "did:plc:b", "handle": "b.test", "displayName": "", "avatar": ""])
        #expect(try JSONDecoder().decode([ActorSummary].self, from: JSONEncoder().encode(actors)) == actors)
        // A coder that rewrites keys leaves an actor's alone.
        let snake = JSONDecoder()
        snake.keyDecodingStrategy = .convertFromSnakeCase
        #expect(try snake.decode([ActorSummary].self, from: text) == actors)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(ActorSummary.self, from: Data(#"{"handle":"nodid.test"}"#.utf8)) }
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(ActorSummary.self, from: Data(#""did:plc:a""#.utf8)) }
    }
}

// MARK: - The services (unit 3f, 03 §5.9)

extension BskyFriendsServiceTests {
    static let me = "did:plc:me"
    static let searchURL = "https://public.api.bsky.app/xrpc/app.bsky.actor.searchActorsTypeahead"

    static func bsky(_ transport: MockTransport) -> BskyService {
        BskyService(appView: JSServicesSocialFixture.publicAppView(transport))
    }

    /// With an AppView unless `dark`; a retry's wait returns at once.
    static func friends(_ transport: MockTransport, dark: Bool = false) -> FriendsService {
        let config = AppConfig(backendURL: nil, supabaseURL: URL(string: "https://appview.supabase.test"), supabaseAnonKey: "anon", webAppURL: nil)
        let db = dark ? nil : AppViewClient(config: config, transport: transport, sleep: { _ in })
        return FriendsService(appView: JSServicesSocialFixture.publicAppView(transport), db: db)
    }

    /// The values of a request's query parameter `name`, form-decoded
    /// (a "+" is a space).
    static func items(_ request: HTTPRequest, _ name: String) -> [String] {
        let items = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.percentEncodedQueryItems ?? []
        return items.filter { $0.name == name }.compactMap { $0.value?.replacingOccurrences(of: "+", with: " ").removingPercentEncoding }
    }

    /// A page of `getFollows`: `n` follows from `did:plc:f<from>` on.
    static func followsPage(_ n: Int, from: Int, cursor: JSONValue? = nil) -> HTTPResponse {
        var body: JSONObject = ["follows": .array((0..<n).map { .object(["did": .string("did:plc:f\(from + $0)"), "handle": .string("f\(from + $0).test")]) })]
        body["cursor"] = cursor
        return .json(200, .object(body))
    }

    // MARK: searchActorsTypeahead

    /// 03 §5.9: a blank query asks for nothing and hears nothing.
    @Test func aBlankSearchAsksNothing() async {
        let transport = MockTransport()
        let heard = HeardErrors()
        for query in ["  ", "", nil, "\t\n\u{00A0}\u{FEFF}\u{3000}"] as [String?] {
            #expect(await Self.bsky(transport).searchActorsTypeahead(query, onError: heard.handler) == [])
            #expect(await Self.bsky(transport).searchActorsTypeahead(query) == [])
        }
        #expect(transport.requests.isEmpty && heard.errors.isEmpty)
    }

    /// 03 §5.9: a 500 answers nobody; the query is trimmed and sent with
    /// the limit.
    @Test func aSearchThatFailsFindsNobody() async {
        let transport = MockTransport()
        transport.enqueue(.text(500, "Internal Server Error"))
        #expect(await Self.bsky(transport).searchActorsTypeahead("  mira ") == [])
        #expect(transport.requests.map(\.url.absoluteString) == [Self.searchURL + "?q=mira&limit=8"])

        // Whitespace JS does not trim is kept, and the query is form-encoded.
        transport.enqueue(.json(200, ["actors": []]))
        #expect(await Self.bsky(transport).searchActorsTypeahead("\u{200B}a b&c", limit: 3) == [])
        #expect(transport.requests.last?.url.absoluteString == Self.searchURL + "?q=%E2%80%8Ba+b%26c&limit=3")
    }

    /// 03 §5.9: an actor lacking `displayName` (or an avatar) has "".
    @Test func aFoundActorLackingANameHasAnEmptyOne() async {
        let transport = MockTransport()
        transport.enqueue(.json(200, ["actors": [
            ["did": "did:plc:a", "handle": "a.test"],
            ["did": "did:plc:b", "handle": "b.test", "displayName": "Bee", "avatar": "https://cdn.example/b.jpg", "description": "Bio"],
            ["did": "did:plc:c", "handle": "c.test", "displayName": .null, "avatar": ""],
        ]]))
        #expect(await Self.bsky(transport).searchActorsTypeahead("a") == [
            ActorSummary(did: "did:plc:a", handle: "a.test", displayName: "", avatar: ""),
            ActorSummary(did: "did:plc:b", handle: "b.test", displayName: "Bee", avatar: "https://cdn.example/b.jpg"),
            ActorSummary(did: "did:plc:c", handle: "c.test"),
        ])
    }

    /// 03 §5.9: a 502 is heard once as "HTTP 502"; a thrown fetch once as
    /// itself; a blank query not at all.
    @Test func aSearchThatFailsIsHeardOnce() async throws {
        let transport = MockTransport()
        transport.enqueue(.text(502, "Bad Gateway"))
        let heard = HeardErrors()
        #expect(await Self.bsky(transport).searchActorsTypeahead("mira", limit: 8, onError: heard.handler) == [])
        #expect(heard.errors.count == 1)
        #expect(heard.errors.first as? HTTPStatusError == HTTPStatusError(status: 502, message: "HTTP 502"))

        let offline = MockTransport()
        offline.enqueue(throwing: URLError(.timedOut))
        let thrown = HeardErrors()
        #expect(await Self.bsky(offline).searchActorsTypeahead("mira", limit: 8, onError: thrown.handler) == [])
        #expect(thrown.errors.count == 1)
        #expect((thrown.errors.first as? URLError)?.code == .timedOut)

        let blank = HeardErrors()
        #expect(await Self.bsky(offline).searchActorsTypeahead("  ", limit: 8, onError: blank.handler) == [])
        #expect(blank.errors.isEmpty && offline.requests.count == 1)
    }

    /// What the JS cannot read is heard as a TypeError
    /// (`URLError(.badServerResponse)`); a body that is not JSON as a
    /// SyntaxError; an answer with no actors is nobody, and no error.
    @Test func anOddSearchAnswerIsReadAsTheJSReadsIt() async {
        let cases: [(HTTPResponse, String?)] = [
            (.json(200, ["actors": "abc"]), "type"),
            (.json(200, ["actors": [:]]), "type"),
            (.json(200, ["actors": 5]), "type"),
            (.json(200, ["actors": true]), "type"),
            (.json(200, ["actors": [["did": "did:plc:a", "handle": "a.test"], .null]]), "type"),
            (.text(200, "not json"), "syntax"),
            (.empty(200), "syntax"),
            (.empty(204), "syntax"),
            (.json(200, ["actors": .null]), nil),
            (.json(200, ["actors": false]), nil),
            (.json(200, ["actors": ""]), nil),
            (.json(200, [:]), nil),
            (.json(200, .null), nil),
            (.json(200, []), nil),
            (.json(200, "actors"), nil),
        ]
        for (answer, kind) in cases {
            let transport = MockTransport()
            transport.enqueue(answer)
            let heard = HeardErrors()
            #expect(await Self.bsky(transport).searchActorsTypeahead("a", onError: heard.handler) == [])
            #expect(heard.errors.count == (kind == nil ? 0 : 1), "\(answer.status) \(String(decoding: answer.body, as: UTF8.self))")
            if let kind, let error = heard.errors.first {
                #expect(JSServicesSocialFixture.matches(error, .init(kind: kind)), "\(error)")
            }
        }
    }

    /// An actor with no `did`, or one that is not text, is left out: the
    /// JS lists it with `did: undefined`, which an `ActorSummary` cannot
    /// hold. So is one that is no object.
    @Test func aFoundActorWithNoDidIsLeftOut() async {
        let transport = MockTransport()
        transport.enqueue(.json(200, ["actors": [
            ["handle": "nodid.test"], ["did": "", "handle": "empty.test"], ["did": 5, "handle": "five.test"],
            ["did": "did:plc:a"], "x", 7, [], ["did": "did:plc:b", "handle": "b.test"],
        ]]))
        #expect(await Self.bsky(transport).searchActorsTypeahead("a") == [
            ActorSummary(did: "did:plc:a", handle: ""), ActorSummary(did: "did:plc:b", handle: "b.test"),
        ])
    }

    // MARK: getProfiles

    /// 03 §5.9: 26 DIDs with a nil, a "" and a repeat among them: two
    /// requests, one after the other, of 25 and then 1, in order.
    @Test func profilesAreAsked25AtATime() async {
        let dids = (0..<26).map { "did:plc:p\($0)" }
        let asked: [String?] = Array(dids[0..<10]) + [nil, "", dids[3]] + Array(dids[10...])
        let transport = MockTransport()
        transport.enqueue(.json(200, ["profiles": .array(dids[0..<25].map { .object(["did": .string($0), "handle": .string($0 + ".test")]) })]))
        transport.enqueue(.json(200, ["profiles": [["did": .string(dids[25]), "handle": "last.test", "description": "Bio"]]]))
        let got = await Self.bsky(transport).getProfiles(asked)
        #expect(transport.requests.count == 2)
        #expect(transport.requests.map { Self.items($0, "actors") } == [Array(dids[0..<25]), [dids[25]]])
        #expect(transport.requests.first?.url.absoluteString.hasPrefix("https://public.api.bsky.app/xrpc/app.bsky.actor.getProfiles?actors=did%3Aplc%3Ap0&actors=did%3Aplc%3Ap1&") == true)
        #expect(got.order == dids && got.count == 26)
        #expect(got[dids[25]] == BskyProfile(did: dids[25], handle: "last.test", description: "Bio"))
        #expect(got[dids[0]] == BskyProfile(did: dids[0], handle: dids[0] + ".test"))
    }

    /// 03 §5.9: a chunk answering 500 is passed over and the other's
    /// profiles kept; so is one that never answered.
    @Test func aChunkThatFailsIsPassedOver() async {
        let dids = (0..<26).map { "did:plc:p\($0)" }
        let transport = MockTransport()
        transport.enqueue(.text(500, "Internal Server Error"))
        transport.enqueue(.json(200, ["profiles": [["did": .string(dids[25]), "handle": "last.test"]]]))
        let got = await Self.bsky(transport).getProfiles(dids)
        #expect(transport.requests.count == 2)
        #expect(got.order == [dids[25]])

        let offline = MockTransport()
        offline.enqueue(.json(200, ["profiles": .array(dids[0..<25].map { .object(["did": .string($0)]) })]))
        offline.enqueue(throwing: URLError(.notConnectedToInternet))
        #expect(await Self.bsky(offline).getProfiles(dids).order == Array(dids[0..<25]))
        #expect(offline.requests.count == 2)
    }

    @Test func noDidsAskNothing() async {
        let transport = MockTransport()
        #expect(await Self.bsky(transport).getProfiles([]).isEmpty)
        #expect(await Self.bsky(transport).getProfiles([nil, "", nil]).isEmpty)
        #expect(transport.requests.isEmpty)
    }

    /// The profiles in the order the answer listed them; a repeat keeps
    /// its place and takes the later profile (`Map#set`); one with no
    /// text `did`, or no object, is passed over; a `null` ends the
    /// request's reading with what came before it kept.
    @Test func aProfileListIsReadAsTheJSReadsIt() async {
        let transport = MockTransport()
        transport.enqueue(.json(200, ["profiles": [
            ["did": "did:plc:b", "displayName": 5, "avatar": .null],
            ["did": "did:plc:a", "handle": "a.test", "displayName": "A", "avatar": "https://cdn.example/a.jpg", "description": "Bio"],
            ["handle": "nodid.test"], ["did": 5], "x", 7, [],
            ["did": "did:plc:b", "handle": "b2.test"],
            .null,
            ["did": "did:plc:c", "handle": "c.test"],
        ]]))
        let got = await Self.bsky(transport).getProfiles(["did:plc:a", "did:plc:b", "did:plc:c"])
        #expect(got.order == ["did:plc:b", "did:plc:a"])
        #expect(got.profiles == [
            BskyProfile(did: "did:plc:b", handle: "b2.test"),
            BskyProfile(did: "did:plc:a", handle: "a.test", displayName: "A", avatar: "https://cdn.example/a.jpg", description: "Bio"),
        ])
        #expect(got["did:plc:c"] == nil)
    }

    /// A `profiles` the JS cannot walk adds nothing, and the next chunk is
    /// still asked.
    @Test func aProfileListThatIsNoListAddsNothing() async {
        for answer: HTTPResponse in [
            .json(200, ["profiles": "abc"]), .json(200, ["profiles": [:]]), .json(200, ["profiles": 5]), .json(200, ["profiles": true]),
            .json(200, ["profiles": .null]), .json(200, [:]), .json(200, .null), .text(200, "not json"),
        ] {
            let transport = MockTransport()
            transport.enqueue(answer)
            #expect(await Self.bsky(transport).getProfiles(["did:plc:a"]).isEmpty)
            #expect(transport.requests.count == 1)
        }
    }

    /// DIDs are told apart by their code units, as a JS `Set` and `Map`
    /// tell them: a composed and a decomposed é are two DIDs.
    @Test func profilesAreKeyedByCodeUnits() async {
        let composed = "did:plc:caf\u{E9}", decomposed = "did:plc:cafe\u{301}"
        let transport = MockTransport()
        transport.enqueue(.json(200, ["profiles": [["did": .string(composed), "handle": "one.test"], ["did": .string(decomposed), "handle": "two.test"]]]))
        let got = await Self.bsky(transport).getProfiles([composed, decomposed, composed])
        #expect(transport.requests.map { Self.items($0, "actors").count } == [2])
        #expect(JSServicesSocialFixture.units(got.order) == JSServicesSocialFixture.units([composed, decomposed]))
        #expect(got[composed]?.handle == "one.test" && got[decomposed]?.handle == "two.test")
    }

    @Test func anOrderedProfileSetIsAMap() {
        var profiles = OrderedProfiles()
        #expect(profiles.isEmpty && profiles.count == 0 && profiles.profiles.isEmpty)
        profiles.set(BskyProfile(did: "did:plc:a", handle: "a.test"), for: "did:plc:a")
        profiles.set(BskyProfile(did: "did:plc:b", handle: "b.test"), for: "did:plc:b")
        profiles.set(BskyProfile(did: "did:plc:a", handle: "a2.test"), for: "did:plc:a")
        #expect(profiles.order == ["did:plc:a", "did:plc:b"])
        #expect(profiles.profiles.map(\.handle) == ["a2.test", "b.test"])
        #expect(profiles["did:plc:x"] == nil)
    }

    /// Two are equal when they list the same DIDs, told apart by code
    /// unit, in the same order, with equal profiles.
    @Test func orderedProfilesCompareByCodeUnitAndOrder() {
        let composed = "did:plc:caf\u{E9}", decomposed = "did:plc:cafe\u{301}"
        func profiles(_ dids: [String], handle: String = "h.test") -> OrderedProfiles {
            var out = OrderedProfiles()
            for did in dids { out.set(BskyProfile(did: "did:plc:x", handle: handle), for: did) }
            return out
        }
        #expect(profiles(["did:plc:a", "did:plc:b"]) == profiles(["did:plc:a", "did:plc:b"]))
        #expect(profiles(["did:plc:a", "did:plc:b"]) != profiles(["did:plc:b", "did:plc:a"]))
        #expect(profiles(["did:plc:a"]) != profiles(["did:plc:a"], handle: "other.test"))
        #expect(profiles([composed]) != profiles([decomposed]))
        #expect(profiles([composed])[decomposed] == nil && profiles([composed])[composed] != nil)
        #expect(OrderedProfiles() == OrderedProfiles())
    }

    /// As JSON a profile is the profile object itself, read as
    /// `getProfiles` reads one. Bluesky leaves `displayName`, `avatar` and
    /// `description` out for an account that has none: each reads as "",
    /// not a `keyNotFound` (00 §6.4 pitfall 5), and so does one that is not
    /// text. Only a profile with no text `did` is refused.
    @Test func aProfileLackingANameOrABioDecodes() throws {
        let decode = { (json: String) in try JSONDecoder().decode(BskyProfile.self, from: Data(json.utf8)) }
        #expect(try decode(#"{"did":"did:plc:a","handle":"a.test","displayName":"A"}"#)
            == BskyProfile(did: "did:plc:a", handle: "a.test", displayName: "A"))
        #expect(try decode(#"{"did":"did:plc:a"}"#) == BskyProfile(did: "did:plc:a", handle: ""))
        let real = #"{"did":"did:plc:a","handle":"a.test","avatar":"https://cdn.example/a.jpg","description":"Hi","labels":[],"#
            + #""createdAt":"2024-01-01T00:00:00.000Z","followersCount":3}"#
        #expect(try decode(real) == BskyProfile(did: "did:plc:a", handle: "a.test", avatar: "https://cdn.example/a.jpg", description: "Hi"))
        #expect(try decode(#"{"did":"did:plc:a","handle":5,"displayName":null,"avatar":true}"#) == BskyProfile(did: "did:plc:a", handle: ""))
        for refused in [#"{"handle":"a.test"}"#, #"{"did":5}"#, #"{"did":null}"#, "[]", "null"] {
            #expect(throws: DecodingError.self, "\(refused)") { try decode(refused) }
        }
        let profile = BskyProfile(did: "did:plc:a", handle: "a.test", displayName: "A", avatar: "x", description: "bio")
        #expect(try JSONDecoder().decode(BskyProfile.self, from: JSONEncoder().encode(profile)) == profile)
    }

    // MARK: loadBskyFollows

    /// 03 §5.9: pages of 100 with a cursor ask 100 and then 100, and stop
    /// at 200; at most 150 asks 100 and then 50.
    @Test func followsArePagedUpToMax() async {
        let transport = MockTransport()
        transport.enqueue(Self.followsPage(100, from: 0, cursor: "c1"))
        transport.enqueue(Self.followsPage(100, from: 100, cursor: "c2"))
        let all = await Self.friends(transport).loadBskyFollows(did: Self.me, max: 200)
        #expect(all.answered && all.follows.count == 200)
        #expect(all.follows.first == ActorSummary(did: "did:plc:f0", handle: "f0.test"))
        #expect(transport.requests.map { Self.items($0, "limit") } == [["100"], ["100"]])
        #expect(transport.requests.map { Self.items($0, "cursor") } == [[], ["c1"]])
        #expect(transport.requests.first?.url.absoluteString == "https://public.api.bsky.app/xrpc/app.bsky.graph.getFollows?actor=did%3Aplc%3Ame&limit=100")

        let fewer = MockTransport()
        fewer.enqueue(Self.followsPage(100, from: 0, cursor: "c1"))
        fewer.enqueue(Self.followsPage(50, from: 100, cursor: "c2"))
        let some = await Self.friends(fewer).loadBskyFollows(did: Self.me, max: 150)
        #expect(some.answered && some.follows.count == 150)
        #expect(fewer.requests.map { Self.items($0, "limit") } == [["100"], ["50"]])

        // The default is 200.
        let byDefault = MockTransport()
        byDefault.enqueue(Self.followsPage(100, from: 0, cursor: "c1"))
        byDefault.enqueue(Self.followsPage(100, from: 100, cursor: "c2"))
        #expect(await Self.friends(byDefault).loadBskyFollows(did: Self.me).follows.count == 200)
        #expect(byDefault.requests.count == 2)
    }

    /// 03 §5.9: an empty page stops, and so does a page with no cursor.
    @Test func anEmptyPageStops() async {
        let transport = MockTransport()
        transport.enqueue(Self.followsPage(30, from: 0, cursor: "c1"))
        transport.enqueue(Self.followsPage(0, from: 30, cursor: "c2"))
        let read = await Self.friends(transport).loadBskyFollows(did: Self.me)
        #expect(read.answered && read.follows.count == 30 && transport.requests.count == 2)

        for cursor: JSONValue? in [nil, "", .null, 0, false] {
            let last = MockTransport()
            last.enqueue(Self.followsPage(3, from: 0, cursor: cursor))
            let one = await Self.friends(last).loadBskyFollows(did: Self.me)
            #expect(one.answered && one.follows.count == 3 && last.requests.count == 1)
        }
    }

    /// 03 §5.9: a first page of 500 is no answer; a second page that
    /// throws keeps the first page's follows, answered.
    @Test func aFailedPageStopsTheList() async {
        let transport = MockTransport()
        transport.enqueue(.text(500, "Internal Server Error"))
        let none = await Self.friends(transport).loadBskyFollows(did: Self.me, max: 200)
        #expect(none.follows.isEmpty && !none.answered && transport.requests.count == 1)

        let second = MockTransport()
        second.enqueue(Self.followsPage(100, from: 0, cursor: "c1"))
        second.enqueue(throwing: URLError(.networkConnectionLost))
        let kept = await Self.friends(second).loadBskyFollows(did: Self.me, max: 200)
        #expect(kept.answered && kept.follows.count == 100 && second.requests.count == 2)

        // A first page that is not JSON never answered.
        let garbled = MockTransport()
        garbled.enqueue(.text(200, "<html>"))
        let unread = await Self.friends(garbled).loadBskyFollows(did: Self.me)
        #expect(unread.follows.isEmpty && !unread.answered)
    }

    @Test func noDidOrNoRoomAsksNothing() async {
        let transport = MockTransport()
        for did in [nil, ""] as [String?] {
            let read = await Self.friends(transport).loadBskyFollows(did: did)
            #expect(read.follows.isEmpty && !read.answered)
        }
        for max in [0, -1] {
            let read = await Self.friends(transport).loadBskyFollows(did: Self.me, max: max)
            #expect(read.follows.isEmpty && !read.answered)
        }
        #expect(transport.requests.isEmpty)
    }

    /// A cursor is sent as `String(cursor)`; a follow with no `did`, or a
    /// `null`, is passed over (`p?.did`); a `follows` that is text is
    /// walked with nobody in it, and one that is an object stops the list
    /// with what came kept.
    @Test func aFollowPageIsReadAsTheJSReadsIt() async {
        let transport = MockTransport()
        transport.enqueue(.json(200, ["follows": [.null, ["handle": "nodid.test"], ["did": ""], "x", 5, ["did": "did:plc:a", "handle": .null]], "cursor": 5]))
        transport.enqueue(.json(200, ["follows": [["did": "did:plc:b", "displayName": "Bee"]], "cursor": ["at": 1]]))
        transport.enqueue(.json(200, ["follows": "abc", "cursor": [1, 2]]))
        transport.enqueue(.json(200, ["follows": [["did": "did:plc:c"]], "cursor": true]))
        transport.enqueue(.json(200, ["follows": ["did": "did:plc:d"], "cursor": "c5"]))
        let read = await Self.friends(transport).loadBskyFollows(did: Self.me)
        #expect(read.answered)
        #expect(read.follows == [
            ActorSummary(did: "did:plc:a", handle: ""), ActorSummary(did: "did:plc:b", handle: "", displayName: "Bee"), ActorSummary(did: "did:plc:c", handle: ""),
        ])
        #expect(transport.requests.map { Self.items($0, "cursor") } == [[], ["5"], ["[object Object]"], ["1,2"], ["true"]])
        // min(100, 200 - so far): 100 each time.
        #expect(transport.requests.map { Self.items($0, "limit") } == Array(repeating: ["100"], count: 5))
        #expect(transport.unused == 0)
    }

    // MARK: loadPublicTrackerNames

    /// 03 §5.9: 120 DIDs are three queries of 50, 50 and 20, each asking
    /// for 8 rows a DID, one after another.
    @Test func trackerNamesAreAsked50AtATime() async throws {
        let dids = (0..<120).map { "did:plc:t\($0)" }
        let transport = MockTransport()
        for _ in 0..<3 { transport.enqueue(.json(200, [])) }
        let read = await Self.friends(transport).loadPublicTrackerNames(dids)
        #expect(read.answered && read.byDid.isEmpty)
        #expect(transport.requests.count == 3)
        let asked = transport.requests.map { Self.items($0, "did").first ?? "" }
        #expect(asked.map { $0.split(separator: ",").count } == [50, 50, 20])
        #expect(asked.first == "in.(" + dids[0..<50].joined(separator: ",") + ")")
        #expect(transport.requests.map { Self.items($0, "limit") } == [["400"], ["400"], ["160"]])
        let first = try #require(transport.requests.first)
        #expect(Self.items(first, "select") == ["did,name,created_at"] && Self.items(first, "order") == ["created_at.asc"])
        #expect(first.url.absoluteString.hasPrefix("https://appview.supabase.test/rest/v1/trackerapp_tracker_discovery?select=did%2Cname%2Ccreated_at&did=in.%28did%3Aplc%3At0%2C"))
    }

    /// 03 §5.9: a failing chunk leaves `answered` true when another
    /// answered; when none answered it is false.
    @Test func aFailedChunkLeavesAnsweredWhenAnotherAnswered() async {
        let dids = (0..<60).map { "did:plc:t\($0)" }
        let transport = MockTransport()
        transport.enqueue(.json(400, ["code": "42703", "message": "column does not exist"]))
        transport.enqueue(.json(200, [["did": "did:plc:t55", "name": "Run", "created_at": "2026-09-01T07:00:00+00:00"]]))
        let read = await Self.friends(transport).loadPublicTrackerNames(dids)
        #expect(read.answered)
        #expect(read.byDid == ["did:plc:t55": [PublicTrackerName(name: "Run", createdAt: "2026-09-01T07:00:00+00:00")]])

        let failing = MockTransport()
        failing.enqueue(.json(400, ["code": "42703", "message": "column does not exist"]))
        failing.enqueue(.json(200, ["not": "a list"]))
        let none = await Self.friends(failing).loadPublicTrackerNames(dids)
        #expect(!none.answered && none.byDid.isEmpty && failing.requests.count == 2)
    }

    /// Only texts starting `did:` (by code unit) are asked about, each
    /// once; with none, or no AppView, nothing is asked.
    @Test func onlyDidsAreAskedAbout() async {
        let transport = MockTransport()
        transport.enqueue(.json(200, []))
        _ = await Self.friends(transport).loadPublicTrackerNames(["did:plc:a", "nope", " did:plc:x", "DID:plc:y", "did:plc:a", "did:", "did:\u{301}x", ""])
        #expect(transport.requests.map { Self.items($0, "did") } == [["in.(did:plc:a,did:,did:\u{301}x)"]])

        let none = MockTransport()
        let nobody = await Self.friends(none).loadPublicTrackerNames(["nope", ""])
        #expect(nobody.byDid.isEmpty && !nobody.answered)
        let dark = await Self.friends(none, dark: true).loadPublicTrackerNames(["did:plc:a"])
        #expect(dark.byDid.isEmpty && !dark.answered)
        #expect(none.requests.isEmpty)
    }

    /// Each row's name as `String(name)`, its `created_at` when it has
    /// one, in the order the rows came; a row with no `did` or no name
    /// is left out.
    @Test func trackerRowsAreReadAsTheJSReadsThem() async {
        let transport = MockTransport()
        transport.enqueue(.json(200, [
            ["did": "did:plc:a", "name": "Run", "created_at": "2026-09-01T07:00:00+00:00"],
            ["did": "did:plc:a", "name": 5, "created_at": ""],
            ["did": "did:plc:b", "name": ["a": 1], "created_at": .null],
            ["did": "did:plc:b", "name": [1, [2, 3]]],
            ["did": "did:plc:a", "name": 1.5],
            ["did": "did:plc:a", "name": ""], ["did": "did:plc:a", "name": .null], ["did": "did:plc:a", "name": 0], ["did": "did:plc:a", "name": false],
            ["name": "Nobody's"], ["did": "", "name": "Empty"], ["did": 7, "name": "Seven"], .null, "x",
            ["did": "did:plc:a", "name": true],
        ]))
        let read = await Self.friends(transport).loadPublicTrackerNames(["did:plc:a", "did:plc:b"])
        #expect(read.answered)
        #expect(read.byDid == [
            "did:plc:a": [
                PublicTrackerName(name: "Run", createdAt: "2026-09-01T07:00:00+00:00"), PublicTrackerName(name: "5"),
                PublicTrackerName(name: "1.5"), PublicTrackerName(name: "true"),
            ],
            "did:plc:b": [PublicTrackerName(name: "[object Object]"), PublicTrackerName(name: "1,2,3")],
        ])
    }

    // MARK: Against bskyService.js and friendsService.js

    /// Each actor's four texts, by code unit.
    static func units(_ actors: [ActorSummary]) -> [[UInt8]?] {
        JSServicesSocialFixture.units(actors.flatMap { [$0.did, $0.handle, $0.displayName, $0.avatar] })
    }

    static func units(_ actors: [JSServicesSocialFixture.Actor]) -> [[UInt8]?] {
        JSServicesSocialFixture.units(actors.flatMap { [$0.did, $0.handle, $0.displayName, $0.avatar] })
    }

    @Test func everySearchIsTheJSs() async throws {
        let js = try JSServicesSocialFixture.load()
        #expect(js.appView == HostSettings.defaultAppView)
        var wrong = Mismatches()
        for (n, row) in js.search.enumerated() {
            let transport = JSServicesSocialFixture.transport(row.answers)
            let heard = HeardErrors()
            let bsky = BskyService(appView: JSServicesSocialFixture.publicAppView(transport, override: row.override))
            let got = await bsky.searchActorsTypeahead(row.query, limit: row.limit ?? 8, onError: heard.handler)
            wrong.check(JSServicesSocialFixture.sameRequests(transport, row.requests), true,
                        "search[\(n)] requests \(transport.requests.map(\.url.absoluteString)), JS \(row.requests)")
            wrong.check(Self.units(got), Self.units(row.result), "search[\(n)] actors")
            wrong.check(JSServicesSocialFixture.sameErrors(heard.errors, row.errors), true, "search[\(n)] heard \(heard.errors), JS \(row.errors)")
        }
        #expect(js.search.count >= 60 && js.search.contains { !$0.errors.isEmpty } && js.search.contains { $0.result.count > 2 })
        wrong.report("searchActorsTypeahead")
    }

    @Test func everyProfileListIsTheJSs() async throws {
        let js = try JSServicesSocialFixture.load()
        var wrong = Mismatches()
        for (n, row) in js.profiles.enumerated() {
            let transport = JSServicesSocialFixture.transport(row.answers)
            let got = await BskyService(appView: JSServicesSocialFixture.publicAppView(transport, override: row.override)).getProfiles(row.dids)
            wrong.check(JSServicesSocialFixture.sameRequests(transport, row.requests), true,
                        "profiles[\(n)] requests \(transport.requests.map(\.url.absoluteString)), JS \(row.requests)")
            wrong.check(JSServicesSocialFixture.units(got.order), JSServicesSocialFixture.units(row.result.map(\.key)), "profiles[\(n)] order")
            for pair in row.result {
                let profile = got[pair.key]
                let want = pair.value
                wrong.check(JSServicesSocialFixture.units(profile.map { [$0.did, $0.handle, $0.displayName, $0.avatar, $0.description] } ?? []),
                            JSServicesSocialFixture.units([want.did, want.handle ?? "", want.displayName, want.avatar, want.description]),
                            "profiles[\(n)] \(pair.key)")
            }
        }
        #expect(js.profiles.count >= 40 && js.profiles.contains { $0.requests.count > 1 })
        wrong.report("getProfiles")
    }

    @Test func everyFollowListIsTheJSs() async throws {
        let js = try JSServicesSocialFixture.load()
        var wrong = Mismatches()
        for (n, row) in js.follows.enumerated() {
            let transport = JSServicesSocialFixture.transport(row.answers)
            let friends = FriendsService(appView: JSServicesSocialFixture.publicAppView(transport, override: row.override), db: nil)
            let got = await friends.loadBskyFollows(did: row.did, max: row.max ?? 200)
            wrong.check(JSServicesSocialFixture.sameRequests(transport, row.requests), true,
                        "follows[\(n)] requests \(transport.requests.map(\.url.absoluteString)), JS \(row.requests)")
            wrong.check(Self.units(got.follows), Self.units(row.result.follows), "follows[\(n)] follows")
            wrong.check(got.answered, row.result.answered, "follows[\(n)] answered")
        }
        #expect(js.follows.count >= 60 && js.follows.contains { $0.requests.count > 2 } && js.follows.contains { !$0.result.answered })
        wrong.report("loadBskyFollows")
    }

    @Test func everyTrackerNameListIsTheJSs() async throws {
        let js = try JSServicesSocialFixture.load()
        var wrong = Mismatches()
        let byUnits = { (a: String, b: String) in a.utf8.lexicographicallyPrecedes(b.utf8) }
        for (n, row) in js.trackerNames.enumerated() {
            let transport = JSServicesSocialFixture.transport(row.answers)
            let friends = FriendsService(appView: JSServicesSocialFixture.publicAppView(transport), db: js.appView(transport, dark: row.dark))
            let got = await friends.loadPublicTrackerNames(row.dids)
            wrong.check(JSServicesSocialFixture.sameRequests(transport, row.requests), true,
                        "trackerNames[\(n)] requests \(transport.requests.map(\.url.absoluteString)), JS \(row.requests)")
            wrong.check(got.answered, row.result.answered, "trackerNames[\(n)] answered")
            let keys = got.byDid.keys.sorted(by: byUnits)
            wrong.check(JSServicesSocialFixture.units(keys), JSServicesSocialFixture.units(row.result.byDid.map(\.key).sorted(by: byUnits)),
                        "trackerNames[\(n)] DIDs")
            for pair in row.result.byDid {
                let list = got.byDid[pair.key] ?? []
                wrong.check(JSServicesSocialFixture.units(list.flatMap { [$0.name, $0.createdAt] }),
                            JSServicesSocialFixture.units(pair.value.flatMap { [$0.name, $0.createdAt] }), "trackerNames[\(n)] \(pair.key)")
            }
        }
        #expect(js.trackerNames.count >= 40 && js.trackerNames.contains { $0.requests.count > 3 })
        wrong.report("loadPublicTrackerNames")
    }
}
