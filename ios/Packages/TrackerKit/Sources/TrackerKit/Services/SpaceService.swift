import Foundation

// services/spaceService.js (03 §1.8, §2.8.2, §3.8): atproto Spaces, the
// permissioned data of proposal 0016 (alpha; docs/SPACES.md).
//
// Every call goes through the same agent the public repo calls use, so the
// way the app is signed in stays swappable: `com.atproto.space.*` for the
// account's own records in a space, `com.atproto.simplespace.*` for the
// spaces themselves. The one exception is a read across every member's
// repo (`readAcrossMembers`), which needs a credential only the backend
// holds and so goes through `BFFClient.readSpace` (03 §2.4.7).
//
// Most hosts do not serve spaces yet, so nothing may assume they do: ask
// `probeSupport` first, and keep to the public network when it says no.
//
// The answers are read as `AtprotoOutputs.swift` reads every answer (a row
// with no `rkey` and a member with no `did` are left out, a cursor that is
// not text ends the paging), and a read across members as
// `SpaceReadResult` reads one. The records the loaders answer are
// `RepoRecord`s, with `space` set and `value` `{}` where the host gave none
// or one that is no object, so the store can put them beside the public
// repo's (02 §2.10). `SpaceReadRecord` and `SpaceReadResult` are declared in
// `Net/BFF/BFFModels.swift`, `SpaceBundle` in `Store/Core/StoreTypes.swift`.
//
// Every record key comes from `ids` and every timestamp from `clock`, and
// the cached probe is aged against the clock the cache was handed (00 §3.8,
// C-31).

// MARK: - The probe

/// Why spaces are not supported (spaceService.js#probeSupport's `reason`):
/// the backend asked for no `space:` grant, or the host does not serve
/// spaces. `SpaceStore.Reason` has the same raw values.
public enum SpaceProbeReason: String, Sendable, Hashable {
    case backend, pds
}

/// What `probeSupport` found: `{ supported, reason, error? }`.
///
/// `reason` is nil when spaces work, and also when the probe got no answer
/// that says either way (offline, a 5xx, a lapsed session). Then `error`
/// is what the probe failed with, and nothing was cached.
public struct SpaceProbe: Sendable, Hashable {
    public var supported: Bool
    public var reason: SpaceProbeReason?
    public var error: XRPCError?

    public init(supported: Bool, reason: SpaceProbeReason? = nil, error: XRPCError? = nil) {
        self.supported = supported
        self.reason = reason
        self.error = error
    }
}

