// A host kept in memory (docs/ios/port/00-conventions.md §3.15): the store's
// network for previews, and what the tests' `FakeStoreServices` is built on.
// It keeps every account's public records and its records in spaces, answers
// every read from them, and takes every write.

#if DEBUG
import Foundation
import Synchronization

public final class PreviewStoreServices: StoreServices {
    /// An account's repo: the public one, or its own in a space.
    private struct Repo: Hashable {
        var did: String
        var space: String?
    }

    private struct Host {
        var repos: [Repo: [String: [String: RepoRecord]]] = [:]
        var written = 0

        mutating func put(_ record: JSONObject, in repo: Repo, _ collection: String, _ rkey: String) {
            written += 1
            let uri = repo.space.flatMap {
                SpaceURI.buildRecord(spaceUri: $0, authorDid: repo.did, collection: collection, rkey: rkey)
            } ?? buildAtUri(did: repo.did, collection: collection, rkey: rkey)
            repos[repo, default: [:]][collection, default: [:]][rkey] =
                RepoRecord(uri: uri, rkey: rkey, cid: "cid\(written)", collection: collection, space: repo.space, value: record)
        }
    }

    private let host = Mutex(Host())
    private let clock: any StoreClock
    /// Who a handle belongs to.
    private let handles: [String: String]

    /// - Parameter clock: which local day a record falls on, for a connection's
    ///   preview.
    public init(clock: any StoreClock, handles: [String: String] = [:]) {
        self.clock = clock
        self.handles = handles
    }

    /// Puts every record a snapshot holds on the host, as the account `did`
    /// wrote them: a form's row as its public entry, with its private part in
    /// the personal space.
    public func add(_ snapshot: StoreSnapshot, did: String) {
        let slices = snapshot.slices
        var records = slices.trackers + slices.entriesByTracker.values.flatMap(\.self)
        for slice in ListSlice.allCases { records += slices[slice] }
        records += SingletonSlice.allCases.compactMap { slices[$0] }
        host.withLock { host in
            for record in records {
                let value = record.part == nil ? record.value : FieldPrivacy.publicValue(of: record) ?? record.value
                host.put(value, in: Repo(did: did, space: record.spaceURI), record.collection, record.rkey)
            }
        }
    }

    // MARK: What it holds

    /// Puts a record there as if another device had written it.
    public func put(_ record: JSONObject, did: String, collection: String, rkey: String, space: String? = nil) {
        host.withLock { $0.put(record, in: Repo(did: did, space: space), collection, rkey) }
    }

    public func remove(did: String, collection: String, rkey: String, space: String? = nil) {
        host.withLock { $0.repos[Repo(did: did, space: space)]?[collection]?[rkey] = nil }
    }

    /// One collection's records, the newest key first, as a host lists them.
    public func records(did: String, collection: String, space: String? = nil) -> [RepoRecord] {
        host.withLock { $0.repos[Repo(did: did, space: space)]?[collection] ?? [:] }.sorted { $0.key > $1.key }.map(\.value)
    }

    public func record(did: String, collection: String, rkey: String, space: String? = nil) -> RepoRecord? {
        host.withLock { $0.repos[Repo(did: did, space: space)]?[collection]?[rkey] }
    }

    // MARK: Reads

    public func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord] {
        records(did: did, collection: substrate.collection.nsid).newestFirst()
    }

    public func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]] {
        records(did: did, collection: TrackerCollection.entry.nsid).byTracker { $0.value }
    }

    public func loadOwnCollection(did: String, collection: TrackerCollection) async throws -> [RepoRecord] {
        let held = records(did: did, collection: collection.nsid)
        return collection == .checkin ? held.inOccurrenceOrder() : held.newestFirst()
    }

    public func loadSingleton(did: String, collection: TrackerCollection) async throws -> RepoRecord? {
        record(did: did, collection: collection.nsid, rkey: singletonRkey)
    }

    public func loadBskyProfileRecord(did: String) async -> JSONObject? {
        record(did: did, collection: "app.bsky.actor.profile", rkey: singletonRkey)?.value
    }

    public func getRecord(did: String, collection: String, rkey: String) async throws -> JSONObject? {
        record(did: did, collection: collection, rkey: rkey)?.value
    }

    public func listForeignRecords(did: String, collection: String, maxPages: Int) async throws
        -> (records: [JSONValue], capped: Bool) {
        let held = records(did: did, collection: collection).map { JSONValue.object($0.value) }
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
        host.withLock { $0.repos[Repo(did: did, space: nil)] ?? [:] }.filter { !$0.value.isEmpty }.keys.sorted()
    }

    /// The fields of the newest record, in order of their names: a host's
    /// answer keeps the order they were written in, which memory doesn't.
    public func fetchSampleFields(did: String, collection: String) async -> SampleFields {
        let held = records(did: did, collection: collection)
        let sample = held.first.map { OrderedJSON(.object($0.value)) }
        return SampleFields(sample: sample, fields: Connections.flattenPaths(sample), count: held.count)
    }

    public func loadSpaceBundle(did: String, space: String) async -> SpaceBundle {
        func held(_ collection: TrackerCollection) -> [RepoRecord] {
            records(did: did, collection: collection.nsid, space: space)
        }
        return SpaceBundle(space: space, trackers: Substrate.order.flatMap { held($0.collection) },
                           entriesByTracker: held(.entry).byTracker { $0.value }, folders: held(.folder),
                           challenges: held(.challenge), participations: held(.challengeParticipant),
                           parts: held(.entryPart), folderParts: held(.folderPart))
    }

    public func resolveHandleToDid(_ handle: String) async throws -> String? {
        handles[handle]
    }

    // MARK: Writes

    public func putRecord(did: String, collection: String, rkey: String, record: JSONObject) async throws {
        put(record, did: did, collection: collection, rkey: rkey)
    }

    public func deleteRecord(did: String, collection: String, rkey: String) async throws {
        remove(did: did, collection: collection, rkey: rkey)
    }

    public func spacePutRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws {
        put(record, did: did, collection: collection, rkey: rkey, space: space)
    }

    public func spaceDeleteRecord(space: String, did: String, collection: String, rkey: String) async throws {
        remove(did: did, collection: collection, rkey: rkey, space: space)
    }

    /// Keeps the post's words. Its card and its mentions are the live
    /// service's.
    public func sendComposedPost(did: String, post: ComposedPost) async throws -> PostResult {
        let collection = "app.bsky.feed.post", now = clock.now()
        let rkey = TID.encode(micros: UInt64(max(0, JSEpoch.ms(now))) * 1000 + UInt64(host.withLock { $0.written }), clockId: 0)
        put(["$type": .string(collection), "text": .string(post.message), "createdAt": .string(ISOTime.string(now))],
            did: did, collection: collection, rkey: rkey)
        let held = record(did: did, collection: collection, rkey: rkey)
        return PostResult(uri: held?.uri ?? "", cid: held?.cid, rkey: rkey)
    }
}
#endif
