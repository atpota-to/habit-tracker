// atproto Spaces, the app's private data (docs/ios/port/03-services.md
// §2.8.2, §3.8; `src/services/spaceService.js`): whether this account's host
// serves them, the spaces themselves (`com.atproto.simplespace.*`), and the
// records in them (`com.atproto.space.*`).
//
// Your own repo in a space is read and written as the public one is. Another
// member's needs a space credential, whose key the backend holds, so
// `readAcrossMembers` asks the backend.
//
// Most hosts don't serve spaces yet, so nothing assumes they do: ask
// `probeSupport` first. Read docs/SPACES.md before changing what goes where.

import Foundation

// MARK: - Support

public enum SpaceProbeReason: String, Sendable {
    /// The backend didn't ask for the `space:` grants.
    case backend
    /// The account's host doesn't serve spaces.
    case pds
}

/// `probeSupport`'s answer. Unsupported with no `reason`: nobody answered, and `error` says why.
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

/// The last word on whether the account's host serves spaces. A yes keeps. A
/// no is asked again after a day, since hosts are gaining them now; one heard
/// or read in this run of the app keeps until `reset`.
public actor SpaceSupportCache {
    private static let key = "tracker-spaces-support"
    private static let noLastsMs = 24 * 60 * 60 * 1000

    private let kv: any KeyValueStore
    private let now: @Sendable () -> Date
    private var known: Bool?
    /// Whose word this is: `reset` starts the next account's.
    private(set) var account = 0

    public init(kv: any KeyValueStore, now: @escaping @Sendable () -> Date) {
        self.kv = kv
        self.now = now
    }

    /// nil: ask the host.
    public func cached() -> Bool? {
        if let known { return known }
        let saved = kv.string(forKey: Self.key).flatMap { try? TrackerJSON.decode(Data($0.utf8)) }?.objectValue
        if saved?["v"] == true {
            known = true
        } else if saved?["v"] == false, JSEpoch.ms(now()) - (saved?["at"]?.intValue ?? 0) < Self.noLastsMs {
            known = false
        }
        return known
    }

    public func store(_ served: Bool) {
        known = served
        kv.setString(OrderedJSON.object([.init("v", .bool(served)), .init("at", .int(JSEpoch.ms(now())))]).stringify(), forKey: Self.key)
    }

    /// The host's answer to a question asked of `account`; dropped when that
    /// one has been left since, or the next would be told what its host never said.
    func store(_ served: Bool, for account: Int) {
        if account == self.account { store(served) }
    }

    /// Forgets it: signed out, or asked to look again.
    public func reset() {
        account += 1
        known = nil
        kv.setString(nil, forKey: Self.key)
    }
}

/// The codes a host that doesn't serve spaces answers with, as opposed to one
/// that does and refuses this request.
let unsupportedSpaceCodes: Set<String> = ["MethodNotImplemented", "InvalidRequest", "XRPCNotSupported", "NotImplemented"]

/// Whether an answer means the host doesn't know the method.
func looksUnsupported(_ error: any Error) -> Bool {
    guard let answer = error as? XRPCError else { return false }
    if answer.status == 404 || answer.status == 501 || answer.code.map(unsupportedSpaceCodes.contains) == true { return true }
    // /unknown (xrpc )?method|not implemented|unsupported/i
    let said = String(decoding: answer.message.utf8.map { (0x41 ... 0x5A).contains($0) ? $0 + 0x20 : $0 }, as: UTF8.self)
    return ["unknown method", "unknown xrpc method", "not implemented", "unsupported"].contains { JSText.includes(said, $0) }
}

// MARK: - What a space holds

/// One record of one repo in a space.
public struct SpaceRecord: Sendable, Hashable, Codable {
    public var uri: String
    public var cid: String?
    public var rkey: String
    /// Whose repo it is in.
    public var did: String
    public var space: String
    public var collection: String
    /// nil when the host sent none.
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

/// `loadSpaceChallengeField`: everyone in a group's challenge, the trackers
/// they count it with and those trackers' entries.
public struct SpaceChallengeField: Sendable, Hashable {
    public var participants: [SpaceReadRecord]
    public var trackers: [SpaceReadRecord]
    /// Each list in entry-time order.
    public var entriesByTracker: [String: [SpaceReadRecord]]
    /// Someone's host didn't answer: this isn't the whole group.
    public var partial: Bool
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

public struct SpaceService: Sendable {
    private let agent: any RepoAgent
    private let client: BFFClient
    private let cache: SpaceSupportCache
    private let ids: any IDSource
    private let clock: any StoreClock

