#if DEBUG
import Foundation
import Synchronization

// A `StoreServices` with no network, for previews and the tests (00 §3.15,
// §4.1; DEBUG only, so the Release build has none of it).
//
// It answers from records it holds, as a PDS would: what it was seeded with
// (a preview fixture's snapshot, a test's records) and what the store has
// written since. Every call is recorded, and a test can make a call fail
// (`fail(_:with:times:)`, an `XRPCError` with the status and the code the
// BFF would give), give the drain's next writes their answers in order
// (`script(writes:)`, as check-shell.mjs's fake agent does), or hold a call
// in flight until it lets it go (`hold(_:)`).
// `Tests/TrackerKitTests/Support/FakeStoreServices` is built on it.
//
// What it does not do: page (every read is one answer), or check a record
// against its lexicon. A write is taken as it is.

/// An account's repo, its spaces' repos and a few other answers, in
/// memory.
public final class PreviewStoreServices: StoreServices {
    // MARK: Calls

    /// One call, as it was made.
    public struct Request: Sendable, Hashable {
        /// Which call: the `StoreServices` requirement's name.
        public enum Kind: String, Sendable, Hashable, CaseIterable {
            case loadTrackers, loadEntriesByTracker, loadOwnCollection, loadSingleton, loadBskyProfileRecord
            case getRecord, putRecord, deleteRecord, spacePutRecord, spaceDeleteRecord
            case listForeignRecords, previewConnection, listRepoCollections, fetchSampleFields
            case loadSpaceBundle, sendComposedPost, resolveHandleToDid

            /// A write to a repo: what the drain makes.
            public var isWrite: Bool {
                switch self {
                case .putRecord, .deleteRecord, .spacePutRecord, .spaceDeleteRecord: true
                default: false
                }
            }
        }

        public var kind: Kind
        public var did: String?
        /// The NSID read or written. For `loadSpaceBundle` with a rule, the
        /// collection of the bundle being read (see `fail`).
        public var collection: String?
        public var rkey: String?
        /// The bare space URI of a space call.
        public var space: String?
        /// What a put writes.
        public var record: JSONObject?
        /// The handle `resolveHandleToDid` was asked about.
        public var handle: String?

        public init(kind: Kind, did: String? = nil, collection: String? = nil, rkey: String? = nil, space: String? = nil,
                    record: JSONObject? = nil, handle: String? = nil) {
            self.kind = kind
            self.did = did
            self.collection = collection
            self.rkey = rkey
            self.space = space
            self.record = record
            self.handle = handle
        }
    }

    /// Which calls a rule is for: a call matches when every part given
    /// matches it.
    public struct Match: Sendable, Hashable {
        public var kinds: Set<Request.Kind>?
        public var collection: String?
        public var rkey: String?

        public init(kinds: Set<Request.Kind>? = nil, collection: String? = nil, rkey: String? = nil) {
            self.kinds = kinds
            self.collection = collection
            self.rkey = rkey
        }

        /// Every call.
        public static let any = Match()
        /// Every write the drain makes: puts and deletes, public or in a space.
        public static let writes = Match(kinds: Set(Request.Kind.allCases.filter(\.isWrite)))
        /// Every put, public or in a space.
        public static let puts = Match(kinds: [.putRecord, .spacePutRecord])
        /// Every delete, public or in a space.
        public static let deletes = Match(kinds: [.deleteRecord, .spaceDeleteRecord])

        /// One kind of call, of one collection and key when given.
        public static func call(_ kind: Request.Kind, collection: String? = nil, rkey: String? = nil) -> Match {
            Match(kinds: [kind], collection: collection, rkey: rkey)
        }

        /// A put of `collection` (at `rkey` when given), public or in a space.
        public static func put(_ collection: String, rkey: String? = nil) -> Match {
            Match(kinds: [.putRecord, .spacePutRecord], collection: collection, rkey: rkey)
        }

        public func matches(_ request: Request) -> Bool {
            if let kinds, !kinds.contains(request.kind) { return false }
            if let collection, request.collection.map({ JSText.utf8Equal($0, collection) }) != true { return false }
            if let rkey, request.rkey.map({ JSText.utf8Equal($0, rkey) }) != true { return false }
            return true
        }
    }

    /// A call held in flight: the first call that matched once the hold
    /// was made waits there until `release()` (it goes on as it would
    /// have) or `release(throwing:)` (it fails with that error; a call
    /// that never throws answers as it does for a failure).
    public final class Hold: Sendable {
        public let match: Match
        private let state = Mutex(HoldState())

