import Foundation
import Testing
@testable import TrackerKit

/// `LiveStoreServices` (03 §3.8; 00 §3.7, C-6), the store's network over
/// the repo services: each requirement reaches the service the JS store
/// calls, and the adapting the protocol asks for is done here (the orders
/// of `loadTrackers` and `loadOwnCollection`, `getRecord`'s not-found as
/// nil). 03 gives it no vectors; the cases are the protocol's words, over
/// a repo kept in memory (`FakeRepoAgent`) and a scripted transport for
/// the public AppView.
extension TrackerServiceTests {
    struct LiveBench {
        let agent = FakeRepoAgent(did: TrackerServiceTests.did)
        /// The public AppView's and a post card's requests.
        let transport = MockTransport()
        let live: LiveStoreServices

        init(tids: [String] = []) throws {
            let config = AppConfig(backendURL: URL(string: "https://bff.test"), supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil)
            let client = BFFClient(config: config, transport: MockTransport(), tokens: InMemorySessionTokenStore(), kv: MemoryKeyValueStore(),
                                   isKnownOffline: { false })
            live = LiveStoreServices(agent: agent, client: client,
                                     identity: IdentityResolver(hosts: HostSettings(kv: MemoryKeyValueStore()), transport: transport),
                                     spaceCache: SpaceSupportCache(kv: MemoryKeyValueStore(), clock: TrackerServiceTests.clock),
                                     transport: transport, ids: SequenceIDSource(tids), clock: TrackerServiceTests.clock)
        }
    }

    /// Three records whose three orders all differ: as the fake lists them
    /// (the highest rkey first), `byNewest` and `byOccurrence`.
    static let liveValues: [(rkey: String, value: JSONObject)] = [
        ("3kaaaaaaaaaa2", ["createdAt": "2026-10-02T09:00:00.000Z", "date": "2026-10-03", "startedAt": "2026-10-03T08:00:00.000Z"]),
        ("3kaaaaaaaaab2", ["createdAt": "2026-10-03T09:00:00.000Z", "date": "2026-10-01", "startedAt": "2026-10-01T08:00:00.000Z"]),
        ("3kaaaaaaaaac2", ["createdAt": "2026-10-01T09:00:00.000Z", "date": "2026-10-02", "startedAt": "2026-10-02T08:00:00.000Z"]),
    ]
    static let listed = ["3kaaaaaaaaac2", "3kaaaaaaaaab2", "3kaaaaaaaaaa2"]
    static let newest = ["3kaaaaaaaaab2", "3kaaaaaaaaaa2", "3kaaaaaaaaac2"]
    static let occurrence = ["3kaaaaaaaaab2", "3kaaaaaaaaac2", "3kaaaaaaaaaa2"]

    @Test func liveServicesAreTheStoresServices() throws {
        let services: any StoreServices = try LiveBench().live
        #expect(services is LiveStoreServices)
    }

    /// loadTrackersOfKind answers the PDS's order; the protocol answers each
    /// substrate newest first, stable: two trackers with one stamp keep the
    /// PDS's order.
    @Test func liveTrackersComeNewestFirst() async throws {
        let bench = try LiveBench()
        for (rkey, value) in Self.liveValues { bench.agent.seed(value, collection: Self.number, rkey: rkey) }
        bench.agent.seed(["updatedAt": "2026-10-03T09:00:00.000Z", "createdAt": "2020-01-01T00:00:00.000Z"], collection: Self.number,
                         rkey: "3kaaaaaaaaad2")
        let raw = try await bench.live.trackers.loadTrackers(did: Self.did, substrate: .number).map(\.rkey)
        #expect(raw == ["3kaaaaaaaaad2"] + Self.listed)
        let sorted = try await bench.live.loadTrackers(did: Self.did, substrate: .number)
        #expect(sorted.map(\.rkey) == ["3kaaaaaaaaad2", "3kaaaaaaaaab2", "3kaaaaaaaaaa2", "3kaaaaaaaaac2"])
        #expect(sorted.allSatisfy { $0.substrate == .number && $0.collection == Self.number })
        #expect(try await bench.live.loadTrackers(did: Self.did, substrate: .time).isEmpty)
    }