/// The probe's answer as the device keeps it: spaceService.js's module
/// `_supportCache` and the localStorage key `tracker-spaces-support`, whose
/// text is `{"v":<bool>,"at":<ms>}`.
///
/// A "yes" read from the device never expires: a host that served spaces
/// once is not going to stop, and if it does the calls fail and the app
/// falls back. A "no" read from the device holds for 24 hours, because hosts
/// are shipping spaces now. Once a value is in memory (read from the device
/// or set by a probe) it holds for as long as the cache does, "no" included;
/// only `reset()` forgets it.
///
/// One cache for the app, as the JS has one for the page: every
/// `SpaceService` is handed the same one.
public actor SpaceSupportCache {
    /// `SUPPORT_KEY`.
    public static let key = "tracker-spaces-support"
    /// `NO_TTL_MS`: how long a stored "no" holds, in milliseconds.
    public static let noTTL: Double = 24 * 60 * 60 * 1000

    private let kv: any KeyValueStore
    private let now: @Sendable () -> Date
    /// `_supportCache`: nil until read or set.
    private var memory: Bool?

    /// - Parameter now: the clock a stored "no" is aged against, and the
    ///   moment a stored answer is stamped with.
    public init(kv: any KeyValueStore, now: @escaping @Sendable () -> Date) {
        self.kv = kv
        self.now = now
    }

    /// The same, with a store clock's `now()`.
    public init(kv: any KeyValueStore, clock: any StoreClock) {
        self.init(kv: kv, now: { clock.now() })
    }

    /// `readCachedSupport`: the answer in memory, else the device's when it
    /// still holds (a `true`, or a `false` stamped less than 24 hours ago),
    /// which is then kept in memory. nil when there is none.
    ///
    /// The device's text is read with `TrackerJSON.decode`: not JSON, or
    /// not an object with `v` exactly `true` or `false`, is none. That
    /// reader is `JSON.parse` but for the differences 00 §3.1 keeps, two of
    /// which reach this text: a byte order mark at the start is skipped
    /// (the JS finds no JSON and asks the host), and nesting past
    /// `TrackerJSON.maxDepth` is none (the JS reads `v` all the same). Only
    /// `store(_:)` writes the text, `{"v":…,"at":…}`, so neither occurs on
    /// a device. `at` is read as
    /// `Date.now() - (raw.at || 0)` reads it: a missing or falsy stamp is
    /// 0, long ago; a numeric text counts as its number; anything that
    /// coerces to NaN is never fresh.
    public func cached() -> Bool? {
        if let memory { return memory }
        guard let text = kv.string(forKey: Self.key), !text.isEmpty,
              let raw = (try? TrackerJSON.decode(Data(text.utf8)))?.objectValue
        else { return nil }
        if raw["v"] == .bool(true) {
            memory = true
            return true
        }
        if raw["v"] == .bool(false) {
            let at = raw["at"]
            let age = JSTime.ms(now()) - jsNumber(jsTruthy(at) ? at : .int(0))
            if age < Self.noTTL {
                memory = false
                return false
            }
        }
        return nil
    }

    /// `cacheSupport`: keeps `value` in memory and on the device, stamped
    /// now (`JSON.stringify({ v, at: Date.now() })`).
    public func store(_ value: Bool) {
        memory = value
        kv.setString("{\"v\":\(value),\"at\":\(jsNumberString(JSTime.ms(now())))}", forKey: Self.key)
    }

    /// `resetSupportCache`: forgets the answer, in memory and on the device
    /// (after sign-out, or when the person asks to check again).
    public func reset() {
        memory = nil
        kv.setString(nil, forKey: Self.key)
    }
}

/// `UNSUPPORTED_CODES`: the error codes of a host that does not implement
/// spaces at all, as opposed to one that does and refused this request.
let unsupportedSpaceCodes: Set<String> = ["MethodNotImplemented", "InvalidRequest", "XRPCNotSupported", "NotImplemented"]

/// spaceService.js#looksUnsupported: whether a failed call says the host
/// does not serve spaces. A 404 or a 501, a code of `unsupportedSpaceCodes`,
/// or words matching `/unknown (xrpc )?method|not implemented|unsupported/i`.
///
/// An `XRPCError` gives all three; an `HTTPStatusError` its status and
/// words. Any other error has none of them and says nothing (the agent
/// throws only `XRPCError`).
func looksUnsupported(_ error: any Error) -> Bool {
    let status: Int?
    let code: String?
    let message: String
    switch error {
    case let error as XRPCError:
        (status, code, message) = (error.status, error.code, error.message)
    case let error as HTTPStatusError:
        (status, code, message) = (error.status, nil, error.message)
    default:
        return false
    }
    if status == 404 || status == 501 { return true }
    if let code, unsupportedSpaceCodes.contains(where: { JSText.utf8Equal($0, code) }) { return true }
    return saysUnsupported(message)
}

/// `/unknown (xrpc )?method|not implemented|unsupported/i.test(message)`.
///
/// Without the `u` flag a JS `i` folds a letter only onto a letter of the
/// same kind: no character outside ASCII folds onto one of these (the long
/// s and the Kelvin sign included), so the search is over bytes with A to Z
/// lowered. A multi-byte UTF-8 character holds no ASCII byte.
private func saysUnsupported(_ message: String) -> Bool {
    let text = message.utf8.map { byte in byte >= 0x41 && byte <= 0x5A ? byte | 0x20 : byte }
    func contains(_ phrase: String) -> Bool {
        let needle = Array(phrase.utf8)
        guard text.count >= needle.count else { return false }
        return (0...(text.count - needle.count)).contains { start in text[start..<(start + needle.count)].elementsEqual(needle) }
    }
    return ["unknown method", "unknown xrpc method", "not implemented", "unsupported"].contains(where: contains)
}

// MARK: - Records

