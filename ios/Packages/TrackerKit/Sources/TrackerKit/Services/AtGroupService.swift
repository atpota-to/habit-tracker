// Services/AtGroupService.swift (owner 03; docs/ios/port/03-services.md
// §2.8.17, §3.8; `src/services/groupService.js`; docs/GROUPS.md): Atmosphere
// Groups over the network. Two ways in, never mixed:
//
// - As the person: their inbox, their confirmation in a group's members space
//   (both at their own host), reads of a group's spaces (the backend's
//   `/spaces/read`), and what someone asks a group's host about their own place
//   in it (`groupRpc`, which their host signs and passes on).
// - As the group: everything a group's account writes, through this person's
//   own session as the group (`asGroup`). The host allowed it what their roles
//   allow, and decides each write.
//
// The shapes are `AtGroups`'. Everything throws what the call threw, and the
// store says what happened; the few that answer nil instead are read in
// passing, and nil is "not known", never "none".

import Foundation

/// Whether someone's request to join is waiting (`myJoinRequest`).
public enum AtGroupWaiting: Sendable, Hashable {
    case waiting
    /// The host says there is none.
    case gone
    /// Nobody said: a host without the method, or one that didn't answer.
    case unknown
}

/// An invite a group sent that is still out.
public struct AtGroupSentInvite: Sendable, Hashable, Identifiable {
    /// Its record in their inbox, which is what taking it back deletes.
    public var uri: String
    public var invitee: String?
    public var message: String
    public var createdAt: String?
    public var expiresAt: String?

    public var id: String { uri }

    public init(uri: String, invitee: String? = nil, message: String = "", createdAt: String? = nil, expiresAt: String? = nil) {
        self.uri = uri
        self.invitee = invitee
        self.message = message
        self.createdAt = createdAt
        self.expiresAt = expiresAt
    }

    /// nil for a row that names no record: it couldn't be taken back.
    init?(json: JSONValue) {
        guard let o = json.objectValue, let uri = Analytics.truthyString(o["uri"]) else { return nil }
        self.init(uri: uri, invitee: o["invitee"]?.stringValue ?? Analytics.truthyString(o["invitee"]?.objectValue?["did"]),
                  message: Analytics.truthyString(o["message"]) ?? "", createdAt: Analytics.truthyString(o["createdAt"]),
                  expiresAt: Analytics.truthyString(o["expiresAt"]))
    }
}

/// What a group's host says this person may do there (`groupDetail`). Each is
/// nil when it doesn't say.
public struct AtGroupDetail: Sendable, Hashable {
    /// The permissions they hold enough of to put on a role.
    public var grantable: [String]?
    public var actions: [JSONValue]?

    public init(grantable: [String]? = nil, actions: [JSONValue]? = nil) {
        self.grantable = grantable
        self.actions = actions
    }
}

/// A group that asked to be found, out of the AppView's index.
public struct AtGroupDeclared: Sendable, Hashable {
    public var did: String
    public var handle: String?
    public var indexedAt: String?

    public init(did: String, handle: String? = nil, indexedAt: String? = nil) {
        self.did = did
        self.handle = handle
        self.indexedAt = indexedAt
    }
}

/// One account's part in groups. Every call goes out as that account,
/// whichever the app is in by then (C-128).
public struct AtGroupService: Sendable {
    public let did: String
    private let client: BFFClient
    private let spaces: SpaceService
    private let db: AppViewClient?
    private let ids: any IDSource
    private let clock: any StoreClock

    /// `spaces` may be anyone's: it is taken as this account's.
    public init(did: String, client: BFFClient, spaces: SpaceService, db: AppViewClient?, ids: any IDSource, clock: any StoreClock) {
        self.did = did
        self.client = client
        self.spaces = spaces.of(did)
        self.db = db
        self.ids = ids
        self.clock = clock
    }

    /// What the server can do for this account; nil once the app is in another.
    public func capabilities() async -> BFFCapabilities? {
        guard await client.userDid == did else { return nil }
        let can = await client.capabilities
        return await client.userDid == did ? can : nil
    }

    // MARK: As the person

