// The store's network (docs/ios/port/00-conventions.md §3.7; 03-services.md
// §3.8; 02-store.md §3.3): `StoreServices` over the services and the signed-in
// client.
//
// Every call goes as the account it names (C-128): a load or a pass of an
// account just left can still be under way after the client has moved on. Its
// write must land in its own repo or not go at all, and what it reads, its
// private spaces above all, is no business of the next account's host.
//
// The account's own public records are read straight from its host where the
// session has said where that is (`BFFClient.ownReads`): a load's through one
// reader for all of them (`forOneLoad`), another app's through one a listing.

import Foundation

public struct LiveStoreServices: StoreServices {
    private let client: BFFClient
    private let spaces: SpaceService
    private let identity: IdentityResolver
    private let graph: BskyGraphService
    private let transport: any HTTPTransport
    private let ids: any IDSource
    private let clock: any StoreClock
    /// What answers the reads of one load, and whose it is.
    private var reads: (did: String, agent: any RepoAgent)?

    /// - Parameters:
    ///   - db: nil with no AppView.
    ///   - transport: fetches a post's card picture.
    public init(client: BFFClient, spaces: SpaceService, identity: IdentityResolver, db: AppViewClient?, transport: any HTTPTransport,
                ids: any IDSource, clock: any StoreClock) {
        self.client = client
        self.spaces = spaces
        self.identity = identity
        graph = BskyGraphService(identity: identity, db: db)
        self.transport = transport
        self.ids = ids
        self.clock = clock
    }

    /// The store reads one error: anything that isn't an answer has no status,
    /// so a queued write waits (a call given up on included).
    private func answered<T>(_ call: () async throws -> T) async throws -> T {
        do {
            return try await call()
        } catch {
            throw XRPCError(error)
        }
    }

    public func sessionStands(did: String) async -> Bool { await client.settled(as: did) }

    private func trackers(of did: String) -> TrackerService {
        TrackerService(agent: reads.flatMap { $0.did == did ? $0.agent : nil } ?? client.agent(as: did), ids: ids, clock: clock)
    }
    private func connections(of did: String) -> ConnectionService { ConnectionService(agent: client.agent(as: did), clock: clock) }

    public func forOneLoad(of did: String) async -> OneLoad {
        guard let reader = await client.ownReads(of: did) as? OwnRepoReader else { return OneLoad(services: self) }
        var services = self
        services.reads = (did, reader)
        return OneLoad(services: services, stands: reader.stands)
    }

    // MARK: Reads

    public func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord] {
        try await answered { try await trackers(of: did).loadNewest(did, substrate.collection) }
    }

    public func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]] {
        try await answered { try await trackers(of: did).loadEntriesByTracker(did: did) }
    }

    public func loadOwnCollection(did: String, collection: TrackerCollection) async throws -> [RepoRecord] {
        try await answered {
            let trackers = trackers(of: did)
            return collection == .checkin ? try await trackers.loadCheckinRecords(did: did) : try await trackers.loadNewest(did, collection)
        }
    }

    public func loadCheckinRecords(did: String, setup: @escaping @Sendable () async -> JSONObject?) async throws -> [RepoRecord] {
        try await answered { try await trackers(of: did).loadCheckinRecords(did: did, setup: setup) }
    }

    public func loadSingleton(did: String, collection: TrackerCollection) async throws -> RepoRecord? {
        try await answered { try await trackers(of: did).loadSingleton(did: did, collection: collection.nsid) }
    }

    public func loadBskyProfileRecord(did: String) async throws -> JSONObject? {
        try await answered { try await trackers(of: did).loadBskyProfileRecord(did: did) }
    }

    public func getRecord(did: String, collection: String, rkey: String) async throws -> RepoRecord? {
        try await answered {
            do {
                let held = try await client.agent(as: did).getRecord(repo: did, collection: collection, rkey: rkey)
                return held.value.map {
                    RepoRecord(uri: held.uri ?? buildAtUri(did: did, collection: collection, rkey: rkey), rkey: rkey,
                               cid: held.cid, collection: collection, value: $0)
                }
            } catch where isRecordNotFound(error) {
                return nil
            }
        }
    }

    public func listForeignRecords(did: String, collection: String, maxPages: Int) async throws -> (records: [JSONValue], capped: Bool) {
        try await answered {
            try await ConnectionService(agent: client.ownReads(of: did), clock: clock)
                .listForeignRecords(did: did, collection: collection, maxPages: maxPages)
        }
    }

    public func previewConnection(did: String, connection: ConnectionConfig, scale: Int) async throws -> ConnectionPreview {
        try await answered {
            try await ConnectionService(agent: client.ownReads(of: did), clock: clock)
                .previewConnection(did: did, connection: connection, scale: scale)
        }
    }

    public func listRepoCollections(did: String) async -> [String]? {
        await connections(of: did).listRepoCollections(did: did)
    }

    public func fetchSampleFields(did: String, collection: String) async -> SampleFields {
        await connections(of: did).fetchSampleFields(did: did, collection: collection)
    }

    public func loadSpaceBundle(did: String, space: String) async -> SpaceBundle {
        await spaces.of(did).loadSpaceBundle(did: did, space: space)
    }

    public func resolveHandleToDid(_ handle: String) async throws -> String? {
        try await answered { try await identity.resolveHandleToDid(handle) }
    }

    public func readBskyList(did: String, kind: BskyGraph.Kind) async throws -> [String] {
        try await answered { try await graph.readList(did, kind) }
    }

    public func accountsHere(_ dids: [String]) async -> [String]? { await graph.accountsHere(dids) }

    // MARK: Writes

    @discardableResult
    public func putRecord(did: String, collection: String, rkey: String, record: JSONObject, swap: SwapRecord?) async throws -> RateLimit? {
        try await answered {
            try await client.agent(as: did).putRecord(repo: did, collection: collection, rkey: rkey, record: record, swap: swap).limit
        }
    }

    public func deleteRecord(did: String, collection: String, rkey: String) async throws {
        try await answered { try await client.agent(as: did).deleteRecord(repo: did, collection: collection, rkey: rkey) }
    }

    public func spaceGetRecord(space: String, did: String, collection: String, rkey: String) async throws -> RepoRecord? {
        try await answered {
            do {
                let held = try await client.agent(as: did).spaceGetRecord(space: space, repo: did, collection: collection, rkey: rkey)
                return held?["value"]?.objectValue.map {
                    RepoRecord(uri: SpaceURI.buildRecord(spaceUri: space, authorDid: did, collection: collection, rkey: rkey) ?? "", rkey: rkey,
                               cid: held?["cid"]?.stringValue, collection: collection, value: $0)
                }
            } catch where isRecordNotFound(error) {
                return nil
            }
        }
    }

    @discardableResult
    public func spacePutRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws -> RateLimit? {
        try await answered {
            try await client.agent(as: did).limitedSpacePut(space: space, repo: did, collection: collection, rkey: rkey, record: record).limit
        }
    }

    public func spaceDeleteRecord(space: String, did: String, collection: String, rkey: String) async throws {
        try await answered { try await client.agent(as: did).spaceDeleteRecord(space: space, repo: did, collection: collection, rkey: rkey) }
    }

    /// The post, and the upload of its card's picture.
    public func sendComposedPost(did: String, post: ComposedPost) async throws -> PostResult {
        let posts = PostService(agent: client.agent(as: did), transport: transport, ids: ids, clock: clock)
        return try await answered { try await posts.sendComposedPost(did: did, post: post) }
    }
}