/// One record of the account's own repo in a space
/// (spaceService.js#listSpaceRecords): `{ uri, cid, rkey, did, space,
/// collection, value }`.
public struct SpaceRecord: Sendable, Hashable, Codable {
    /// `{space}/{did}/{collection}/{rkey}`.
    public var uri: String
    public var cid: String?
    public var rkey: String
    /// The repo it was read from.
    public var did: String
    /// The bare space URI.
    public var space: String
    /// The row's own collection when it named one, else the one asked for.
    public var collection: String
    /// nil where the host gave no value or `null` (`r.value ?? null`).
    public var value: JSONValue?

    public init(uri: String, cid: String? = nil, rkey: String, did: String, space: String, collection: String, value: JSONValue? = nil) {
        self.uri = uri
        self.cid = cid
        self.rkey = rkey
        self.did = did
        self.space = space
        self.collection = collection
        self.value = value
    }
}

/// A group challenge's whole field (spaceService.js#loadSpaceChallengeField):
/// every member's participant record, the trackers they bound, and their
/// entries by tracker URI. The private league's standings are made from
/// it. `partial` says a member's host could not be read: show it.
public struct SpaceChallengeField: Sendable, Hashable {
    public var participants: [SpaceReadRecord]
    public var trackers: [SpaceReadRecord]
    /// Each list oldest first (`byEntryTime`).
    public var entriesByTracker: [String: [SpaceReadRecord]]
    public var partial: Bool
    /// The DIDs that were read, or tried.
    public var members: [String]

    public init(participants: [SpaceReadRecord] = [], trackers: [SpaceReadRecord] = [],
                entriesByTracker: [String: [SpaceReadRecord]] = [:], partial: Bool = false, members: [String] = []) {
        self.participants = participants
        self.trackers = trackers
        self.entriesByTracker = entriesByTracker
        self.partial = partial
        self.members = members
    }
}

// MARK: - The service

/// The spaces this account holds a repo in, their members, and its records
/// in them.
public struct SpaceService: Sendable {
    let agent: any RepoAgent
    let client: BFFClient
    let cache: SpaceSupportCache
    let ids: any IDSource
    let clock: any StoreClock

    /// - Parameters:
    ///   - agent: every space and simplespace call.
    ///   - client: the reads across members (`/spaces/read`).
    ///   - cache: the probe's answer, one for the app.
    ///   - ids: a new group's key and a descriptor's.
    ///   - clock: a descriptor's `createdAt` and `updatedAt`.
    public init(agent: any RepoAgent, client: BFFClient, cache: SpaceSupportCache, ids: any IDSource, clock: any StoreClock) {
        self.agent = agent
        self.client = client
        self.cache = cache
        self.ids = ids
        self.clock = clock
    }

    // MARK: Whether spaces work here

    /// spaceService.js#probeSupport: does this account's host serve spaces?
    ///
    /// Two gates, both of which must pass. With no agent (`hasAgent` false:
    /// not signed in) or a backend that asked for no `space:` grant
    /// (`capabilities.spaces` false), every call would fail on its scope
    /// whatever the host serves: `.backend`, and nothing is sent. Then,
    /// unless `force`, the cached answer: `.pds` for a "no". Then
    /// `listSpaces` with a limit of 1: an answer caches "yes"; an error that
    /// `looksUnsupported` caches "no" (`.pds`); any other error (offline, a
    /// 5xx, a lapsed session) is no evidence either way and caches nothing:
    /// no reason, and the error.
    ///
    /// `error` is the `XRPCError` the agent threw; an `HTTPStatusError` keeps
    /// its status and words, and any other error is a call with no answer
    /// (`BFFClient`'s fixed words for one).
    public func probeSupport(capabilities: BFFCapabilities, hasAgent: Bool, force: Bool = false) async -> SpaceProbe {
        guard hasAgent, capabilities.spaces else { return SpaceProbe(supported: false, reason: .backend) }
        if !force, let cached = await cache.cached() {
            return SpaceProbe(supported: cached, reason: cached ? nil : .pds)
        }
        do {
            _ = try await agent.listSpaces(limit: 1)
            await cache.store(true)
            return SpaceProbe(supported: true)
        } catch {
            if looksUnsupported(error) {
                await cache.store(false)
                return SpaceProbe(supported: false, reason: .pds)
            }
            return SpaceProbe(supported: false, error: Self.probeError(error))
        }
    }

    // MARK: Spaces

