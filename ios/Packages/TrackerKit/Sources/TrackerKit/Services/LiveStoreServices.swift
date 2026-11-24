import Foundation

// The store's network (00 §3.7, C-6; 03 §3.8): `StoreServices` answered by
// the repo services over the signed-in agent. trackerStore.js imports
// these modules and calls them with its module `agent` and `did`; here the
// store is handed this one value instead, and a test or a preview hands it
// `PreviewStoreServices`.
//
// Each requirement is the service call the JS store makes, with the
// adapting the protocol asks for done here, never in the services:
//
// - `loadTrackers`: `TrackerService.loadTrackers` is loadTrackersOfKind,
//   in the order the PDS listed them; the protocol answers each substrate
//   newest first. The store puts the six together and sorts them again
//   (loadAllTrackers), and both sorts are stable, so the order it ends with
//   is the JS's either way.
// - `loadOwnCollection`: `TrackerService.loadOwnCollection` is not sorted
//   (C-6). Here each collection is read through the JS loader of that
//   collection (loadFolders, loadChallenges, ..., loadCheckinRecords), and a
//   collection with no loader of its own is sorted `byNewest`, as the
//   protocol says.
// - `getRecord`, `putRecord`, the deletes and the space writes are the raw
//   calls the JS drain and `mergedOccurrence` make on the agent; the drain
//   needs only to know they went through.

/// The live `StoreServices`: every call through the repo services, which
/// share one agent.
public struct LiveStoreServices: StoreServices {
    public let trackers: TrackerService
    public let connections: ConnectionService
    /// Shared with the spaces store (one `SpaceSupportCache` for the app).
    public let spaces: SpaceService
    public let posts: PostService
    public let identity: IdentityResolver

    /// Over services made elsewhere. The raw repo calls go through
    /// `trackers.agent`.
    public init(trackers: TrackerService, connections: ConnectionService, spaces: SpaceService, posts: PostService,
                identity: IdentityResolver) {
        self.trackers = trackers
        self.connections = connections
        self.spaces = spaces
        self.posts = posts
        self.identity = identity
    }

    /// Every service over one agent: the app's is `client.agent`.
    ///
    /// - Parameters:
    ///   - client: the backend, for the reads across a space's members.
    ///   - spaceCache: the space probe's answer, one for the app.
    ///   - transport: where a post's card image is fetched from.
    ///   - ids: every new record key a service makes.
    ///   - clock: every timestamp a service writes, and the local day a
    ///     connection puts a record on.
    public init(agent: any RepoAgent, client: BFFClient, identity: IdentityResolver, spaceCache: SpaceSupportCache,
                transport: any HTTPTransport, ids: any IDSource, clock: any StoreClock) {
        self.init(trackers: TrackerService(agent: agent, ids: ids, clock: clock),
                  connections: ConnectionService(agent: agent, clock: clock),
                  spaces: SpaceService(agent: agent, client: client, cache: spaceCache, ids: ids, clock: clock),
                  posts: PostService(agent: agent, transport: transport, ids: ids, clock: clock),
                  identity: identity)
    }

    // MARK: trackerService.js

    /// loadTrackersOfKind, sorted newest first (`byNewest`, stable).
    public func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord] {
        try await trackers.loadTrackers(did: did, substrate: substrate).stableSorted(by: byNewest)
    }

    public func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]] {
        try await trackers.loadEntriesByTracker(did: did)
    }

    /// The collection read through its JS loader: `byNewest`, and a
    /// check-in occurrence `byOccurrence` (loadCheckinRecords). One with no
    /// loader of its own is sorted `byNewest`.
    public func loadOwnCollection(did: String, collection: TrackerCollection) async throws -> [RepoRecord] {
        switch collection {
        case .folder: try await trackers.loadFolders(did: did)
        case .challenge: try await trackers.loadChallenges(did: did)
        case .challengeParticipant: try await trackers.loadParticipations(did: did)
        case .follow: try await trackers.loadFollows(did: did)
        case .like: try await trackers.loadLikes(did: did)
        case .block: try await trackers.loadBlocks(did: did)
        case .dashboard: try await trackers.loadDashboards(did: did)
        case .dashboardWidget: try await trackers.loadDashboardWidgets(did: did)
        case .checkin: try await trackers.loadCheckinRecords(did: did)
        default: try await trackers.loadOwnCollection(did: did, collection: collection).stableSorted(by: byNewest)
        }
    }

    public func loadSingleton(did: String, collection: TrackerCollection) async throws -> RepoRecord? {
        try await trackers.loadSingleton(did: did, collection: collection)
    }

    public func loadBskyProfileRecord(did: String) async -> JSONObject? {
        await trackers.loadBskyProfileRecord(did: did)
    }

    // MARK: Raw repo I/O (the drain, mergedOccurrence)

    /// `agent.com.atproto.repo.getRecord(...)`'s value (`res?.data?.value || null`:
    /// `{}` is a value; one that is no object is none). nil when the PDS
    /// says the record is not there (`isRecordNotFound`); any other
    /// failure throws, for the drain to tell a retry from a refusal.
    public func getRecord(did: String, collection: String, rkey: String) async throws -> JSONObject? {
        do {
            return try await trackers.agent.getRecord(repo: did, collection: collection, rkey: rkey).value
        } catch {
            if isRecordNotFound(error) { return nil }
            throw error
        }
    }

    public func putRecord(did: String, collection: String, rkey: String, record: JSONObject) async throws {
        _ = try await trackers.agent.putRecord(repo: did, collection: collection, rkey: rkey, record: record)
    }

    public func deleteRecord(did: String, collection: String, rkey: String) async throws {
        try await trackers.agent.deleteRecord(repo: did, collection: collection, rkey: rkey)
    }

    public func spacePutRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws {
        _ = try await spaces.putSpaceRecord(space: space, did: did, collection: collection, rkey: rkey, record: record)
    }

    public func spaceDeleteRecord(space: String, did: String, collection: String, rkey: String) async throws {
        try await spaces.deleteSpaceRecord(space: space, did: did, collection: collection, rkey: rkey)
    }

    // MARK: connectionService.js

    public func listForeignRecords(did: String, collection: String, maxPages: Int) async throws -> (records: [JSONValue], capped: Bool) {
        try await connections.listForeignRecords(did: did, collection: collection, maxPages: maxPages)
    }

    public func previewConnection(did: String, connection: ConnectionConfig, scale: Int) async throws -> ConnectionPreview {
        try await connections.previewConnection(did: did, connection: connection, scale: scale)
    }

    public func listRepoCollections(did: String) async -> [String]? {
        await connections.listRepoCollections(did: did)
    }

    public func fetchSampleFields(did: String, collection: String) async -> SampleFields {
        await connections.fetchSampleFields(did: did, collection: collection)
    }

    // MARK: spaceService.js

    public func loadSpaceBundle(did: String, space: String) async -> SpaceBundle {
        await spaces.loadSpaceBundle(did: did, space: space)
    }

    // MARK: postService.js

    public func sendComposedPost(did: String, post: ComposedPost) async throws -> PostResult {
        try await posts.sendComposedPost(did: did, post: post)
    }

    // MARK: didResolver.js

    /// The handle's DID, from the public AppView; nil when the answer
    /// names none. A handle no one has throws (an `HTTPStatusError` of
    /// 400), as the JS does; the store reads either as no referrer.
    public func resolveHandleToDid(_ handle: String) async throws -> String? {
        try await identity.resolveHandleToDid(handle)
    }
}