        private struct HoldState {
            var request: Request?
            var outcome: Result<Void, any Error>?
            var waiting: CheckedContinuation<Void, any Error>?
            var watchers: [CheckedContinuation<Void, Never>] = []
        }

        init(match: Match) {
            self.match = match
        }

        /// The call it holds, once one has come.
        public var request: Request? {
            state.withLock { $0.request }
        }

        /// Waits until the held call has come.
        public func reached() async {
            await withCheckedContinuation { (watcher: CheckedContinuation<Void, Never>) in
                let come = state.withLock { held -> Bool in
                    if held.request != nil { return true }
                    held.watchers.append(watcher)
                    return false
                }
                if come { watcher.resume() }
            }
        }

        /// Lets the held call go on (or, released before it came, lets it
        /// through when it comes).
        public func release() {
            finish(.success(()))
        }

        /// Fails the held call with `error`.
        public func release(throwing error: any Error) {
            finish(.failure(error))
        }

        private func finish(_ outcome: Result<Void, any Error>) {
            let waiting = state.withLock { held -> CheckedContinuation<Void, any Error>? in
                guard held.outcome == nil else { return nil }
                held.outcome = outcome
                let waiting = held.waiting
                held.waiting = nil
                return waiting
            }
            waiting?.resume(with: outcome)
        }

        /// The held call's wait.
        func wait(_ request: Request) async throws {
            try await withCheckedThrowingContinuation { (call: CheckedContinuation<Void, any Error>) in
                let (outcome, watchers) = state.withLock { held -> (Result<Void, any Error>?, [CheckedContinuation<Void, Never>]) in
                    held.request = request
                    let watchers = held.watchers
                    held.watchers = []
                    if held.outcome == nil { held.waiting = call }
                    return (held.outcome, watchers)
                }
                for watcher in watchers { watcher.resume() }
                if let outcome { call.resume(with: outcome) }
            }
        }
    }

    // MARK: What it holds

    /// Where a record is: an account's repo, or that account's records in a
    /// space, and the collection.
    private struct Place: Hashable {
        var did: String
        var space: String?
        var collection: String
    }

    private struct Rule {
        var match: Match
        var error: any Error
        var left: Int?
    }

    private struct State {
        /// Each place's records, in the order they were first written (a
        /// record written again keeps its place).
        var records: [Place: [RepoRecord]] = [:]
        /// The collections of each account's public repo, in the order they
        /// were first written.
        var collections: [String: [String]] = [:]
        var rules: [Rule] = []
        /// The answers the next writes take: nil lands, an error fails.
        var script: [(any Error)?] = []
        var holds: [Hold] = []
        var calls: [Request] = []
        var handles: [String: String] = [:]
        var written = 0
    }

    private let state = Mutex(State())
    /// The zone a preview's connection puts a record's day in.
    public let cal: JSCalendar

    /// The NSID of the account's own Bluesky profile.
    public static let bskyProfileCollection = "app.bsky.actor.profile"
    /// The NSID a composed post is written to.
    public static let postCollection = "app.bsky.feed.post"

    /// Holds nothing; `cal` is the zone a connection preview reads days in.
    public init(cal: JSCalendar) {
        self.cal = cal
    }

    /// Holds `snapshot`'s records as `did`'s repo (and its spaces' records
    /// in their spaces): every slice, each entry, and the running clock as
    /// its `timer/self` record. The preview's account and the store's cold
    /// paint then agree.
    public convenience init(snapshot: StoreSnapshot, did: String, cal: JSCalendar) {
        self.init(cal: cal)
        var records = snapshot.trackers ?? []
        for (_, entries) in snapshot.entriesByTracker ?? [:] { records += entries }
        records += (snapshot.folders ?? []) + (snapshot.challenges ?? []) + (snapshot.participations ?? [])
        records += (snapshot.follows ?? []) + (snapshot.likes ?? []) + (snapshot.blocks ?? [])
        records += (snapshot.dashboards ?? []) + (snapshot.widgets ?? []) + (snapshot.checkinRecords ?? [])
        records += [snapshot.preferences, snapshot.progress, snapshot.referral, snapshot.profile, snapshot.checkins].compactMap { $0 }
        if let clock = snapshot.runningTimer {
            let collection = TrackerCollection.timer.nsid
            var value: JSONObject = ["$type": .string(collection), "tracker": .string(clock.trackerUri),
                                     "startedAt": .string(clock.startedAt), "createdAt": .string(clock.startedAt)]
            if let category = clock.category { value["category"] = .string(category) }
            if let note = clock.note { value["note"] = .string(note) }
            records.append(RepoRecord(uri: buildAtUri(did: did, collection: collection, rkey: "self"), rkey: "self",
                                      collection: collection, value: value))
        }
        seed(records, did: did)
    }