    /// spaceService.js#listSpaces: the URI of every space this account holds
    /// a repo in, page by page (100 a page). `type` (a space type's NSID)
    /// keeps to one type; nil or empty lists every type.
    public func listSpaces(type: String? = nil) async throws -> [String] {
        var out: [String] = []
        var cursor: String?
        repeat {
            let page = try await agent.listSpaces(limit: 100, cursor: cursor, type: type)
            out += page.uris
            cursor = page.cursor
        } while cursor != nil
        return out
    }

    /// spaceService.js#getSpace: `{ uri, readPolicy, writePolicy, appAccess }`,
    /// nil when the answer has none.
    public func getSpace(_ space: String) async throws -> JSONObject? {
        try await agent.getSpace(space: space)
    }

    /// spaceService.js#createSpace: a space of `type` (an NSID), at `skey`
    /// when one is given (not empty), else at a key the host picks. The
    /// policies default to the private ones: only listed members may read,
    /// only listed members' writes count (`SpacePolicy.memberList`), and any
    /// app a member signs in to may open it (`AppAccess.open`, which keeps
    /// public clients such as this one working without an attestation).
    ///
    /// - Returns: the new space's URI, nil when the answer names none.
    /// - Throws: an `XRPCError` with the code `SpaceAlreadyExists` for a
    ///   space that is there already.
    public func createSpace(type: String, skey: String? = nil, readPolicy: JSONObject? = nil, writePolicy: JSONObject? = nil,
                            appAccess: JSONObject? = nil) async throws -> String? {
        var input: JSONObject = ["type": .string(type)]
        if let skey, !skey.isEmpty { input["skey"] = .string(skey) }
        input["readPolicy"] = .object(readPolicy ?? SpacePolicy.memberList)
        input["writePolicy"] = .object(writePolicy ?? SpacePolicy.memberList)
        input["appAccess"] = .object(appAccess ?? AppAccess.open)
        return try await agent.createSpace(input)
    }

    /// spaceService.js#updateSpace: sends only the policies given.
    public func updateSpace(_ space: String, readPolicy: JSONObject? = nil, writePolicy: JSONObject? = nil,
                            appAccess: JSONObject? = nil) async throws {
        var input: JSONObject = ["space": .string(space)]
        if let readPolicy { input["readPolicy"] = .object(readPolicy) }
        if let writePolicy { input["writePolicy"] = .object(writePolicy) }
        if let appAccess { input["appAccess"] = .object(appAccess) }
        try await agent.updateSpace(input)
    }

    /// spaceService.js#deleteSpace.
    public func deleteSpace(_ space: String) async throws {
        try await agent.deleteSpace(space: space)
    }

    /// spaceService.js#ensurePersonalSpace: the account's one private
    /// space, `at://{did}/space/to.atpota.tracker.personal/self`, made on
    /// first use.
    ///
    /// The host refuses a second space at one key rather than overwriting
    /// it, so `SpaceAlreadyExists` is the way every run after the first
    /// succeeds: the URI is fixed by the authority, the type and the key,
    /// so it is named here. A new space gets the account as its one member,
    /// read and write; a failure to add it is let go.
    ///
    /// - Returns: the URI the host gave, else the one named here. (The JS
    ///   names none for an empty DID; this spells it with nothing there.)
    /// - Throws: what making the space throws, other than `SpaceAlreadyExists`.
    public func ensurePersonalSpace(did: String) async throws -> String {
        let type = SpaceType.personal.nsid
        let uri = SpaceURI.build(authority: did, type: type, skey: personalSkey) ?? "at://\(did)/\(SpaceURI.marker)/\(type)/\(personalSkey)"
        let created: String?
        do {
            created = try await createSpace(type: type, skey: personalSkey)
        } catch {
            if let code = (error as? XRPCError)?.code, JSText.utf8Equal(code, "SpaceAlreadyExists") { return uri }
            throw error
        }
        // `.catch(() => {})`.
        try? await putMember(created ?? uri, did: did, read: true, write: true)
        return created ?? uri
    }