    /// The groups this account is in: each whose members space holds its repo,
    /// which is its confirmation.
    public func myGroups() async throws -> [String] {
        AtGroups.unique(try await spaces.listSpaces(nsid: AtGrp.members).compactMap { AtGroups.groupDid(ofSpace: $0) }.filter(AtGroups.isDID))
    }

    /// Makes the space where groups leave this account their invites: any group
    /// may write in it, and only its owner reads it. One that is there already
    /// is the same thing.
    public func ensureInbox() async throws {
        do {
            _ = try await spaces.createSpace(type: AtGrp.inbox, skey: "self", policy: SpacePolicy.member(
                publicWrite: true, publishPolicy: false, publishMembers: false))
        } catch let error as XRPCError where error.code == "SpaceAlreadyExists" {}
    }

    /// The invites in this account's inbox, each group's newest. Partial: a
    /// group's host didn't answer, so there may be more.
    public func invites() async throws -> (invites: [AtGroupInvite], isPartial: Bool) {
        let read = try await spaces.readAcrossMembers(space: try Self.space(AtGroups.inbox(of: did)), collections: [AtGrp.invite])
        return (AtGroups.invites(from: read.records, now: clock.now()), read.partial)
    }

    /// A group's profile, from its meta space.
    public func profile(_ group: String) async throws -> AtGroupProfile {
        let read = try await spaces.readAcrossMembers(space: try Self.space(AtGroups.metaSpace(of: group)),
                                                      collections: [AtGrp.about, AtGrp.config], dids: [group])
        return AtGroups.profile(of: try Self.heard(read), group: group)
    }

    /// What a group wrote, read from its own host alone. One that didn't answer,
    /// or not for every collection, throws: its records with a hole in them
    /// would read as a group with no name, nobody in it or no tracker space.
    private static func heard(_ read: SpaceReadResult) throws -> [SpaceReadRecord] {
        guard !read.partial else { throw JSONValue.unanswered("spaces/read") }
        return read.records
    }

    /// Who is in a group, from its members space: what the group wrote, out of
    /// its own repo, and each member's confirmation, out of theirs. Two reads,
    /// so that the members' hosts are each asked for one collection, not five.
    ///
    /// Your own is asked for by name as well. Everyone's is asked of those the
    /// group's host has heard from, and it may not have heard from you yet.
    public func roster(_ group: String) async throws -> AtGroupRoster {
        async let own = ownAndYours(group)
        async let confirmations = spaces.readAcrossMembers(space: try Self.space(AtGroups.membersSpace(of: group)), collections: [AtGrp.confirmation])
        let (ours, theirs) = try await (own, confirmations)
        return AtGroupRoster(records: ours.records + theirs.records, group: group, isPartial: theirs.partial,
                             unread: Self.unheard(theirs).subtracting([did]).union(Self.unheard(ours)))
    }

    /// The roster as the group's own repo has it: who confirmed isn't known. It
    /// asks one host, the group's, where `roster` waits for each member's.
    public func ownRoster(_ group: String) async throws -> AtGroupRoster {
        AtGroupRoster(records: try await ownRecords(group), group: group, asked: [])
    }

    /// The same, and whether this account confirmed (`groupService.js#loadRoster`):
    /// its roles there, whom it may let in and whether it was let in itself. Two
    /// hosts are asked, whatever the group's size.
    public func rosterForYou(_ group: String) async throws -> AtGroupRoster {
        let read = try await ownAndYours(group)
        return AtGroupRoster(records: read.records, group: group, asked: [did], unread: Self.unheard(read))
    }

    /// What the group wrote in its members space, and this account's
    /// confirmation. Its own host's silence leaves that unknown; the group's
    /// throws, as `heard` does.
    private func ownAndYours(_ group: String) async throws -> SpaceReadResult {
        let read = try await spaces.readAcrossMembers(space: try Self.space(AtGroups.membersSpace(of: group)),
                                                      collections: Self.ownCollections + [AtGrp.confirmation], dids: AtGroups.unique([group, did]))
        let isYoursAlone = !read.failures.isEmpty && read.failures.allSatisfy { JSText.utf8Equal($0.did, did) && !JSText.utf8Equal($0.did, group) }
        if !isYoursAlone { _ = try Self.heard(read) }
        return read
    }