    // MARK: Setting it up

    /// Adds `records` to `did`'s repo, each in its own space when it has
    /// one, as they are (their `uri` and `cid` too). A record under a key
    /// already held replaces it.
    public func seed(_ records: [RepoRecord], did: String) {
        state.withLock { held in
            for record in records {
                Self.store(record, at: Place(did: did, space: record.spaceURI, collection: record.collection), in: &held)
            }
        }
    }

    /// `resolveHandleToDid(handle)` answers `did`.
    public func setHandle(_ handle: String, did: String) {
        state.withLock { $0.handles[handle] = did }
    }

    /// Every call that matches `match` fails with `error`: the next `times`
    /// of them, or all while the rule stands (nil). A call is checked
    /// against the rules in the order they were made, and the first that
    /// matches answers it.
    ///
    /// A call that never throws answers as it does for a failure: no
    /// profile, no collections, no sample. A read of a singleton or of
    /// one record that fails with "not found" (`XRPCError.isRecordNotFound`)
    /// answers nil, as the live services do. For `loadSpaceBundle`, a rule
    /// with a collection fails that collection of the bundle, and one
    /// without fails all of them.
    public func fail(_ match: Match, with error: any Error, times: Int? = nil) {
        state.withLock { $0.rules.append(Rule(match: match, error: error, left: times)) }
    }

    /// No call fails any more, and no write's answer is scripted.
    public func clearFailures() {
        state.withLock { held in
            held.rules.removeAll()
            held.script.removeAll()
        }
    }

    /// The next writes (puts and deletes, public or in a space) answer
    /// these, one each, in the order they are made: nil lands, an error
    /// fails. A scripted answer decides its write, whatever the rules say;
    /// past the end of the script the rules answer again. A held write
    /// takes its answer once it is let go.
    public func script(writes answers: [(any Error)?]) {
        state.withLock { $0.script = answers }
    }

    /// How many scripted answers are left.
    public var scriptedLeft: Int {
        state.withLock { $0.script.count }
    }

    /// The next call that matches `match` is held in flight until the
    /// returned hold lets it go. Holds come before failures.
    public func hold(_ match: Match) -> Hold {
        let hold = Hold(match: match)
        state.withLock { $0.holds.append(hold) }
        return hold
    }

    // MARK: Reading it back

    /// Every call made, in order.
    public var calls: [Request] {
        state.withLock { $0.calls }
    }

    /// The writes made, in order.
    public var writes: [Request] {
        calls.filter(\.kind.isWrite)
    }

    /// Forgets the calls made so far.
    public func clearCalls() {
        state.withLock { $0.calls.removeAll() }
    }

    /// What `did`'s repo (or its records in `space`) holds of `collection`,
    /// in the order the records were first written.
    public func records(did: String, collection: String, space: String? = nil) -> [RepoRecord] {
        state.withLock { $0.records[Place(did: did, space: space, collection: collection)] ?? [] }
    }

    // MARK: StoreServices

    public func loadTrackers(did: String, substrate: Substrate) async throws -> [RepoRecord] {
        let collection = substrate.collection.nsid
        try await answer(Request(kind: .loadTrackers, did: did, collection: collection))
        return records(did: did, collection: collection).stableSorted(by: byNewest)
    }

    public func loadEntriesByTracker(did: String) async throws -> [String: [RepoRecord]] {
        let collection = TrackerCollection.entry.nsid
        try await answer(Request(kind: .loadEntriesByTracker, did: did, collection: collection))
        var byTracker: [String: [RepoRecord]] = [:]
        for entry in records(did: did, collection: collection) {
            let tracker = entry.value["tracker"]
            guard jsTruthy(tracker) else { continue }
            byTracker[jsString(tracker), default: []].append(entry)
        }
        return byTracker.mapValues { $0.stableSorted(by: byEntryTime) }
    }

    public func loadOwnCollection(did: String, collection: TrackerCollection) async throws -> [RepoRecord] {
        try await answer(Request(kind: .loadOwnCollection, did: did, collection: collection.nsid))
        let list = records(did: did, collection: collection.nsid)
        return collection == .checkin ? list.stableSorted(by: byOccurrence) : list.stableSorted(by: byNewest)
    }

    public func loadSingleton(did: String, collection: TrackerCollection) async throws -> RepoRecord? {
        do {
            try await answer(Request(kind: .loadSingleton, did: did, collection: collection.nsid, rkey: "self"))
        } catch {
            if isRecordNotFound(error) { return nil }
            throw error
        }
        return records(did: did, collection: collection.nsid).first { JSText.utf8Equal($0.rkey, "self") }
    }