    /// spaceService.js#createGroupSpace: a new group space under this
    /// account, at a fresh TID.
    ///
    /// The account is a member of its own group and everyone in `members`
    /// is added after it (each that is not empty and not the account, in
    /// the order given, repeats included), read and write, one after
    /// another: a failure stops there and throws, with the space made and
    /// the members before it added. A space has no name of its own, so a
    /// group's `name` (when not empty) is written into it as its
    /// descriptor (`writeSpaceDescriptor`).
    ///
    /// - Returns: the URI the host gave, else the one built from the parts.
    public func createGroupSpace(did: String, name: String?, description: String?, members: [String]) async throws -> String {
        let type = SpaceType.group.nsid
        let skey = ids.tid()
        let created = try await createSpace(type: type, skey: skey)
        let uri = created ?? SpaceURI.build(authority: did, type: type, skey: skey) ?? "at://\(did)/\(SpaceURI.marker)/\(type)/\(skey)"
        let dids = [did] + members.filter { !$0.isEmpty && !JSText.utf8Equal($0, did) }
        for member in dids {
            try await putMember(uri, did: member, read: true, write: true)
        }
        if let name, !name.isEmpty {
            _ = try await writeSpaceDescriptor(did: did, space: uri, name: name, description: description)
        }
        return uri
    }

    /// spaceService.js#writeSpaceDescriptor: writes (or replaces) the
    /// `folder` record that names a group space, in the account's own repo
    /// there, at `rkey` (a fresh TID when nil or empty).
    ///
    /// A folder already means "a named collection of trackers" and is one
    /// of the collections a group space takes, so members read it to learn
    /// what the group is called. The record: `name` cut to 200 UTF-16
    /// units, `description` (when not empty) to 3000, no members,
    /// `visibility` "unlisted", `createdAt` and `updatedAt` now. Where a cut
    /// falls inside a surrogate pair the JS keeps the half and this drops
    /// it (`JSText.utf16Prefix`).
    public func writeSpaceDescriptor(did: String, space: String, name: String?, description: String?,
                                     rkey: String? = nil) async throws -> (rkey: String, value: JSONObject) {
        let collection = TrackerCollection.folder.nsid
        let key = rkey.flatMap { $0.isEmpty ? nil : $0 } ?? ids.tid()
        let now = ISOTime.string(clock.now())
        var record: JSONObject = ["$type": .string(collection), "name": .string(JSText.utf16Prefix(name ?? "", 200))]
        if let description, !description.isEmpty { record["description"] = .string(JSText.utf16Prefix(description, 3000)) }
        record["members"] = .array([])
        record["visibility"] = .string(TrackerVisibility.unlisted.rawValue)
        record["createdAt"] = .string(now)
        record["updatedAt"] = .string(now)
        _ = try await putSpaceRecord(space: space, did: did, collection: collection, rkey: key, record: record)
        return (key, record)
    }

    /// spaceService.js#loadSpaceLabel: a space's name, read from its
    /// descriptor across every member's repo (a space this account was
    /// invited to keeps it in the authority's repo, which only the backend
    /// can read).
    ///
    /// The first folder with a name wins: that record is the deliberate
    /// answer. A challenge's name is the fallback, for a space made for one
    /// challenge and never named; otherwise a group running a league would
    /// take the league's name. nil when neither has one.
    ///
    /// A name counts when it is truthy, as in the JS. One that is truthy but
    /// not text (which this app never writes) still wins, and reads as no
    /// name, as `SpaceStore` reads a cached label that is no text.
    public func loadSpaceLabel(_ space: String) async throws -> String? {
        let folder = TrackerCollection.folder.nsid
        let challenge = TrackerCollection.challenge.nsid
        let records = try await readAcrossMembers(space: space, collections: [challenge, folder]).records
        func named(_ collection: String) -> JSONValue? {
            records.lazy.filter { JSText.utf8Equal($0.collection, collection) }
                .compactMap { record in record.value?.objectValue?["name"].flatMap { jsTruthy($0) ? $0 : nil } }
                .first
        }
        guard let name = named(folder) ?? named(challenge) else { return nil }
        return name.stringValue
    }

    // MARK: Members

    /// spaceService.js#listMembers: every member, page by page (100 a
    /// page), with whether they may read and write.
    public func listMembers(_ space: String) async throws -> [SpaceMember] {
        var out: [SpaceMember] = []
        var cursor: String?
        repeat {
            let page = try await agent.listMembers(space: space, limit: 100, cursor: cursor)
            out += page.members
            cursor = page.cursor
        } while cursor != nil
        return out
    }