    /// `cache` is the app's one: every `SpaceService` shares it.
    public init(agent: any RepoAgent, client: BFFClient, cache: SpaceSupportCache, ids: any IDSource, clock: any StoreClock) {
        self.agent = agent
        self.client = client
        self.cache = cache
        self.ids = ids
        self.clock = clock
    }

    /// Whether spaces work for this account: the backend must have asked for
    /// them and the host must serve them. `force` asks the host again.
    public func probeSupport(capabilities: BFFCapabilities, hasAgent: Bool, force: Bool = false) async -> SpaceProbe {
        guard hasAgent, capabilities.spaces else { return SpaceProbe(supported: false, reason: .backend) }
        let account = await cache.account
        if !force, let known = await cache.cached() { return SpaceProbe(supported: known, reason: known ? nil : .pds) }
        do {
            _ = try await agent.listSpaces(limit: 1)
            await cache.store(true, for: account)
            return SpaceProbe(supported: true)
        } catch where looksUnsupported(error) {
            await cache.store(false, for: account)
            return SpaceProbe(supported: false, reason: .pds)
        } catch {
            // Offline, a busy host, a session that ended: no answer either way.
            return SpaceProbe(supported: false, error: XRPCError(error))
        }
    }

    /// The same, by what the backend said of itself at sign-in.
    public func probeSupport(force: Bool = false) async -> SpaceProbe {
        await probeSupport(capabilities: client.capabilities, hasAgent: true, force: force)
    }

    /// Forgets what `probeSupport` heard.
    public func resetSupportCache() async {
        await cache.reset()
    }

    // MARK: Spaces

    /// Every space this account holds a repo in, or those of one type.
    public func listSpaces(type: String? = nil) async throws -> [String] {
        var out: [String] = []
        try await eachCursor { cursor in
            let page = try await agent.listSpaces(limit: 100, cursor: cursor, type: type)
            out += page.uris
            return page.cursor
        }
        return out
    }

    /// `{ uri, readPolicy, writePolicy, appAccess }`.
    public func getSpace(_ space: String) async throws -> JSONObject? {
        try await agent.getSpace(space: space)
    }