    public func loadBskyProfileRecord(did: String) async -> JSONObject? {
        do {
            try await answer(Request(kind: .loadBskyProfileRecord, did: did, collection: Self.bskyProfileCollection, rkey: "self"))
        } catch {
            return nil
        }
        return records(did: did, collection: Self.bskyProfileCollection).first { JSText.utf8Equal($0.rkey, "self") }?.value
    }

    public func getRecord(did: String, collection: String, rkey: String) async throws -> JSONObject? {
        do {
            try await answer(Request(kind: .getRecord, did: did, collection: collection, rkey: rkey))
        } catch {
            if isRecordNotFound(error) { return nil }
            throw error
        }
        return records(did: did, collection: collection).first { JSText.utf8Equal($0.rkey, rkey) }?.value
    }

    public func putRecord(did: String, collection: String, rkey: String, record: JSONObject) async throws {
        try await answer(Request(kind: .putRecord, did: did, collection: collection, rkey: rkey, record: record))
        put(record, did: did, space: nil, collection: collection, rkey: rkey)
    }

    public func deleteRecord(did: String, collection: String, rkey: String) async throws {
        try await answer(Request(kind: .deleteRecord, did: did, collection: collection, rkey: rkey))
        remove(did: did, space: nil, collection: collection, rkey: rkey)
    }

    public func spacePutRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws {
        try await answer(Request(kind: .spacePutRecord, did: did, collection: collection, rkey: rkey, space: space, record: record))
        put(record, did: did, space: space, collection: collection, rkey: rkey)
    }

    public func spaceDeleteRecord(space: String, did: String, collection: String, rkey: String) async throws {
        try await answer(Request(kind: .spaceDeleteRecord, did: did, collection: collection, rkey: rkey, space: space))
        remove(did: did, space: space, collection: collection, rkey: rkey)
    }

    public func listForeignRecords(did: String, collection: String, maxPages: Int) async throws -> (records: [JSONValue], capped: Bool) {
        try await answer(Request(kind: .listForeignRecords, did: did, collection: collection))
        return (records(did: did, collection: collection).map { .object($0.value) }, false)
    }

    public func previewConnection(did: String, connection: ConnectionConfig, scale: Int) async throws -> ConnectionPreview {
        let collection = jsTruthyText(connection.raw["collection"])
        try await answer(Request(kind: .previewConnection, did: did, collection: collection))
        guard let collection else { return ConnectionPreview(records: 0, entries: [], capped: false) }
        let values: [JSONValue] = records(did: did, collection: collection).map { .object($0.value) }
        return ConnectionPreview(records: values.count, entries: Connections.deriveEntries(values, connection, scale: scale, cal: cal),
                                 capped: false)
    }

    public func listRepoCollections(did: String) async -> [String]? {
        do {
            try await answer(Request(kind: .listRepoCollections, did: did))
        } catch {
            return nil
        }
        return state.withLock { $0.collections[did] ?? [] }
    }

    public func fetchSampleFields(did: String, collection: String) async -> SampleFields {
        do {
            try await answer(Request(kind: .fetchSampleFields, did: did, collection: collection))
        } catch {
            return SampleFields()
        }
        guard !collection.isEmpty else { return SampleFields() }
        let rows: [JSONValue] = records(did: did, collection: collection).prefix(ConnectionService.page).map { record in
            .object(["uri": .string(record.uri), "value": .object(record.value)])
        }
        return await ConnectionService.sampleFields(of: OrderedJSON(.object(["records": .array(rows)]))) ?? SampleFields()
    }

    /// The bundle's collections in the order spaceService.js reads them,
    /// which is the order `failed` names them in.
    private static let bundleCollections: [String] =
        SpaceMerge.spaceTrackerCollections + [TrackerCollection.entry, .folder, .challenge, .challengeParticipant].map(\.nsid)