    /// spaceService.js#putMember: adds a member or replaces their access;
    /// `read` and `write` are set together.
    public func putMember(_ space: String, did: String, read: Bool = true, write: Bool = true) async throws {
        try await agent.putMember(space: space, did: did, read: read, write: write)
    }

    /// spaceService.js#removeMember. This closes the door from now on: the
    /// authority stops handing them credentials. It does not take back what
    /// they already read, and cannot: the records reached their app in
    /// clear. The UI says so.
    public func removeMember(_ space: String, did: String) async throws {
        try await agent.removeMember(space: space, did: did)
    }

    // MARK: The account's own records in a space

    /// spaceService.js#putSpaceRecord: the answer's `data`, nil when none.
    public func putSpaceRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws -> JSONObject? {
        try await agent.spacePutRecord(space: space, repo: did, collection: collection, rkey: rkey, record: record)
    }

    /// spaceService.js#deleteSpaceRecord.
    public func deleteSpaceRecord(space: String, did: String, collection: String, rkey: String) async throws {
        try await agent.spaceDeleteRecord(space: space, repo: did, collection: collection, rkey: rkey)
    }

    /// spaceService.js#getSpaceRecord: the answer's `data` (`{ value, … }`),
    /// nil when none.
    public func getSpaceRecord(space: String, did: String, collection: String, rkey: String) async throws -> JSONObject? {
        try await agent.spaceGetRecord(space: space, repo: did, collection: collection, rkey: rkey)
    }

    /// spaceService.js#listSpaceRecords: one collection of one repo in a
    /// space, page by page (100 a page), in the order the host listed them.
    /// The URI is built from the parts, as the JS builds it:
    /// `{space}/{did}/{collection}/{rkey}`, with the row's own collection
    /// when it names one. One failed page fails the read.
    public func listSpaceRecords(space: String, did: String, collection: String) async throws -> [SpaceRecord] {
        var out: [SpaceRecord] = []
        var cursor: String?
        repeat {
            let page = try await agent.spaceListRecords(space: space, repo: did, collection: collection, limit: 100, cursor: cursor)
            for row in page.records {
                let rowCollection = row.collection ?? collection
                out.append(SpaceRecord(uri: "\(space)/\(did)/\(rowCollection)/\(row.rkey)", cid: row.cid, rkey: row.rkey, did: did,
                                       space: space, collection: rowCollection, value: row.value))
            }
            cursor = page.cursor
        } while cursor != nil
        return out
    }

    // MARK: Reads across members

    /// spaceService.js#readAcrossMembers: every member's records of
    /// `collections` in a space, or only `dids`' (`BFFClient.readSpace`).
    /// `partial` in the answer says a member's host could not be read: the
    /// caller says so, rather than show a short list as the whole group.
    public func readAcrossMembers(space: String, collections: [String], dids: [String]? = nil) async throws -> SpaceReadResult {
        try await client.readSpace(space: space, collections: collections, dids: dids)
    }

    /// spaceService.js#isOwnSpace: whether `did` is the authority of the
    /// space a URI names (a space's or a record's URI). False for anything
    /// that is not a space URI.
    public static func isOwnSpace(_ spaceUri: String, did: String) -> Bool {
        SpaceURI.parse(spaceUri).map { JSText.utf8Equal($0.authority, did) } ?? false
    }

    // MARK: The app's own data out of one space

    /// spaceService.js#loadSpaceTrackers: every tracker the account holds in
    /// one space, across the six substrates, read at once and put together
    /// in `Substrate.order`. Not sorted, unlike the public repo's loader
    /// (the store sorts the union).
    ///
    /// A substrate whose read fails is none, unless `onError` says what to
    /// use instead (`TrackerService.loadAllTrackers`' contract). It is
    /// called once for each failed substrate, in `Substrate.order`, after
    /// every read has come back.
    public func loadSpaceTrackers(did: String, space: String,
                                  onError: (@Sendable (Substrate, any Error) -> [RepoRecord])? = nil) async -> [RepoRecord] {
        await trackerReads(did: did, space: space).flatMap { substrate, read in
            switch read {
            case .success(let records): records
            case .failure(let error): onError?(substrate, error) ?? []
            }
        }
    }