    /// Each own collection the store reads comes in its JS loader's order:
    /// `byNewest`, and the check-in occurrences `byOccurrence`. A
    /// collection with no loader of its own is `byNewest`.
    @Test func liveCollectionsComeInTheirLoadersOrder() async throws {
        let bench = try LiveBench()
        let collections: [TrackerCollection] = [.folder, .challenge, .challengeParticipant, .follow, .like, .block, .dashboard, .dashboardWidget,
                                                .checkin, .comment, .entry]
        for collection in collections {
            for (rkey, value) in Self.liveValues { bench.agent.seed(value, collection: collection.nsid, rkey: rkey) }
        }
        for collection in collections {
            let raw = try await bench.live.trackers.loadOwnCollection(did: Self.did, collection: collection)
            #expect(raw.map(\.rkey) == Self.listed, "\(collection)")
            let read = try await bench.live.loadOwnCollection(did: Self.did, collection: collection)
            #expect(read.map(\.rkey) == (collection == .checkin ? Self.occurrence : Self.newest), "\(collection)")
            #expect(read.allSatisfy { $0.collection == collection.nsid && $0.uri == buildAtUri(did: Self.did, collection: collection.nsid, rkey: $0.rkey) })
        }
        bench.agent.failNext(Self.list, collection: TrackerCollection.folder.nsid, with: XRPCError(status: 503, code: nil, message: "later"))
        await #expect(throws: XRPCError(status: 503, code: nil, message: "later")) {
            _ = try await bench.live.loadOwnCollection(did: Self.did, collection: .folder)
        }
    }

    @Test func liveEntriesAndSingletons() async throws {
        let bench = try LiveBench()
        let tracker = buildAtUri(did: Self.did, collection: Self.number, rkey: "3ktrk")
        bench.agent.seed(["tracker": .string(tracker), "date": "2026-10-02", "createdAt": "2026-10-02T09:00:00.000Z"], collection: Self.entry,
                         rkey: "3kaaaaaaaaab2")
        bench.agent.seed(["tracker": .string(tracker), "date": "2026-10-01", "createdAt": "2026-10-01T09:00:00.000Z"], collection: Self.entry,
                         rkey: "3kaaaaaaaaaa2")
        bench.agent.seed(["date": "2026-10-01"], collection: Self.entry, rkey: "3kaaaaaaaaac2")
        let byTracker = try await bench.live.loadEntriesByTracker(did: Self.did)
        #expect(byTracker.keys.sorted() == [tracker] && byTracker[tracker]?.map(\.rkey) == ["3kaaaaaaaaaa2", "3kaaaaaaaaab2"])

        bench.agent.seed(["theme": "dark"], collection: TrackerCollection.preferences.nsid, rkey: "self")
        let preferences = try await bench.live.loadSingleton(did: Self.did, collection: .preferences)
        #expect(preferences?.value == ["theme": "dark"] && preferences?.rkey == "self")
        #expect(try await bench.live.loadSingleton(did: Self.did, collection: .progress) == nil)
        bench.agent.failNext(Self.get, collection: TrackerCollection.profile.nsid, with: XRPCError(status: 502, code: nil, message: "Bad gateway"))
        await #expect(throws: XRPCError(status: 502, code: nil, message: "Bad gateway")) {
            _ = try await bench.live.loadSingleton(did: Self.did, collection: .profile)
        }

        #expect(await bench.live.loadBskyProfileRecord(did: Self.did) == nil)
        bench.agent.seed(["displayName": "Alex"], collection: TrackerService.bskyProfileCollection, rkey: "self")
        #expect(await bench.live.loadBskyProfileRecord(did: Self.did) == ["displayName": "Alex"])
        bench.agent.failNext(Self.get, with: XRPCError(status: 500, code: nil, message: "busy"))
        #expect(await bench.live.loadBskyProfileRecord(did: Self.did) == nil)
    }

    /// The drain's and mergedOccurrence's raw calls: `getRecord`'s value
    /// (`{}` is one), nil when the PDS says the record is not there, and
    /// every other failure thrown as it came, for the drain to read.
    @Test func liveRawRepoCalls() async throws {
        let bench = try LiveBench()
        let checkin = TrackerCollection.checkin.nsid
        bench.agent.seed(["date": "2026-10-18", "answered": ["a"]], collection: checkin, rkey: "evening-2026-10-18-1")
        bench.agent.seed([:], collection: checkin, rkey: "empty")
        #expect(try await bench.live.getRecord(did: Self.did, collection: checkin, rkey: "evening-2026-10-18-1") == ["date": "2026-10-18", "answered": ["a"]])
        #expect(try await bench.live.getRecord(did: Self.did, collection: checkin, rkey: "empty") == [:])
        #expect(try await bench.live.getRecord(did: Self.did, collection: checkin, rkey: "missing") == nil)
        bench.agent.failNext(Self.get, with: XRPCError(status: 404, code: nil, message: "Not Found"))
        #expect(try await bench.live.getRecord(did: Self.did, collection: checkin, rkey: "evening-2026-10-18-1") == nil)
        for error in [XRPCError(status: 503, code: nil, message: "later"), XRPCError(status: nil, code: nil, message: "fetch failed"),
                      XRPCError(status: 400, code: "InvalidRequest", message: "bad")] {
            bench.agent.failNext(Self.get, with: error)
            await #expect(throws: error) {
                _ = try await bench.live.getRecord(did: Self.did, collection: checkin, rkey: "evening-2026-10-18-1")
            }
        }

        bench.agent.clearCalls()
        try await bench.live.putRecord(did: Self.did, collection: Self.number, rkey: "3kput", record: ["name": "Run"])
        try await bench.live.deleteRecord(did: Self.did, collection: checkin, rkey: "empty")
        let space = "at://did:plc:x/space/to.atpota.tracker.personal/self"
        try await bench.live.spacePutRecord(space: space, did: Self.did, collection: Self.number, rkey: "3kspace", record: ["name": "Quiet"])
        #expect(bench.agent.record(collection: Self.number, rkey: "3kspace", space: space) == ["name": "Quiet"])
        try await bench.live.spaceDeleteRecord(space: space, did: Self.did, collection: Self.number, rkey: "3kspace")
        #expect(bench.agent.calls.map(\.nsid) == [Self.put, "com.atproto.repo.deleteRecord", "com.atproto.space.putRecord",
                                                  "com.atproto.space.deleteRecord"])
        #expect(bench.agent.calls.map(\.input) == [
            ["repo": .string(Self.did), "collection": .string(Self.number), "rkey": "3kput", "record": ["name": "Run"]],
            ["repo": .string(Self.did), "collection": .string(checkin), "rkey": "empty"],
            ["space": .string(space), "repo": .string(Self.did), "collection": .string(Self.number), "rkey": "3kspace", "record": ["name": "Quiet"]],
            ["space": .string(space), "repo": .string(Self.did), "collection": .string(Self.number), "rkey": "3kspace"],
        ])
        #expect(bench.agent.record(collection: Self.number, rkey: "3kput") == ["name": "Run"])
        #expect(bench.agent.record(collection: checkin, rkey: "empty") == nil)
        #expect(bench.agent.record(collection: Self.number, rkey: "3kspace", space: space) == nil)

        let refused = XRPCError(status: 400, code: "InvalidSwap", message: "swap")
        bench.agent.failNext(Self.put, with: refused)
        await #expect(throws: refused) { try await bench.live.putRecord(did: Self.did, collection: Self.number, rkey: "3kput", record: [:]) }
        bench.agent.failNext("com.atproto.space.deleteRecord", with: refused)
        await #expect(throws: refused) { try await bench.live.spaceDeleteRecord(space: space, did: Self.did, collection: Self.number, rkey: "x") }
    }

    /// The connection reads answer what `ConnectionService` answers.
    @Test func liveConnectionReads() async throws {
        let bench = try LiveBench()
        let posts = "app.bsky.feed.post"
        bench.agent.seed(["text": "a", "createdAt": "2026-10-17T09:00:00.000Z"], collection: posts, rkey: "3kaaaaaaaaaa2")
        bench.agent.seed(["text": "b", "createdAt": "2026-10-18T09:00:00.000Z"], collection: posts, rkey: "3kaaaaaaaaab2")
        let listed = try await bench.live.listForeignRecords(did: Self.did, collection: posts, maxPages: 40)
        let direct = try await bench.live.connections.listForeignRecords(did: Self.did, collection: posts, maxPages: 40)
        #expect(listed.records == direct.records && listed.capped == direct.capped && listed.records.count == 2)
        // `maxPages` reaches the service: with a cursor on every page, one page stops with more to read.
        bench.agent.cursors = .always
        let onePage = try await bench.live.listForeignRecords(did: Self.did, collection: posts, maxPages: 1)
        #expect(onePage.records.count == 2 && onePage.capped)
        let twoPages = try await bench.live.listForeignRecords(did: Self.did, collection: posts, maxPages: 2)
        #expect(twoPages.records.count == 2 && !twoPages.capped)
        bench.agent.cursors = .whenMore
        #expect(await bench.live.listRepoCollections(did: Self.did) == [posts])
        let connection = ConnectionConfig(raw: ["collection": .string(posts), "metric": "count"])
        let preview = try await bench.live.previewConnection(did: Self.did, connection: connection, scale: 0)
        let previewed = try await bench.live.connections.previewConnection(did: Self.did, connection: connection, scale: 0)
        #expect(preview == previewed && preview.records == 2 && preview.entries.count == 2)
        let fields = await bench.live.fetchSampleFields(did: Self.did, collection: posts)
        let sampled = await bench.live.connections.fetchSampleFields(did: Self.did, collection: posts)
        #expect(fields == sampled && fields.count == 2 && !fields.fields.isEmpty)
    }

    /// A space's bundle is `SpaceService`'s, never thrown: a failed read
    /// is named in `failed`.
    @Test func liveSpaceBundle() async throws {
        let bench = try LiveBench()
        let space = "at://did:plc:x/space/to.atpota.tracker.personal/self"
        bench.agent.seed(["name": "Quiet", "createdAt": "2026-10-18T09:00:00.000Z"], collection: Self.number, rkey: "3kq", space: space)
        bench.agent.failNext("com.atproto.space.listRecords", collection: TrackerCollection.folder.nsid,
                             with: XRPCError(status: 500, code: nil, message: "busy"))
        let bundle = await bench.live.loadSpaceBundle(did: Self.did, space: space)
        #expect(bundle.space == space && bundle.trackers.map(\.rkey) == ["3kq"] && bundle.trackers.first?.space == space)
        #expect(bundle.failed == [TrackerCollection.folder.nsid])
    }

    /// A post goes up through `PostService`, at a key of the ids handed in.
    @Test func livePost() async throws {
        let bench = try LiveBench(tids: ["3kpost"])
        let result = try await bench.live.sendComposedPost(did: Self.did, post: ComposedPost(message: "  Ran 5 km  "))
        #expect(result.rkey == "3kpost" && result.uri == "at://did:plc:x/app.bsky.feed.post/3kpost")
        let record = bench.agent.record(collection: PostService.collection, rkey: "3kpost")
        #expect(record?["text"] == "Ran 5 km" && record?["createdAt"] == .string(Self.stamp))
        #expect(bench.transport.requests.isEmpty)
    }

    /// A handle's DID from the public AppView; a handle no one has throws,
    /// as the JS does.
    @Test func liveHandleResolution() async throws {
        let bench = try LiveBench()
        bench.transport.enqueue(.json(200, ["did": "did:plc:mira"]))
        #expect(try await bench.live.resolveHandleToDid("mira.bsky.social") == "did:plc:mira")
        #expect(bench.transport.requests.map(\.url.absoluteString)
            == ["https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle?handle=mira.bsky.social"])
        bench.transport.enqueue(.json(400, ["error": "InvalidRequest", "message": "Unable to resolve handle"]))
        await #expect(throws: HTTPStatusError(status: 400, message: "Failed to resolve handle nobody.test: HTTP 400")) {
            _ = try await bench.live.resolveHandleToDid("nobody.test")
        }
        bench.transport.enqueue(.json(200, [:]))
        #expect(try await bench.live.resolveHandleToDid("none.test") == nil)
    }
}
