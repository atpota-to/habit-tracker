// atproto Spaces, the app's private data (docs/ios/port/03-services.md
// §2.8.2, §3.8; `src/services/spaceService.js`): whether this account's host
// serves them, the spaces themselves and the records in them
// (`com.atproto.space.*`), and who is in a private group
// (`com.atproto.memberspace.*`).
//
// Your own repo in a space is read and written as the public one is. Another
// member's needs a space credential, whose key the backend holds, so
// `readAcrossMembers` asks the backend.
//
// Not every host serves spaces, so nothing assumes one does: ask
// `probeSupport` first. Read docs/SPACES.md before changing what goes where.

import Foundation
import Synchronization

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

/// The last word on whether each account's host serves spaces: one's may and
/// the next one's not. A yes keeps. A no is asked again after a day, since
/// hosts are gaining them now; one heard or read in this run of the app keeps
/// until `reset`.
public final class SpaceSupportCache: Sendable {
    /// One word for the whole device, as builds before this kept it.
    private static let deviceKey = "tracker-spaces-support"
    private static let noLastsMs = 24 * 60 * 60 * 1000

    static func key(_ did: String) -> String { "\(deviceKey)-\(did)" }

    private struct Heard {
        var known: [String: Bool] = [:]
        /// How often one was forgotten: a probe still out then has nothing to say.
        var resets = 0
    }

    private let kv: any KeyValueStore
    private let now: @Sendable () -> Date
    private let heard = Mutex(Heard())

    public init(kv: any KeyValueStore, now: @escaping @Sendable () -> Date) {
        self.kv = kv
        self.now = now
    }

    var resets: Int { heard.withLock { $0.resets } }

    /// nil: ask the host.
    public func cached(_ did: String) -> Bool? {
        heard.withLock { heard in
            if let known = heard.known[did] { return known }
            let saved = kv.string(forKey: Self.key(did)).flatMap { try? TrackerJSON.decode(Data($0.utf8)) }?.objectValue
            if saved?["v"] == true {
                heard.known[did] = true
            } else if saved?["v"] == false, JSEpoch.ms(now()) - (saved?["at"]?.intValue ?? 0) < Self.noLastsMs {
                heard.known[did] = false
            }
            return heard.known[did]
        }
    }

    /// The host's answer to a question asked after `resets` of them; dropped
    /// when one has been forgotten since, or it would outlive its account here.
    func store(_ served: Bool, of did: String, asked resets: Int) {
        heard.withLock { heard in
            guard heard.resets == resets else { return }
            heard.known[did] = served
            kv.setString(OrderedJSON.object([.init("v", .bool(served)), .init("at", .int(JSEpoch.ms(now())))]).stringify(), forKey: Self.key(did))
        }
    }

    /// Forgets what `did`'s host was heard to serve: it signed out here, or
    /// left the device.
    public func reset(_ did: String) {
        heard.withLock { heard in
            heard.resets += 1
            heard.known[did] = nil
            kv.setString(nil, forKey: Self.key(did))
            kv.setString(nil, forKey: Self.deviceKey)
        }
    }
}

private let unknownMethodCodes: Set<String> = ["MethodNotImplemented", "XRPCNotSupported", "NotImplemented"]
/// `/(unknown|unsupported) (xrpc )?method|not implemented|no service configured for/i`
private let unknownMethodWords = ["unknown method", "unknown xrpc method", "unsupported method", "unsupported xrpc method", "not implemented",
                                  "no service configured for"]