    /// spaceService.js#loadSpaceEntriesByTracker: the account's entries in
    /// one space, by the URI of their tracker (space-form), each list oldest
    /// first (`byEntryTime`). An entry with no tracker (missing or falsy) is
    /// left out, and the key is `String(tracker)`, as
    /// `TrackerService.loadEntriesByTracker`'s is.
    ///
    /// - Throws: what the read throws.
    public func loadSpaceEntriesByTracker(did: String, space: String) async throws -> [String: [RepoRecord]] {
        var byTracker: [String: [RepoRecord]] = [:]
        for entry in try await loadOwnSpaceCollection(did: did, space: space, collection: .entry) {
            let tracker = entry.value["tracker"]
            guard jsTruthy(tracker) else { continue }
            byTracker[jsString(tracker), default: []].append(entry)
        }
        return byTracker.mapValues { $0.stableSorted(by: byEntryTime) }
    }

    /// spaceService.js#loadSpaceFolders: the account's folders in one
    /// space, in the order the host listed them.
    ///
    /// - Throws: what the read throws.
    public func loadSpaceFolders(did: String, space: String) async throws -> [RepoRecord] {
        try await loadOwnSpaceCollection(did: did, space: space, collection: .folder)
    }

    /// spaceService.js#loadSpaceBundle: everything the app needs out of one
    /// space in one pass, the reads made at once. Never throws.
    ///
    /// A failed read is empty, so a space that is gone, or a host that
    /// stopped serving spaces, cannot take the public load down with it.
    /// But empty is not absent: every collection whose read failed is named
    /// in `failed` (NSIDs), so the store keeps what it holds of it and never
    /// reads a blip as "deleted" (02 §2.10). A failed substrate names its
    /// own collection.
    ///
    /// `failed` lists each collection once, in the order the reads are
    /// listed: the six substrates in `Substrate.order`, then entries,
    /// folders, challenges and participations. The JS lists them in the
    /// order they failed, which for reads that fail together is that order,
    /// and otherwise is down to the network; the store reads only which are
    /// there.
    public func loadSpaceBundle(did: String, space: String) async -> SpaceBundle {
        async let trackers = trackerReads(did: did, space: space)
        async let entries = Self.outcome { try await loadSpaceEntriesByTracker(did: did, space: space) }
        async let folders = Self.outcome { try await loadSpaceFolders(did: did, space: space) }
        async let challenges = Self.outcome { try await loadOwnSpaceCollection(did: did, space: space, collection: .challenge) }
        async let participations = Self.outcome {
            try await loadOwnSpaceCollection(did: did, space: space, collection: .challengeParticipant)
        }

        var failed: [String] = []
        func fail(_ collection: TrackerCollection) {
            let nsid = collection.nsid
            if !failed.contains(where: { JSText.utf8Equal($0, nsid) }) { failed.append(nsid) }
        }
        func read<T>(_ result: Result<T, any Error>, _ collection: TrackerCollection, empty: T) -> T {
            switch result {
            case .success(let value): return value
            case .failure:
                fail(collection)
                return empty
            }
        }

        var bundle = SpaceBundle(space: space)
        for (substrate, result) in await trackers {
            bundle.trackers += read(result, substrate.collection, empty: [])
        }
        bundle.entriesByTracker = read(await entries, .entry, empty: [:])
        bundle.folders = read(await folders, .folder, empty: [])
        bundle.challenges = read(await challenges, .challenge, empty: [])
        bundle.participations = read(await participations, .challengeParticipant, empty: [])
        bundle.failed = failed
        return bundle
    }

