// What the hosts of a preview answer (docs/ios/README.md A4.3): the web
// harness's own answers to the same requests (`appview.mjs`,
// `socialNet.mjs`, `shoot.mjs`'s catalogues), as hashes in
// `preview-worlds-london.json`, and what goes wrong when a launch asks for it.
// 00 §4.6 names no suite for it.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

@Suite(.enabled(if: PreviewRig.isInRepo, "the app's fixtures aren't here"))
struct PreviewTransportTests {
    static let answers: JSONObject = (try? TrackerJSON.decode(Fixtures.data("preview-worlds-london.json")))?.objectValue ?? [:]
    static func said(_ key: String) -> [JSONObject] { (answers[key]?.arrayValue ?? []).compactMap(\.objectValue) }

    static func without(_ keys: Set<String>, in value: JSONValue, deep: Bool) -> JSONValue {
        switch value {
        case .array(let items): .array(items.map { without(keys, in: $0, deep: deep) })
        case .object(let held): .object(held.filter { !keys.contains($0.key) }.mapValues { deep ? without(keys, in: $0, deep: true) : $0 })
        default: value
        }
    }

    // MARK: The web's answers

    @Test func theAppViewAnswersAsTheWebs() async throws {
        let transport = try PreviewRig.world(PreviewArguments(social: true)).transport
        let queries = Self.said("queries")
        #expect(queries.count == 30)
        for query in queries {
            let path = try #require(query["url"]?.stringValue), url = try #require(URL(string: PreviewTransport.appView + path))
            let request = HTTPRequest(method: query["method"] == "HEAD" ? .HEAD : .GET, url: url, headers: ["Prefer": "count=exact"])
            let answer = try await transport.send(request)
            #expect(answer.status == query["status"]?.intValue && answer.header("content-range") == query["range"]?.stringValue, "\(path)")
            guard query["body"]?.isNull == false else { #expect(answer.body.isEmpty, "\(path)"); continue }
            let body = Self.without(["cid"], in: try answer.json(), deep: false)
            #expect(body.arrayValue?.count == query["count"]?.intValue, "\(path)")
            #expect(PreviewRig.sha(PreviewRig.canonical(body)) == query["body"]?.stringValue, "\(path)")
        }
    }

    @Test func theNetworkAnswersAsTheWebs() async throws {
        let transport = try PreviewRig.world(PreviewArguments(social: true)).transport
        let asked = Self.said("net")
        #expect(asked.count == 21)
        for ask in asked {
            let url = try #require(ask["url"]?.stringValue)
            let answer = try await transport.send(HTTPRequest(method: .GET, url: #require(URL(string: url))))
            #expect(answer.status == ask["status"]?.intValue, "\(url)")
            let body = Self.without(["cid"], in: try answer.json(), deep: true)
            #expect(PreviewRig.sha(PreviewRig.canonical(body)) == ask["body"]?.stringValue, "\(url)")
        }
    }

    @Test func theCataloguesAnswerAsTheWebs() async throws {
        let world = try PreviewRig.world(PreviewArguments())
        let searches = Self.said("catalogues")
        #expect(searches.count == 8)
        for search in searches {
            let words = try #require(search["words"]?.stringValue), isBooks = search["kind"] == "books"
            let query = FormURLEncoding.query(items: isBooks ? [("q", .string(words))] : [("query", .string("mwapi:search \"\(words)\""))])
            let base = isBooks ? "\(world.config.bookhiveURL)/xrpc/buzz.bookhive.searchBooks" : "\(world.config.wikidataSparqlURL)"
            let answer = try await world.transport.send(HTTPRequest(method: .GET, url: #require(URL(string: "\(base)?\(query)"))))
            #expect(PreviewRig.sha(PreviewRig.canonical(try answer.json())) == search["body"]?.stringValue, "\(words)")
        }
    }

    // MARK: The app's own services over it

    private struct Services {
        let world: PreviewWorld
        let hosts: HostSettings
        let db: AppViewClient?
        let identity: IdentityResolver
        let bsky: BskyService
        let levels: LevelingService
        let feed: FeedService

        init(_ arguments: PreviewArguments) throws {
            world = try PreviewRig.world(arguments)
            hosts = HostSettings(kv: world.kv)
            db = AppViewClient(config: world.config, transport: world.transport, sleep: { _ in })
            identity = IdentityResolver(hosts: hosts, transport: world.transport)
            bsky = BskyService(appView: PublicAppView(hosts: hosts, transport: world.transport))
            levels = LevelingService(db: db)
            feed = FeedService(db: db, bsky: bsky, levels: levels, levelCache: UserLevelCache())
        }
    }

    private static let me = "did:plc:preview7harness7fixturez", mira = "did:plc:preview7friend7mira"

    @Test func everyoneElseIsThere() async throws {
        let s = try Services(PreviewArguments(social: true))
        let everyone = await s.feed.loadGlobalFeed(viewerDid: Self.me)
        #expect(everyone.count > 20)
        let following = await s.feed.loadFollowingFeed(did: Self.me)
        #expect(following.followingCount == 3 && !following.items.isEmpty)
        #expect(await !s.feed.loadUserFeed(did: Self.mira, viewerDid: Self.me).isEmpty)
        #expect(await s.feed.loadFollowCounts(Self.mira).followers > 0)
        #expect(await !s.levels.loadLeaderboard().isEmpty)
        #expect(await s.levels.loadLevel(Self.mira) != nil)
        #expect(try await !DiscoveryService(db: s.db).loadDiscoverTrackers().items.isEmpty)
        let notified = await NotificationService(db: s.db, feed: s.feed).loadNotificationsResult(did: Self.me, localOutgoing: false)
        #expect(notified.ok && !notified.items.isEmpty)
        #expect(await s.bsky.searchActorsTypeahead("mira").contains { $0.did == Self.mira })
        #expect(await s.bsky.getProfiles([Self.mira])[Self.mira]?.handle == "miraokafor.bsky.social")
        #expect(await FriendsService(appView: PublicAppView(hosts: s.hosts, transport: s.world.transport), db: s.db)
            .loadBskyFollows(did: Self.me).follows.count == 2)
        #expect(try await ReportService(config: s.world.config, transport: s.world.transport)
            .submitReport(token: s.world.tokens.token(for: Self.me), subject: ReportSubject(type: .account, did: Self.mira), reason: "spam")["id"] == "preview-report")
    }

    @Test func withoutSocialNobodyElseIs() async throws {
        let s = try Services(PreviewArguments())
        #expect(s.db == nil && !s.world.config.appViewConfigured)
        #expect(await s.bsky.searchActorsTypeahead("mira").isEmpty)
    }

    @Test func theAppViewKnowsNobodyOrFails() async throws {
        for mode in [PreviewArguments.AppViewMode.empty, .error] {
            let s = try Services(PreviewArguments(social: true, appView: mode))
            let failures = Counter()
            #expect(await s.feed.loadGlobalFeed(viewerDid: Self.me, onError: { _ in failures.add() }).isEmpty)
            #expect((failures.count > 0) == (mode == .error))
            #expect(await NotificationService(db: s.db, feed: s.feed).loadNotificationsResult(did: Self.me, localOutgoing: false).ok == (mode == .empty))
        }
    }

    private final class Counter: Sendable {
        private let n = Mutex(0)
        var count: Int { n.withLock { $0 } }
        func add() { n.withLock { $0 += 1 } }
    }

    @Test func theAppViewHolds() async throws {
        let s = try Services(PreviewArguments(social: true, appView: .hold))
        let feed = s.feed
        #expect(await PreviewRun.isHeld { _ = await feed.loadGlobalFeed(viewerDid: Self.me) })
        // Everything that isn't the AppView answers.
        #expect(await s.bsky.getProfiles([Self.mira])[Self.mira] != nil)
    }

    @Test func oneReadOfOneHostGoesWrong() async throws {
        let s = try Services(PreviewArguments(social: true, host: .init(mode: .error, who: "mira", method: "com.atproto.repo.listRecords")))
        let number = TrackerCollection.number.nsid
        func list(_ did: String) async throws -> JSONObject { try await s.identity.listRecordsFromPds(pdsEndpoint: PreviewTransport.pds, did: did, collection: number) }
        await #expect(throws: (any Error).self) { try await list(Self.mira) }
        let run = try #require(try await list("did:plc:preview7friend7jonas")["records"]?.arrayValue?.first?.objectValue?["uri"]?.stringValue)
        #expect(run.contains("jonas"))
        // Her records still answer one by one.
        let hers = try #require(s.world.services.records(did: Self.mira, collection: number).first)
        #expect(try await s.identity.getRecordFromPds(Self.mira, collection: number, rkey: hers.rkey).value == hers.value)

        let held = try Services(PreviewArguments(social: true, host: .init(mode: .hold, who: "alex")))
        let identity = held.identity
        #expect(await PreviewRun.isHeld { _ = try await identity.listRecordsFromPds(pdsEndpoint: PreviewTransport.pds, did: Self.me, collection: number) })
    }

    @Test func aHeldReadEndsWhenItIsGivenUp() async throws {
        let transport = try PreviewRig.world(PreviewArguments(booting: true)).transport
        let url = try #require(URL(string: "\(PreviewTransport.backend)/oauth/session"))
        let asking = Task { try await transport.send(HTTPRequest(method: .GET, url: url)) }
        try await Task.sleep(for: .milliseconds(30))
        asking.cancel()
        await #expect(throws: CancellationError.self) { try await asking.value }
    }

    @Test func noHostIsARealOne() async throws {
        let world = try PreviewRig.world(PreviewArguments(social: true))
        for url in [world.config.backendURL, world.config.supabaseURL, world.config.webAppURL] {
            #expect(url?.host()?.hasSuffix(".test") == true)
        }
        // One it doesn't know is answered as the harness answers it: with nothing.
        let answer = try await world.transport.send(HTTPRequest(method: .POST, url: #require(URL(string: "https://somewhere.example.com/v1/collect")), body: Data("{}".utf8)))
        #expect(answer.ok && answer.body == Data("{}".utf8))
        // And no file of these names the system's own way out.
        let sources = try #require(SourceLintTests.sourcesDirectory()).appendingPathComponent("TrackerKit/Store/Preview")
        for file in try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil) {
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(!text.contains("URLSession"), "\(file.lastPathComponent)")
            #expect(text.contains("\n#if DEBUG\n") && text.hasSuffix("#endif\n"), "\(file.lastPathComponent)")
        }
    }
}