    /// Whose host didn't say whether they confirmed.
    private static func unheard(_ read: SpaceReadResult) -> Set<String> {
        Set(read.failures.filter { $0.collection == nil || $0.collection == AtGrp.confirmation }.map(\.did))
    }

    private func ownRecords(_ group: String) async throws -> [SpaceReadRecord] {
        try Self.heard(await spaces.readAcrossMembers(space: try Self.space(AtGroups.membersSpace(of: group)),
                                                      collections: Self.ownCollections, dids: [group]))
    }

    /// What counts only from a group's own repo.
    private static let ownCollections = [AtGrp.role, AtGrp.membership, AtGrp.space, AtGrp.rule]

    /// Asks to join, or takes up an invite by its address.
    public func requestJoin(_ group: String, message: String? = nil, invite: String? = nil) async throws -> AtGroupJoinOutcome {
        var input: JSONObject = ["group": .string(group)]
        let message = JSText.trim(message ?? "")
        if !message.isEmpty { input["message"] = .string(message) }
        if let invite, !invite.isEmpty { input["invite"] = .string(invite) }
        return AtGroupJoinOutcome(try await client.groupRpc(.requestJoin, group: group, input: input, as: did))
    }

    public func cancelJoinRequest(_ group: String) async throws {
        try await ask(.cancelJoinRequest, group)
    }

    /// Whether this account's request to join is still waiting. group-host's
    /// own method, so a host may not have it.
    public func myJoinRequest(_ group: String) async -> AtGroupWaiting {
        do {
            let answer = try await client.groupRpc(.getJoinRequest, group: group, params: ["group": .string(group)], as: did)
            return jsTruthy(answer) ? .waiting : .gone
        } catch {
            let error = XRPCError(error)
            return error.code == "JoinRequestNotFound" || error.status == 404 ? .gone : .unknown
        }
    }

    /// This account's side of a membership, in its own repo in the group's
    /// members space.
    public func confirmMembership(_ group: String) async throws {
        _ = try await spaces.putSpaceRecord(space: try Self.space(AtGroups.membersSpace(of: group)), did: did,
                                            collection: AtGrp.confirmation, rkey: "self",
                                            record: AtGroups.confirmationRecord(now: clock.now()))
    }

    public func removeConfirmation(_ group: String) async throws {
        try await spaces.deleteSpaceRecord(space: try Self.space(AtGroups.membersSpace(of: group)), did: did,
                                           collection: AtGrp.confirmation, rkey: "self")
    }

    /// Leaves a group: its host deletes the membership, and then, where
    /// `mayGoOn`, the confirmation goes. One that stays behind names nobody's
    /// member, but `myGroups` goes on listing the group.
    public func leave(_ group: String, mayGoOn: @Sendable () async -> Bool = { true }) async throws {
        try await ask(.leaveGroup, group)
        if await mayGoOn() { try? await removeConfirmation(group) }
    }

    /// Starts a group on the app's group host, with this account as its founder
    /// and first admin. Its DID; nil when the host didn't say what it made.
    public func createGroup(handle: String, displayName: String, description: String? = nil, joinPolicy: AtGroupJoinPolicy? = nil,
                            metaPublicRead: Bool = true) async throws -> String? {
        var input: JSONObject = ["handle": .string(handle), "displayName": .string(displayName), "metaPublicRead": .bool(metaPublicRead)]
        if let description, !description.isEmpty { input["description"] = .string(description) }
        if let joinPolicy { input["joinPolicy"] = .string(joinPolicy.rawValue) }
        let made = try await client.groupRpc(.createGroup, input: input, as: did).objectValue?["did"]?.stringValue
        return AtGroups.isDID(made) ? made : nil
    }

    /// Turns an invite down: it leaves the inbox and the group's list, and the
    /// group may invite again.
    public func declineInvite(_ group: String) async throws {
        try await ask(.declineInvite, group)
    }