/// Whether the host says it doesn't know the method, as opposed to refusing
/// this request, or to a server in front of it answering while it is away: by
/// an XRPC name (a 501 MethodNotImplemented; the reference PDS passes on what
/// it doesn't serve to its AppView, which says that or a 404 XRPCNotSupported),
/// or in words (it has nobody to pass it on to). Never by a status alone.
func doesntKnowSpaces(_ error: any Error) -> Bool {
    guard let answer = error as? XRPCError else { return false }
    if answer.code.map(unknownMethodCodes.contains) == true { return true }
    let said = String(decoding: answer.message.utf8.map { (0x41 ... 0x5A).contains($0) ? $0 + 0x20 : $0 }, as: UTF8.self)
    return unknownMethodWords.contains { JSText.includes(said, $0) }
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
    private var agent: any RepoAgent
    /// Whose calls they are; nil: the account the app is in.
    private var did: String?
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

    /// The same for one account: every call goes out as that one, whichever
    /// the app is in by then (C-128). nil: nobody is signed in.
    public func of(_ did: String?) -> SpaceService {
        guard let did else { return self }
        var own = self
        (own.agent, own.did) = (client.agent(as: did), did)
        return own
    }

    /// Whether spaces work for `did`: the backend must have asked for them and
    /// its host must serve them. `force` asks the host again.
    public func probeSupport(capabilities: BFFCapabilities, hasAgent: Bool, did: String, force: Bool = false) async -> SpaceProbe {
        guard hasAgent, capabilities.spaces else { return SpaceProbe(supported: false, reason: .backend) }
        if !force, let known = cache.cached(did) { return SpaceProbe(supported: known, reason: known ? nil : .pds) }
        let resets = cache.resets
        do {
            _ = try await agent.listSpaces(limit: 1, type: SpaceType.group.nsid)
            cache.store(true, of: did, asked: resets)
            return SpaceProbe(supported: true)
        } catch where doesntKnowSpaces(error) {
            cache.store(false, of: did, asked: resets)
            return SpaceProbe(supported: false, reason: .pds)
        } catch {
            // Offline, a busy host, a bare 404, a session that ended: no answer either way.
            return SpaceProbe(supported: false, error: XRPCError(error))
        }
    }

    /// The same, by what the backend said of itself at sign-in, or says in
    /// the check a launch didn't wait for.
    public func probeSupport(did: String, force: Bool = false) async -> SpaceProbe {
        guard await client.settled(as: did) else { return SpaceProbe(supported: false, error: .sessionEnded) }
        return await probeSupport(capabilities: client.capabilities, hasAgent: true, did: did, force: force)
    }

    /// Forgets what `probeSupport` heard of `did`'s host.
    public func resetSupportCache(of did: String) {
        cache.reset(did)
    }

    // MARK: Spaces

    /// The spaces of one type this account holds a repo in or is the authority
    /// of. A host answers only a listing this sign-in's grants cover whole: one
    /// of every type would take a grant for every type, so each names its own,
    /// and the personal space's its authority too (the grant is for your own).
    public func listSpaces(_ type: SpaceType, authority: String? = nil) async throws -> [String] {
        try await listSpaces(nsid: type.nsid, authority: authority)
    }

    /// The same for a type that isn't the app's own: a group's (`AtGrp`).
    public func listSpaces(nsid: String, authority: String? = nil) async throws -> [String] {
        var out: [String] = []
        try await eachCursor { cursor in
            let page = try await agent.listSpaces(limit: 100, cursor: cursor, type: nsid, authority: authority)
            out += page.uris
            return page.cursor
        }
        return out
    }

    /// All of `did`'s: its personal space and the groups it is in. One listing
    /// that fails fails both, or its spaces would look gone.
    public func ownSpaces(did: String) async throws -> [String] {
        async let personal = listSpaces(.personal, authority: did)
        async let groups = listSpaces(.group)
        return try await personal + groups
    }

    /// `{ space, policy }`, of a space this account is the authority of.
    public func getSpace(_ space: String) async throws -> JSONObject? {
        try await agent.getSpace(space: space)
    }

    /// Makes a space under this account, with one of `SpacePolicy`'s: unless
    /// told otherwise a member list, said to whoever is in it, through any app
    /// they sign in to. Its address when the host names it.
    public func createSpace(type: String, skey: String? = nil, policy: JSONObject = SpacePolicy.member()) async throws -> String? {
        var input: JSONObject = ["spaceType": .string(type), "policy": .object(policy)]
        if let skey, !skey.isEmpty { input["skey"] = .string(skey) }
        return try await agent.createSpace(input).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Puts `policy` in place of the space's own, whole: one of another `$type`
    /// drops what the old one kept, its member list included.
    public func updateSpace(_ space: String, policy: JSONObject) async throws {
        try await agent.updateSpace(space: space, policy: policy)
    }

    public func deleteSpace(_ space: String) async throws {
        try await agent.deleteSpace(space: space)
    }

    /// The account's one personal space, made the first time. Its address is
    /// fixed, so "there is one already" is the answer every time after. It has
    /// no member list: its authority is its only reader.
    public func ensurePersonalSpace(did: String) async throws -> String {
        let uri = "\(SpaceURI.prefix)\(did)/\(SpaceType.personal.nsid)/\(personalSkey)"
        do {
            return try await createSpace(type: SpaceType.personal.nsid, skey: personalSkey, policy: SpacePolicy.personal) ?? uri
        } catch let error as XRPCError where error.code == "SpaceAlreadyExists" {
            return uri
        }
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
    /// Someone else's space keeps its name in their repo, so the backend reads
    /// it. Throws when a member's host didn't answer and no folder came: theirs
    /// may be the one with the name.
    public func loadSpaceLabel(_ space: String) async throws -> String? {
        let (challenge, folder) = (TrackerCollection.challenge.nsid, TrackerCollection.folder.nsid)
        let read = try await readAcrossMembers(space: space, collections: [challenge, folder])
        func name(in collection: String) -> String? {
            read.records.lazy.filter { $0.collection == collection }
                .compactMap { $0.value?.objectValue?["name"]?.stringValue }.first { !$0.isEmpty }
        }
        if let name = name(in: folder) { return name }
        guard !read.partial else { throw JSONValue.unanswered("spaces/read") }
        return name(in: challenge)
    }

    // MARK: Members

    /// Who is in a private group, for the account that made it. Anyone else in
    /// it reads `readPublishedMembers`.
    public func listMembers(_ space: String) async throws -> [SpaceMember] {
        var out: [SpaceMember] = []
        try await eachCursor { cursor in
            let page = try await agent.listMembers(space: space, cursor: cursor)
            out += page.members
            return page.cursor
        }
        return out
    }

    /// Lets people in, or changes what they may do, all in one write; each
    /// one's two are replaced together.
    public func putMembers(_ space: String, _ members: [SpaceMember]) async throws {
        let members = members.filter { !$0.did.isEmpty }
        guard !members.isEmpty else { return }
        try await agent.putMembers(space: space, members)
    }

    /// The same for one.
    public func putMember(_ space: String, did: String, read: Bool = true, write: Bool = true) async throws {
        try await putMembers(space, [SpaceMember(did: did, read: read, write: write)])
    }

    /// Closes the door from now on. What their app has read already is theirs: say so.
    public func removeMember(_ space: String, did: String) async throws {
        try await agent.removeMembers(space: space, dids: [did])
    }

    /// The member list a private group's host writes into its maker's repo in
    /// the space, so that anyone in it can see who else is. Only that copy
    /// counts. nil when none is there: the group doesn't publish one. Whoever
    /// reads it is in it, so an empty one is never a list. Throws when the
    /// maker's host didn't answer, or not in full: that says neither.
    public func readPublishedMembers(_ space: String) async throws -> [SpaceMember]? {
        guard let at = SpaceURI.parse(space) else { return nil }
        let read = try await readAcrossMembers(space: at.spaceUri, collections: [SpacePublished.member], dids: [at.authority])
        guard !read.partial else { throw JSONValue.unanswered("spaces/read") }
        let members = read.records.filter { row in
            JSText.utf8Equal(row.did, at.authority) && row.collection == SpacePublished.member && row.rkey.hasPrefix("did:")
        }.map { row in
            func may(_ what: String) -> Bool { row.value?.objectValue?[what] != .bool(false) }
            return SpaceMember(did: row.rkey, read: may("read"), write: may("write"))
        }
        return members.isEmpty ? nil : members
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

    /// Everyone's records in a space, or those of `dids`: the others' held to
    /// what a record can say, this account's own whole. `partial`: at least one
    /// host didn't answer, which must be said, never shown as the whole group.
    public func readAcrossMembers(space: String, collections: [String], dids: [String]? = nil) async throws -> SpaceReadResult {
        try await client.readSpace(space: space, collections: collections, dids: dids, as: did)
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