    /// spaceService.js#loadSpaceChallengeField: a group challenge's whole
    /// field, read across every member's repo: the participant records, the
    /// trackers of `substrate`'s collection, and the entries.
    ///
    /// `substrate` is looked up as the JS's `TRACKER_COLLECTIONS[substrate]`,
    /// by the registry's key: any of its collections is found (`entry`,
    /// `dashboardWidget`), and anything else (nil, empty, a key of another
    /// app) reads only participants and entries, and finds no trackers.
    /// Entries with no tracker (missing or falsy) are left out; each list is
    /// oldest first (`byEntryTime`) and keyed `String(tracker)`.
    ///
    /// - Throws: what the read throws.
    public func loadSpaceChallengeField(space: String, substrate: String?) async throws -> SpaceChallengeField {
        let participant = TrackerCollection.challengeParticipant.nsid
        let entry = TrackerCollection.entry.nsid
        let trackerCollection = substrate.flatMap(Self.registryCollection)?.nsid
        let out = try await readAcrossMembers(space: space, collections: [participant, entry] + (trackerCollection.map { [$0] } ?? []))
        var field = SpaceChallengeField(partial: out.partial, members: out.members)
        field.participants = out.records.filter { JSText.utf8Equal($0.collection, participant) }
        if let trackerCollection {
            field.trackers = out.records.filter { JSText.utf8Equal($0.collection, trackerCollection) }
        }
        var byTracker: [String: [SpaceReadRecord]] = [:]
        for record in out.records where JSText.utf8Equal(record.collection, entry) {
            let tracker = record.value?.objectValue?["tracker"]
            guard jsTruthy(tracker) else { continue }
            byTracker[jsString(tracker), default: []].append(record)
        }
        field.entriesByTracker = byTracker.mapValues(Self.sortedByEntryTime)
        return field
    }

    // MARK: Private

    /// The six substrates' reads, made at once, in `Substrate.order`.
    private func trackerReads(did: String, space: String) async -> [(Substrate, Result<[RepoRecord], any Error>)] {
        let substrates = Substrate.order
        let results = await withTaskGroup(of: (Int, Result<[RepoRecord], any Error>).self) { group in
            for (place, substrate) in substrates.enumerated() {
                group.addTask {
                    (place, await Self.outcome { try await loadOwnSpaceCollection(did: did, space: space, collection: substrate.collection) })
                }
            }
            var results = [Result<[RepoRecord], any Error>?](repeating: nil, count: substrates.count)
            for await (place, result) in group { results[place] = result }
            return results
        }
        return zip(substrates, results).map { substrate, result in (substrate, result ?? .success([])) }
    }

    /// spaceService.js#loadOwnSpaceCollection (and the shape every loader
    /// above answers): one collection of the account's own repo in a space,
    /// as the store holds a record. `collection` is the one asked for (a
    /// tracker's is its substrate's), and `value` `{}` where the host gave
    /// none or one that is no object.
    private func loadOwnSpaceCollection(did: String, space: String, collection: TrackerCollection) async throws -> [RepoRecord] {
        let nsid = collection.nsid
        return try await listSpaceRecords(space: space, did: did, collection: nsid).map { row in
            RepoRecord(uri: row.uri, rkey: row.rkey, cid: row.cid, collection: nsid, space: space, value: row.value?.objectValue ?? [:])
        }
    }

    /// `TRACKER_COLLECTIONS[key]`: the collection the registry names by
    /// this key. Every key is its case's raw value but `dashboardWidget`'s
    /// (its NSID ends `dashboard.widget`).
    static func registryCollection(_ key: String) -> TrackerCollection? {
        TrackerCollection.allCases.first { collection in
            JSText.utf8Equal(collection == .dashboardWidget ? "dashboardWidget" : collection.rawValue, key)
        }
    }

    /// `list.sort(byEntryTime)` over records read across members, whose
    /// `value` may be no object (then `value?.date` is undefined).
    private static func sortedByEntryTime(_ list: [SpaceReadRecord]) -> [SpaceReadRecord] {
        list.map { record in
            (record, RepoRecord(uri: record.uri, rkey: record.rkey, collection: record.collection, value: record.value?.objectValue ?? [:]))
        }
        .stableSorted { byEntryTime($0.1, $1.1) }
        .map(\.0)
    }

    /// A read's answer or its error, for the reads made at once.
    private static func outcome<T>(_ body: () async throws -> T) async -> Result<T, any Error> {
        do {
            return .success(try await body())
        } catch {
            return .failure(error)
        }
    }

    /// The probe's error as `SpaceProbe` keeps it.
    static func probeError(_ error: any Error) -> XRPCError {
        switch error {
        case let error as XRPCError: error
        case let error as HTTPStatusError: XRPCError(status: error.status, code: nil, message: error.message)
        default: XRPCError(status: nil, code: nil, message: BFFClient.noAnswerWords(error))
        }
    }
}