    /// This account's invites as the app's group host has them, for when its
    /// inbox can't be read. They have no address: joining goes by who they name.
    public func hostInvites() async -> [AtGroupInvite]? {
        guard let answer = try? await client.groupRpc(.getActorInvites, params: [:], as: did),
              let rows = answer.foreign.rows("invites") else { return nil }
        return rows.compactMap { row in
            guard let o = row.objectValue, let from = o["group"]?.objectValue, let group = from["did"]?.stringValue, AtGroups.isDID(group) else {
                return nil
            }
            return AtGroupInvite(group: group, message: Analytics.truthyString(o["message"]) ?? "",
                                 createdAt: Analytics.truthyString(o["createdAt"]), handle: Analytics.truthyString(from["handle"]),
                                 name: Analytics.truthyString(from["displayName"]) ?? "")
        }
    }

    /// The group's invites still out. group-host's own method.
    public func invitesSent(_ group: String) async throws -> [AtGroupSentInvite] {
        let answer = try await client.groupRpc(.listInvites, group: group, params: ["group": .string(group), "limit": 100], as: did)
        return try answer.foreign.page("invites", of: "listInvites").compactMap(AtGroupSentInvite.init(json:))
    }

    /// What the group's host says this account may do there. group-host's own
    /// method; nil when it doesn't answer it.
    public func detail(_ group: String) async -> AtGroupDetail? {
        guard let answer = try? await client.groupRpc(.getGroup, group: group, params: ["group": .string(group)], as: did) else { return nil }
        let viewer = answer.objectValue?["group"]?.objectValue?["viewer"]?.objectValue
        // Not held to a record's limits: a permission cut short allows more than it did.
        return AtGroupDetail(grantable: viewer?["grantable"]?.arrayValue?.compactMap { Analytics.truthyString($0.objectValue?["scope"]) },
                             actions: viewer?["actions"]?.arrayValue)
    }

    /// Ends a group for good: its account, repo and spaces on its host. What
    /// members wrote stays at theirs.
    public func deleteGroup(_ group: String) async throws {
        try await ask(.deleteGroup, group)
    }

    /// One of the calls that take the group and nothing else.
    private func ask(_ method: GroupRPCMethod, _ group: String) async throws {
        _ = try await client.groupRpc(method, group: group, input: ["group": .string(group)], as: did)
    }

    // MARK: Which group, and which host

    /// The host New group starts one on; nil where there is none.
    public func host() async throws -> AtGroupHost? {
        try await client.groupHost(as: did)
    }

    /// Who a group named by its handle or DID is.
    public func resolve(_ group: String) async throws -> AtGroupIdentity {
        try await client.resolveGroup(group, as: did)
    }

    /// Groups that asked to be found, newest first; nil with no AppView. Their
    /// names come from their own meta spaces.
    public func declaredGroups(limit: Int = 40) async throws -> [AtGroupDeclared]? {
        guard let db else { return nil }
        let answer = await db.execute(PostgRESTQuery("trackerapp_group_declarations").select("did,handle,indexed_at")
            .order("indexed_at", ascending: false).limit(limit))
        if let error = answer.error { throw error }
        return answer.rows.compactMap { row in
            guard let did = SocialRows.text(row, "did"), AtGroups.isDID(did) else { return nil }
            return AtGroupDeclared(did: did, handle: SocialRows.text(row, "handle"), indexedAt: SocialRows.text(row, "indexed_at"))
        }
    }

    // MARK: The session as a group

    // Getting one is `AuthSession.signInAsGroup`'s.

    public func session(_ group: String) async throws -> AtGroupSession {
        try await client.groupSession(group, as: did)
    }

    public func signOut(_ group: String) async throws {
        try await client.groupSignOut(group, as: did)
    }

    // MARK: As the group: its profile and how people join

    /// Writes the group's profile with `patch` applied to what it had, and
    /// answers the record. Its picture stays unless there is a new one.
    public func saveAbout(_ group: String, _ prev: AtGroupProfile.About?, _ patch: AtGroupAboutPatch) async throws -> JSONObject {
        try await put(AtGroups.aboutRecord(prev, patch), as: group, in: AtGroups.metaSpace(of: group), AtGrp.about, "self")
    }