    public func loadSpaceBundle(did: String, space: String) async -> SpaceBundle {
        var failed: [String] = []
        do {
            try await answer(Request(kind: .loadSpaceBundle, did: did, space: space))
        } catch {
            failed = Self.bundleCollections
        }
        if failed.isEmpty {
            for collection in Self.bundleCollections where failure(for: Request(kind: .loadSpaceBundle, did: did, collection: collection, space: space)) != nil {
                failed.append(collection)
            }
        }
        func read(_ collection: String) -> [RepoRecord] {
            failed.contains(collection) ? [] : records(did: did, collection: collection, space: space)
        }
        var entriesByTracker: [String: [RepoRecord]] = [:]
        for entry in read(TrackerCollection.entry.nsid) {
            let tracker = entry.value["tracker"]
            guard jsTruthy(tracker) else { continue }
            entriesByTracker[jsString(tracker), default: []].append(entry)
        }
        return SpaceBundle(
            space: space, trackers: SpaceMerge.spaceTrackerCollections.flatMap(read).stableSorted(by: byNewest),
            entriesByTracker: entriesByTracker.mapValues { $0.stableSorted(by: byEntryTime) },
            folders: read(TrackerCollection.folder.nsid).stableSorted(by: byNewest),
            challenges: read(TrackerCollection.challenge.nsid).stableSorted(by: byNewest),
            participations: read(TrackerCollection.challengeParticipant.nsid).stableSorted(by: byNewest), failed: failed)
    }

    public func sendComposedPost(did: String, post: ComposedPost) async throws -> PostResult {
        try await answer(Request(kind: .sendComposedPost, did: did, collection: Self.postCollection))
        let rkey = state.withLock { held -> String in
            held.written += 1
            return "3kpreview\(held.written)"
        }
        var record: JSONObject = ["$type": .string(Self.postCollection), "text": .string(post.message)]
        if let embed = post.embed { record["embed"] = .object(embed) }
        if let langs = post.langs { record["langs"] = .array(langs.map(JSONValue.string)) }
        put(record, did: did, space: nil, collection: Self.postCollection, rkey: rkey)
        let stored = records(did: did, collection: Self.postCollection).first { $0.rkey == rkey }
        return PostResult(uri: buildAtUri(did: did, collection: Self.postCollection, rkey: rkey), cid: stored?.cid, rkey: rkey)
    }

    public func resolveHandleToDid(_ handle: String) async throws -> String? {
        try await answer(Request(kind: .resolveHandleToDid, handle: handle))
        return state.withLock { $0.handles[handle] }
    }

    // MARK: Answering

    /// Records the call, waits while a hold has it, then throws the failure
    /// the script (for a write) or a rule gives it, if any.
    private func answer(_ request: Request) async throws {
        let hold = state.withLock { held -> Hold? in
            held.calls.append(request)
            guard let at = held.holds.firstIndex(where: { $0.match.matches(request) }) else { return nil }
            return held.holds.remove(at: at)
        }
        if let hold { try await hold.wait(request) }
        if request.kind.isWrite {
            let scripted = state.withLock { held -> (any Error)?? in held.script.isEmpty ? .none : .some(held.script.removeFirst()) }
            if case .some(let answer) = scripted {
                if let answer { throw answer }
                return
            }
        }
        if let error = failure(for: request) { throw error }
    }

    /// The first rule's error for `request`, counting one use of it.
    private func failure(for request: Request) -> (any Error)? {
        state.withLock { held -> (any Error)? in
            guard let at = held.rules.firstIndex(where: { $0.match.matches(request) }) else { return nil }
            let error = held.rules[at].error
            if let left = held.rules[at].left {
                if left <= 1 { held.rules.remove(at: at) } else { held.rules[at].left = left - 1 }
            }
            return error
        }
    }

    private func put(_ record: JSONObject, did: String, space: String?, collection: String, rkey: String) {
        state.withLock { held in
            held.written += 1
            let uri = space.flatMap { SpaceURI.buildRecord(spaceUri: $0, authorDid: did, collection: collection, rkey: rkey) }
                ?? buildAtUri(did: did, collection: collection, rkey: rkey)
            let stored = RepoRecord(uri: uri, rkey: rkey, cid: "bafypreview\(held.written)", collection: collection, space: space,
                                    value: record)
            Self.store(stored, at: Place(did: did, space: space, collection: collection), in: &held)
        }
    }

    private func remove(did: String, space: String?, collection: String, rkey: String) {
        state.withLock { held in
            held.records[Place(did: did, space: space, collection: collection)]?.removeAll { JSText.utf8Equal($0.rkey, rkey) }
        }
    }

    private static func store(_ record: RepoRecord, at place: Place, in held: inout State) {
        var list = held.records[place] ?? []
        if let at = list.firstIndex(where: { JSText.utf8Equal($0.rkey, record.rkey) }) {
            list[at] = record
        } else {
            list.append(record)
        }
        held.records[place] = list
        if place.space == nil, !(held.collections[place.did] ?? []).contains(place.collection) {
            held.collections[place.did, default: []].append(place.collection)
        }
    }
}
#endif
