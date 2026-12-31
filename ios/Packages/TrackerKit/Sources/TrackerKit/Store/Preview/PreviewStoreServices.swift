// A host kept in memory (docs/ios/port/00-conventions.md §3.15): the store's
// network for previews, and what the tests' `FakeStoreServices` is built on.
// It keeps every account's public records and its records in spaces, answers
// every read from them, and takes every write. A preview launch's
// (`PreviewWorld`) shares its records with `PreviewTransport`, and goes wrong
// when the launch asks it to.

#if DEBUG
import Foundation

public final class PreviewStoreServices: StoreServices {
    private typealias Repo = PreviewHost.Repo

    private let host: PreviewHost
    private let clock: any StoreClock
    /// Who a handle belongs to.
    private let handles: [String: String]
    /// What the AppView says of who uses this app; nil when it can't.
    private let here: @Sendable ([String]) -> [String]?

    /// - Parameters:
    ///   - clock: which local day a record falls on, for a connection's preview.
    ///   - here: `accountsHere`'s answer; there is no AppView without one.
    public convenience init(clock: any StoreClock, handles: [String: String] = [:],
                            here: @escaping @Sendable ([String]) -> [String]? = { _ in nil }) {
        self.init(host: PreviewHost(ids: PreviewIDSource(now: clock.now())), clock: clock, handles: handles, here: here)
    }

    init(host: PreviewHost, clock: any StoreClock, handles: [String: String], here: @escaping @Sendable ([String]) -> [String]?) {
        self.host = host
        self.clock = clock
        self.handles = handles
        self.here = here
    }

    /// Puts every record a snapshot holds on the host, as the account `did`
    /// wrote them: a form's row as its public entry, with its private part in
    /// the personal space.
    public func add(_ snapshot: StoreSnapshot, did: String) {
        let slices = snapshot.slices
        var records = slices.trackers + slices.entriesByTracker.values.flatMap(\.self)
        for slice in ListSlice.allCases { records += slices[slice] }
        records += SingletonSlice.allCases.compactMap { slices[$0] }
        for record in records {
            let value = record.part == nil ? record.value : FieldPrivacy.publicValue(of: record) ?? record.value
            host.put(value, in: Repo(did: did, space: record.spaceURI), record.collection, record.rkey)
        }
    }

    // MARK: What it holds

    /// Puts a record there as if another device had written it.
    public func put(_ record: JSONObject, did: String, collection: String, rkey: String, space: String? = nil) {
        host.put(record, in: Repo(did: did, space: space), collection, rkey)
    }

    public func remove(did: String, collection: String, rkey: String, space: String? = nil) {
        host.remove(Repo(did: did, space: space), collection, rkey)
    }

    /// One collection's records, the newest key first, as a host lists them.
    public func records(did: String, collection: String, space: String? = nil) -> [RepoRecord] {
        host.records(Repo(did: did, space: space), collection)
    }

    public func record(did: String, collection: String, rkey: String, space: String? = nil) -> RepoRecord? {
        host.record(Repo(did: did, space: space), collection, rkey)
    }

    // MARK: Reads

    /// No answer comes to a device that is offline.
    private func reach() throws {
        if host.isOffline { throw XRPCError(URLError(.notConnectedToInternet)) }
    }

    /// `records`, over the network: a launch may have its first load held, or
    /// failed.
    private func list(did: String, _ collection: String) async throws -> [RepoRecord] {
        try reach()
        switch host.firstLoad(of: collection, in: did) {
        case .answers: return records(did: did, collection: collection)
        case .fails: throw XRPCError(status: 503, code: "UpstreamFailure", message: PreviewHost.firstLoadFailure)
        case .holds: try await PreviewHost.hold()
        }
    }