    /// Makes a space: only its members read it and write to it, through any
    /// app they sign in to, unless told otherwise. Its address when the host
    /// names it.
    public func createSpace(type: String, skey: String? = nil, readPolicy: JSONObject? = nil, writePolicy: JSONObject? = nil,
                            appAccess: JSONObject? = nil) async throws -> String? {
        var input: JSONObject = [
            "type": .string(type),
            "readPolicy": .object(readPolicy ?? SpacePolicy.memberList),
            "writePolicy": .object(writePolicy ?? SpacePolicy.memberList),
            "appAccess": .object(appAccess ?? AppAccess.open),
        ]
        if let skey, !skey.isEmpty { input["skey"] = .string(skey) }
        return try await agent.createSpace(input).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Changes the policies given and leaves the others.
    public func updateSpace(_ space: String, readPolicy: JSONObject? = nil, writePolicy: JSONObject? = nil,
                            appAccess: JSONObject? = nil) async throws {
        var input: JSONObject = ["space": .string(space)]
        input["readPolicy"] = readPolicy.map(JSONValue.object)
        input["writePolicy"] = writePolicy.map(JSONValue.object)
        input["appAccess"] = appAccess.map(JSONValue.object)
        try await agent.updateSpace(input)
    }

    public func deleteSpace(_ space: String) async throws {
        try await agent.deleteSpace(space: space)
    }

    /// The account's one personal space, made the first time. Its address is
    /// fixed, so "there is one already" is the answer every time after.
    public func ensurePersonalSpace(did: String) async throws -> String {
        let uri = Self.address(did, .personal, personalSkey)
        do {
            let made = try await createSpace(type: SpaceType.personal.nsid, skey: personalSkey) ?? uri
            // Its only member. A host that adds the owner itself may refuse this.
            try? await putMember(made, did: did)
            return made
        } catch let error as XRPCError where error.code == "SpaceAlreadyExists" {
            return uri
        }
    }

    /// A new group with these members and its owner, one at a time (one who
    /// can't be added stops it), then its name.
    public func createGroupSpace(did: String, name: String?, description: String?, members: [String]) async throws -> String {
        let skey = ids.tid()
        let uri = try await createSpace(type: SpaceType.group.nsid, skey: skey) ?? Self.address(did, .group, skey)
        for member in [did] + members.filter({ !$0.isEmpty && $0 != did }) {
            try await putMember(uri, did: member)
        }
        if let name, !name.isEmpty { _ = try await writeSpaceDescriptor(did: did, space: uri, name: name, description: description) }
        return uri
    }

    /// Writes the folder that names a group: a space has no name of its own.
    /// `rkey` replaces the one it has.
    public func writeSpaceDescriptor(did: String, space: String, name: String?, description: String?,
                                     rkey: String? = nil) async throws -> (rkey: String, value: JSONObject) {
        let folder = TrackerCollection.folder.nsid
        let key = rkey.flatMap { $0.isEmpty ? nil : $0 } ?? ids.tid()
        let now = JSONValue.string(ISOTime.string(clock.now()))
        var record: JSONObject = [
            "$type": .string(folder), "name": .string(JSText.utf16Prefix(name ?? "", 200)), "members": [],
            "visibility": .string(TrackerVisibility.unlisted.rawValue), "createdAt": now, "updatedAt": now,
        ]
        if let description, !description.isEmpty { record["description"] = .string(JSText.utf16Prefix(description, 3000)) }
        _ = try await putSpaceRecord(space: space, did: did, collection: folder, rkey: key, record: record)
        return (key, record)
    }

    /// What a space is called: the folder its owner named it with, else the
    /// first challenge in it (a space made for one and never named), else nil.
    /// Someone else's space keeps its name in their repo, so the backend reads it.
    public func loadSpaceLabel(_ space: String) async throws -> String? {
        let (challenge, folder) = (TrackerCollection.challenge.nsid, TrackerCollection.folder.nsid)
        let records = try await readAcrossMembers(space: space, collections: [challenge, folder]).records
        func name(in collection: String) -> String? {
            records.lazy.filter { $0.collection == collection }
                .compactMap { $0.value?.objectValue?["name"]?.stringValue }.first { !$0.isEmpty }
        }
        return name(in: folder) ?? name(in: challenge)
    }

    private static func address(_ did: String, _ type: SpaceType, _ skey: String) -> String {
        "at://\(did)/\(SpaceURI.marker)/\(type.nsid)/\(skey)"
    }

    // MARK: Members

    public func listMembers(_ space: String) async throws -> [SpaceMember] {
        var out: [SpaceMember] = []
        try await eachCursor { cursor in
            let page = try await agent.listMembers(space: space, cursor: cursor)
            out += page.members
            return page.cursor
        }
        return out
    }

    /// Lets someone in, or changes what they may do; the two are replaced together.
    public func putMember(_ space: String, did: String, read: Bool = true, write: Bool = true) async throws {
        try await agent.putMember(space: space, did: did, read: read, write: write)
    }

    /// Closes the door from now on. What their app has read already is theirs: say so.
    public func removeMember(_ space: String, did: String) async throws {
        try await agent.removeMember(space: space, did: did)
    }

    // MARK: Records, in this account's own repo

    public func putSpaceRecord(space: String, did: String, collection: String, rkey: String, record: JSONObject) async throws -> JSONObject? {
        try await agent.spacePutRecord(space: space, repo: did, collection: collection, rkey: rkey, record: record)
    }

    public func deleteSpaceRecord(space: String, did: String, collection: String, rkey: String) async throws {
        try await agent.spaceDeleteRecord(space: space, repo: did, collection: collection, rkey: rkey)
    }

    public func getSpaceRecord(space: String, did: String, collection: String, rkey: String) async throws -> JSONObject? {
        try await agent.spaceGetRecord(space: space, repo: did, collection: collection, rkey: rkey)
    }

    /// Every record of one collection, in the host's order.
    @concurrent public func listSpaceRecords(space: String, did: String, collection: String) async throws -> [SpaceRecord] {
        var out: [SpaceRecord] = []
        try await eachCursor { cursor in
            let page = try await agent.spaceListRecords(space: space, repo: did, collection: collection, cursor: cursor)
            out += page.records.map { row in
                let named = row.collection.flatMap { $0.isEmpty ? nil : $0 } ?? collection
                return SpaceRecord(uri: "\(space)/\(did)/\(named)/\(row.rkey)", cid: row.cid, rkey: row.rkey, did: did, space: space,
                                   collection: named, value: row.value)
            }
            return page.cursor
        }
        return out
    }

    /// Everyone's records in a space, or those of `dids`. `partial`: at least
    /// one host didn't answer, which must be said, never shown as the whole group.
    public func readAcrossMembers(space: String, collections: [String], dids: [String]? = nil) async throws -> SpaceReadResult {
        try await client.readSpace(space: space, collections: collections, dids: dids)
    }

    /// Whether this account made the space.
    public static func isOwnSpace(_ spaceUri: String, did: String) -> Bool {
        SpaceURI.parse(spaceUri).map { JSText.utf8Equal($0.authority, did) } ?? false
    }

    // MARK: The app's own records in a space
    //
    // The same rows as `TrackerService`'s, so the store puts the two together
    // and no screen knows where a tracker is kept.

    /// The trackers of one space, by substrate in the host's order. A
    /// substrate that couldn't be read is what `onError` answers, else empty.
    @concurrent public func loadSpaceTrackers(
        did: String, space: String, onError: (@Sendable (Substrate, any Error) -> [RepoRecord])? = nil
    ) async -> [RepoRecord] {
        await Substrate.order.inParallel { substrate in
            do {
                return try await records(did, space, substrate.collection)
            } catch {
                return onError?(substrate, error) ?? []
            }
        }.flatMap(\.self)
    }

    /// The entries of one space by the tracker they name, each list in entry-time order.
    @concurrent public func loadSpaceEntriesByTracker(did: String, space: String) async throws -> [String: [RepoRecord]] {
        try await records(did, space, .entry).byTracker { $0.value }
    }

    /// The folders of one space: a group's name, never an area's private part.
    public func loadSpaceFolders(did: String, space: String) async throws -> [RepoRecord] {
        try await records(did, space, .folder)
    }

    /// Everything the app keeps in one space, read at once. Never fails: what
    /// couldn't be read is empty and named in `failed`, so the store keeps what
    /// it holds of it and never takes a blip for a deletion.
    ///
    /// The private parts of form rows (P8.3) and areas (P8.4) are lists of
    /// their own, asked for only where the space may hold them (the personal
    /// one): a part names a public tracker or folder and is neither an entry
    /// nor a folder.
    @concurrent public func loadSpaceBundle(did: String, space: String) async -> SpaceBundle {
        let type = SpaceURI.parse(space)?.type
        let parts = [TrackerCollection.entryPart, .folderPart].filter { spaceAcceptsCollection(type, $0.nsid) }
        let asked = Substrate.order.map(\.collection) + [.entry, .folder, .challenge, .challengeParticipant] + parts
        return await withTaskGroup(of: (TrackerCollection, [RepoRecord]?).self) { group in
            for collection in asked {
                group.addTask { (collection, try? await records(did, space, collection)) }
            }
            var read: [TrackerCollection: [RepoRecord]] = [:]
            var failed: [String] = []
            for await (collection, rows) in group {
                if let rows { read[collection] = rows } else { failed.append(collection.nsid) }
            }
            return SpaceBundle(space: space, trackers: Substrate.order.flatMap { read[$0.collection] ?? [] },
                               entriesByTracker: (read[.entry] ?? []).byTracker { $0.value }, folders: read[.folder] ?? [],
                               challenges: read[.challenge] ?? [], participations: read[.challengeParticipant] ?? [],
                               parts: read[.entryPart] ?? [], folderParts: read[.folderPart] ?? [], failed: failed)
        }
    }

    /// One collection of the account's own repo in a space, as records. A row
    /// that came without its record fails the read: taken for a record that is
    /// gone, the store would drop what it holds of it.
    private func records(_ did: String, _ space: String, _ collection: TrackerCollection) async throws -> [RepoRecord] {
        try await listSpaceRecords(space: space, did: did, collection: collection.nsid).map { row in
            guard let value = row.value?.objectValue else {
                throw XRPCError(status: nil, code: nil, message: "A record came without its value: \(row.uri)")
            }
            return RepoRecord(uri: row.uri, rkey: row.rkey, cid: row.cid, collection: row.collection, space: space, value: value)
        }
    }

    // MARK: A group's challenge

    /// Everyone's standing in a group's challenge, read from their own repos:
    /// what is in a space never reaches the AppView. `substrate` is the
    /// challenge's, as stored; one the app doesn't know has no trackers.
    public func loadSpaceChallengeField(space: String, substrate: String) async throws -> SpaceChallengeField {
        let tracker = Substrate(rawValue: substrate)?.collection.nsid
        let (participant, entry) = (TrackerCollection.challengeParticipant.nsid, TrackerCollection.entry.nsid)
        let read = try await readAcrossMembers(space: space, collections: [participant, entry] + (tracker.map { [$0] } ?? []))
        return SpaceChallengeField(participants: read.records.filter { $0.collection == participant },
                                   trackers: read.records.filter { $0.collection == tracker },
                                   entriesByTracker: read.records.filter { $0.collection == entry }.byTracker { $0.value?.objectValue },
                                   partial: read.partial, members: read.members)
    }
}