    /// `others`, here and below: what the record it goes over has that the app
    /// doesn't read (`AtGroups.others`).
    public func saveJoinPolicy(_ group: String, _ policy: AtGroupJoinPolicy, others: JSONObject = [:]) async throws {
        try await put(AtGroups.configRecord(policy, others: others), as: group, in: AtGroups.metaSpace(of: group), AtGrp.config, "self")
    }

    /// Uploads the group's picture; the blob its profile names. The app's own
    /// `ImagePrep` makes a JPEG, one of the three types a group takes.
    public func uploadAvatar(_ group: String, _ image: any PreparedImage) async throws -> JSONValue {
        let answer = try await client.uploadGroupBlob(image.data, encoding: image.mimeType.isEmpty ? "image/jpeg" : image.mimeType,
                                                      group: group, as: did)
        guard let blob = answer.objectValue?["blob"], jsTruthy(blob) else {
            throw XRPCError(status: nil, code: nil, message: "Upload failed.")
        }
        return blob
    }

    // MARK: As the group: who is in it

    /// The requests waiting, newest first, as the host lists them: five pages at
    /// most, and no further than a cursor that comes back the same. `mayGoOn` is
    /// asked before each page after the first.
    public func joinRequests(_ group: String, mayGoOn: @Sendable () async -> Bool = { true }) async throws -> [AtGroupRequest] {
        var out: [AtGroupRequest] = [], cursor: String?
        for _ in 0 ..< 5 {
            var params: JSONObject = ["limit": 100]
            if let cursor { params["cursor"] = .string(cursor) }
            let page = try await client.asGroup(group, .listJoinRequests, params: params, as: did)
            out += try page.foreign.page("requests", of: "listJoinRequests").compactMap(AtGroupRequest.init(json:))
            guard let next = page.nextCursor, next != cursor else { break }
            guard await mayGoOn() else { throw CancellationError() }
            cursor = next
        }
        return out
    }

    public func denyJoinRequest(_ group: String, member: String) async throws {
        _ = try await client.asGroup(group, .denyJoinRequest, input: ["member": .string(member)], as: did)
    }

    /// Lets someone in, or changes their roles; the roles written. `createdAt`
    /// is when they came in, now for someone new.
    @discardableResult
    public func putMembership(_ group: String, member: String, roles: [String], createdAt: String? = nil,
                              others: JSONObject = [:]) async throws -> [String] {
        let since = createdAt.flatMap { $0.isEmpty ? nil : $0 } ?? ISOTime.string(clock.now())
        let record = try await put(AtGroups.membershipRecord(roles: roles, createdAt: since, others: others), as: group,
                                   in: AtGroups.membersSpace(of: group), AtGrp.membership, member)
        return record["roles"]?.arrayValue?.compactMap(\.stringValue) ?? []
    }

    public func removeMembership(_ group: String, member: String) async throws {
        try await delete(as: group, in: AtGroups.membersSpace(of: group), AtGrp.membership, member)
    }

    /// Writes an invite into someone's inbox; its address, when the host says it.
    @discardableResult
    public func sendInvite(_ group: String, to invitee: String, message: String? = nil) async throws -> String? {
        let out = try await client.asGroup(group, .createRecord, input: [
            "space": .string(try Self.space(AtGroups.inbox(of: invitee))), "repo": .string(group), "collection": .string(AtGrp.invite),
            "record": .object(AtGroups.inviteRecord(message: message, now: clock.now())),
        ], as: did)
        return Analytics.truthyString(out.objectValue?["uri"])
    }

    /// Takes an invite back: deleting it revokes it. Nothing for an address
    /// that names no record.
    public func revokeInvite(_ group: String, uri: String) async throws {
        guard let at = SpaceURI.parse(uri), let rkey = at.rkey, !rkey.isEmpty else { return }
        try await delete(as: group, in: at.spaceUri, AtGrp.invite, rkey)
    }

    // MARK: As the group: roles and rules

    /// Makes or changes a role, keyed by its id; the record.
    @discardableResult
    public func putRole(_ group: String, id: String, _ draft: AtGroupRoleDraft, others: JSONObject = [:]) async throws -> JSONObject {
        try await put(AtGroups.roleRecord(draft, others: others), as: group, in: AtGroups.membersSpace(of: group), AtGrp.role, id)
    }