    public func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord] {
        try await list(did: did, substrate.collection.nsid).newestFirst()
    }

    public func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]] {
        try await list(did: did, TrackerCollection.entry.nsid).byTracker { $0.value }
    }

    public func loadOwnCollection(did: String, collection: TrackerCollection) async throws -> [RepoRecord] {
        let held = try await list(did: did, collection.nsid)
        return collection == .checkin ? held.inOccurrenceOrder() : held.newestFirst()
    }

    public func loadSingleton(did: String, collection: TrackerCollection) async throws -> RepoRecord? {
        try reach()
        return record(did: did, collection: collection.nsid, rkey: singletonRkey)
    }

    public func loadBskyProfileRecord(did: String) async throws -> JSONObject? {
        try reach()
        switch host.faults.bskyProfile {
        case .hold: try await PreviewHost.hold()
        case .error: throw XRPCError(status: 503, code: "UpstreamFailure", message: "The PDS did not answer (preview -bsky-profile error)")
        case nil: return record(did: did, collection: "app.bsky.actor.profile", rkey: singletonRkey)?.value
        }
    }

    public func getRecord(did: String, collection: String, rkey: String) async throws -> RepoRecord? {
        try reach()
        return record(did: did, collection: collection, rkey: rkey)
    }

    public func listForeignRecords(did: String, collection: String, maxPages: Int) async throws
        -> (records: [JSONValue], capped: Bool) {
        let held = try await list(did: did, collection).map { JSONValue.object($0.value) }
        let most = max(0, maxPages) * ConnectionService.page
        return (Array(held.prefix(most)), held.count > most)
    }

    public func previewConnection(did: String, connection: ConnectionConfig, scale: Int) async throws -> ConnectionPreview {
        let (values, capped) = try await listForeignRecords(did: did, collection: connection.collection ?? "",
                                                            maxPages: ConnectionService.defaultMaxPages)
        return ConnectionPreview(records: values.count,
                                 entries: Connections.deriveEntries(values, connection: connection, scale: scale, cal: clock.cal),
                                 capped: capped)
    }

    public func listRepoCollections(did: String) async -> [String]? {
        host.isOffline ? nil : host.collections(Repo(did: did, space: nil))
    }

    /// The fields of the newest record, in order of their names: a host's
    /// answer keeps the order they were written in, which memory doesn't.
    public func fetchSampleFields(did: String, collection: String) async -> SampleFields {
        guard let held = try? await list(did: did, collection) else { return SampleFields() }
        let sample = held.first.map { OrderedJSON(.object($0.value)) }
        return SampleFields(sample: sample, fields: Connections.flattenPaths(sample), count: held.count)
    }

    public func loadSpaceBundle(did: String, space: String) async -> SpaceBundle {
        func held(_ collection: TrackerCollection) -> [RepoRecord] {
            records(did: did, collection: collection.nsid, space: space)
        }
        let kept: [TrackerCollection] = [.entry, .folder, .challenge, .challengeParticipant, .entryPart, .folderPart]
        guard !host.isOffline else {
            return SpaceBundle(space: space, failed: (Substrate.order.map(\.collection) + kept).map(\.nsid))
        }
        return SpaceBundle(space: space, trackers: Substrate.order.flatMap { held($0.collection) },
                           entriesByTracker: held(.entry).byTracker { $0.value }, folders: held(.folder),
                           challenges: held(.challenge), participations: held(.challengeParticipant),
                           parts: held(.entryPart), folderParts: held(.folderPart))
    }

    public func resolveHandleToDid(_ handle: String) async throws -> String? {
        try reach()
        return handles[handle]
    }

    public func readBskyList(did: String, kind: BskyGraph.Kind) async throws -> [String] {
        try reach()
        return BskyGraph.subjects(of: records(did: did, collection: kind.nsid).map(\.value)).filter { $0 != did }
    }

    public func accountsHere(_ dids: [String]) async -> [String]? { host.isOffline ? nil : here(dids) }

    // MARK: Writes

    /// Neither put has a limit to speak of.
    @discardableResult
    public func putRecord(did: String, collection: String, rkey: String, record: JSONObject, swap: SwapRecord?) async throws -> RateLimit? {
        try reach()
        try host.put(record, in: Repo(did: did, space: nil), collection, rkey, swap: swap)
        return nil
    }

    public func deleteRecord(did: String, collection: String, rkey: String) async throws {
        try reach()
        remove(did: did, collection: collection, rkey: rkey)
    }

    public func spaceGetRecord(space: String, did: String, collection: String, rkey: String) async throws -> RepoRecord? {
        try reach()
        return record(did: did, collection: collection, rkey: rkey, space: space)
    }

    @discardableResult
    public func spacePutRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws -> RateLimit? {
        try reach()
        put(record, did: did, collection: collection, rkey: rkey, space: space)
        return nil
    }

    public func spaceDeleteRecord(space: String, did: String, collection: String, rkey: String) async throws {
        try reach()
        remove(did: did, collection: collection, rkey: rkey, space: space)
    }

    /// Keeps the post's words. Its card and its mentions are the live
    /// service's.
    public func sendComposedPost(did: String, post: ComposedPost) async throws -> PostResult {
        try reach()
        let collection = "app.bsky.feed.post", rkey = post.rkey ?? host.ids.tid()
        put(["$type": .string(collection), "text": .string(post.message), "createdAt": .string(ISOTime.string(clock.now()))],
            did: did, collection: collection, rkey: rkey)
        let held = record(did: did, collection: collection, rkey: rkey)
        return PostResult(uri: held?.uri ?? "", cid: held?.cid, rkey: rkey)
    }
}
#endif