    public func deleteRole(_ group: String, id: String) async throws {
        try await delete(as: group, in: AtGroups.membersSpace(of: group), AtGrp.role, id)
    }

    /// Makes or changes a rule. One that is changed keeps its key, so a report
    /// that names it still does.
    @discardableResult
    public func putRule(_ group: String, _ draft: AtGroupRuleDraft, rkey: String? = nil,
                        others: JSONObject = [:]) async throws -> (rkey: String, record: JSONObject) {
        let key = rkey.flatMap { $0.isEmpty ? nil : $0 } ?? ids.tid()
        return (key, try await put(AtGroups.ruleRecord(draft, others: others), as: group, in: AtGroups.membersSpace(of: group), AtGrp.rule, key))
    }

    public func deleteRule(_ group: String, rkey: String) async throws {
        try await delete(as: group, in: AtGroups.membersSpace(of: group), AtGrp.rule, rkey)
    }

    // MARK: As the group: its spaces

    /// Makes the app's space in the group, for every member to read and write;
    /// its address, when the host says it.
    public func createTrackerSpace(_ group: String) async throws -> String? {
        let out = try await client.asGroup(group, .createSpace, input: [
            "spaceType": .string(AtGrp.trackerSpaceType), "skey": .string(ids.tid()), "policy": .object(AtGroupPolicy.trackerSpace.json),
        ], as: did)
        return Analytics.truthyString(out.objectValue?["space"])
    }

    /// Who may read and write in one of the group's spaces, whole and as the
    /// host has it, since a change writes it all back. nil when it names none.
    public func policy(_ group: String, space: String) async throws -> AtGroupPolicy? {
        let out = try await client.asGroup(group, .getSpace, params: ["space": .string(space)], as: did)
        return out.objectValue?["policy"]?.objectValue.map(AtGroupPolicy.init(json:))
    }

    public func setPolicy(_ group: String, space: String, _ policy: AtGroupPolicy) async throws {
        _ = try await client.asGroup(group, .updateSpace, input: ["space": .string(space), "policy": .object(policy.json)], as: did)
    }

    // MARK: As the group: whether apps can find it

    /// Whether the group published its declaration, in its public repo.
    public func isListed(_ group: String) async throws -> Bool {
        do {
            let out = try await client.asGroup(group, .getPublicRecord, params: Self.declaration(of: group), as: did)
            return jsTruthy(out.objectValue?["value"])
        } catch let error as XRPCError where error.isRecordNotFound {
            return false
        }
    }

    /// Publishes the declaration, or takes it down. A public record, on the
    /// firehose either way.
    public func setListed(_ group: String, _ listed: Bool) async throws {
        var input = Self.declaration(of: group)
        if listed { input["record"] = ["$type": .string(AtGrp.declaration)] }
        _ = try await client.asGroup(group, listed ? .putPublicRecord : .deletePublicRecord, input: input, as: did)
    }

    private static func declaration(of group: String) -> JSONObject {
        ["repo": .string(group), "collection": .string(AtGrp.declaration), "rkey": "self"]
    }

    // MARK: One record of the group's

    @discardableResult
    private func put(_ record: JSONObject, as group: String, in space: String?, _ collection: String, _ rkey: String) async throws -> JSONObject {
        _ = try await client.asGroup(group, .putRecord, input: [
            "space": .string(try Self.space(space)), "repo": .string(group), "collection": .string(collection), "rkey": .string(rkey),
            "record": .object(record),
        ], as: did)
        return record
    }

    private func delete(as group: String, in space: String?, _ collection: String, _ rkey: String) async throws {
        _ = try await client.asGroup(group, .deleteRecord, input: [
            "space": .string(try Self.space(space)), "repo": .string(group), "collection": .string(collection), "rkey": .string(rkey),
        ], as: did)
    }

    /// An address built from a name that isn't a DID is none, and nothing is asked with it.
    private static func space(_ uri: String?) throws -> String {
        guard let uri else { throw XRPCError(status: nil, code: "InvalidGroup", message: "Not an account's DID") }
        return uri
    }
}
