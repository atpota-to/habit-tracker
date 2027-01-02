// The backend's `/groups/*` and the hosts behind it, in memory
// (docs/GROUPS.md; docs/ios/port/03-services.md §2.4.15), as
// `scripts/preview/groups.mjs` is for the web: groups with their roles, members,
// rules, policies and requests, people's inboxes, and who is signed in as which
// group. Every write lands, so what is read next has it. A helper, not a suite.
//
//     let rig = await GroupRig.signedIn()                    // alex, an admin of the Crew
//     try await rig.service().saveJoinPolicy(GroupBackend.crew, .open)
//
//     let gate = rig.backend.hold("org.atgrp.listJoinRequests")   // its answer waits
//     …; await rig.switchTo(GroupBackend.blair); gate.open()
//
//     rig.backend.refuse("com.atproto.space.putRecord", 403, "Forbidden")
//
// `hold` and `refuse` name a route ("host", "session", "act", "rpc", "read",
// "blob"…), an XRPC method, which finds it whichever route it came by, or a
// collection, for a read that asks for it.
//
// It refuses what the server and a host refuse, in their order, so that a call
// that couldn't work there doesn't pass here.
// `answer(_:as:)` answers nil for what isn't about groups, so another fake
// backend can put this one in front of its own answers.

import Foundation
import Synchronization
@testable import TrackerKit

final class GroupBackend: Sendable {
    static let alex = "did:plc:alex", blair = "did:plc:blair", casey = "did:plc:casey"
    /// The Crew: alex runs it, blair is in it, casey isn't.
    static let crew = "did:plc:crew"
    /// Anyone can join the Walkers. Nobody here is in it.
    static let walkers = "did:plc:walkers"
    static let now = "2026-10-18T19:20:00.000Z"

    struct Call: Sendable, Hashable, CustomStringConvertible {
        /// Whose session it came with.
        var did: String
        var route: String
        /// The XRPC method, of an `act`, an `rpc` or a proxied call.
        var method: String?
        var group: String?
        /// What was sent, whole; a GET's query.
        var body: JSONObject

        var input: JSONObject? { body["input"]?.objectValue }
        var params: JSONObject? { body["params"]?.objectValue }
        /// "alex act com.atproto.space.putRecord"
        var description: String { ([did.split(separator: ":").last.map(String.init) ?? did, route] + [method].compactMap(\.self)).joined(separator: " ") }
    }

    /// A space's records: whose repo, collection, key.
    typealias Records = [String: [String: [String: JSONValue]]]

    struct Group: Sendable {
        var handle: String
        var requests: [JSONObject] = []
        var isListed = false
        /// What `getGroup` says its viewer may put on a role; nil: it doesn't say.
        var grantable: [String]? = [AtGrp.PermissionSet.admin, AtGrp.PermissionSet.members]
    }

    struct State: Sendable {
        var groups: [String: Group] = [:]
        var spaces: [String: Records] = [:]
        var policies: [String: JSONObject] = [:]
        /// Who is signed in as which group.
        var sessions: Set<[String]> = []
        /// Whose hosts don't answer a read.
        var silent: Set<String> = []
        /// Who wrote something a group's host hasn't been told of: it names them only when they are asked for.
        var unheardOf: Set<String> = []
        /// Accounts whose own sessions here are over.
        var ended: Set<String> = []
        var blobs: [String: (data: Data, type: String)] = [:]
        /// The next request to join is answered with this, and does nothing.
        var joinSays: String?
        /// Invites only the app's own group host lists: sent before there was an inbox to leave them in.
        var hostOnly: [JSONObject] = []
        /// A host goes on listing a space once everything in it is deleted.
        var listsEmptied = false
        /// Pages with nobody on them before the one that lists who waits.
        var emptyPages = 0
        /// `/groups/host`'s answer.
        var host: JSONObject = ["url": "https://groups.test", "host": "groups.test", "did": "did:web:groups.test", "domains": ["groups.test"]]
        var capabilities: JSONObject = ["spaces": true, "groups": true, "groupHost": "groups.test", "groupGrant": true]
        var calls: [Call] = []
        fileprivate var held: [(name: String, did: String?, gate: FakeStoreServices.Gate)] = []
        fileprivate var heldAt: (call: Int, gate: FakeStoreServices.Gate)?
        fileprivate var refusals: [(name: String, status: Int, code: String?, message: String, isOnce: Bool)] = []
        fileprivate var made = 0

        /// A key nobody has.
        mutating func key() -> String {
            made += 1
            return "3kmade\(made)"
        }

        func rows(_ space: String?, _ did: String, _ collection: String) -> [String: JSONValue] {
            space.flatMap { spaces[$0] }?[did]?[collection] ?? [:]
        }

        mutating func put(_ record: JSONObject, _ space: String, _ did: String, _ collection: String, _ rkey: String) {
            spaces[space, default: [:]][did, default: [:]][collection, default: [:]][rkey] = .object(record)
        }

        mutating func delete(_ space: String, _ did: String, _ collection: String, _ rkey: String) {
            spaces[space]?[did]?[collection]?[rkey] = nil
            if spaces[space]?[did]?[collection]?.isEmpty == true { spaces[space]?[did]?[collection] = nil }
            if !listsEmptied, spaces[space]?[did]?.isEmpty == true { spaces[space]?[did] = nil }
        }

        func roles(_ did: String, in group: String) -> [String] {
            rows(AtGroups.membersSpace(of: group), group, AtGrp.membership)[did]?.objectValue?["roles"]?.arrayValue?.compactMap(\.stringValue) ?? []
        }
    }

    private let state = Mutex(State())

    /// With the Crew and the Walkers in it, and an inbox for everyone.
    init() {
        add(Self.crew, "crew.groups.test", "The Crew", .approval, members: [Self.alex: ["member", "admin"], Self.blair: ["member"]])
        add(Self.walkers, "walkers.groups.test", "Walkers", .open, members: [:])
        edit { state in
            state.groups[Self.walkers]?.isListed = true
            for did in [Self.alex, Self.blair, Self.casey] { state.spaces[AtGroups.inbox(of: did)!] = [:] }
        }
    }

    // MARK: Setting it up

    func edit(_ change: (inout State) -> Void) { state.withLock { change(&$0) } }
    func read<T>(_ value: (State) -> T) -> T { state.withLock { value($0) } }

    /// A group as its host makes one. Its members have confirmed, but `unconfirmed`.
    func add(_ did: String, _ handle: String, _ name: String, _ policy: AtGroupJoinPolicy, members: [String: [String]], unconfirmed: Set<String> = []) {
        edit { state in
            Self.make(did, handle, name, "", policy, &state)
            let space = AtGroups.membersSpace(of: did)!
            for (member, roles) in members {
                state.put(AtGroups.membershipRecord(roles: roles, createdAt: "2026-09-01T00:00:00.000Z"), space, did, AtGrp.membership, member)
                guard !unconfirmed.contains(member) else { continue }
                state.put(["$type": .string(AtGrp.confirmation), "createdAt": .string("2026-09-01T00:00:00.000Z")], space, member, AtGrp.confirmation, "self")
            }
        }
    }

    private static func make(_ did: String, _ handle: String, _ name: String, _ description: String, _ policy: AtGroupJoinPolicy, _ state: inout State) {
        state.groups[did] = Group(handle: handle)
        let meta = AtGroups.metaSpace(of: did)!, members = AtGroups.membersSpace(of: did)!
        state.put(AtGroups.aboutRecord(nil, AtGroupAboutPatch(displayName: name, description: description)), meta, did, AtGrp.about, "self")
        state.put(AtGroups.configRecord(policy), meta, did, AtGrp.config, "self")
        state.policies[meta] = ["$type": .string(AtGrp.policy), "publicRead": true, "grants": [["role": "member", "read": true]]]
        state.policies[members] = AtGroupPolicy.trackerSpace.json
        state.put(["$type": .string(AtGrp.role), "permissions": [.string(AtGrp.PermissionSet.admin)], "canAssign": ["*"]], members, did, AtGrp.role, "admin")
        state.put(["$type": .string(AtGrp.role), "default": true, "permissions": [], "canAssign": []], members, did, AtGrp.role, "member")
    }

    /// An invite from a group, in someone's inbox.
    @discardableResult
    func invite(_ did: String, to group: String, message: String? = nil, at createdAt: String = GroupBackend.now, expiresAt: String? = nil) -> String {
        let inbox = AtGroups.inbox(of: did)!
        return state.withLock { state in
            let key = state.key()
            var record = AtGroups.inviteRecord(message: message, expiresAt: expiresAt, now: BFFRig.now)
            record["createdAt"] = .string(createdAt)
            state.put(record, inbox, group, AtGrp.invite, key)
            return "\(inbox)/\(group)/\(AtGrp.invite)/\(key)"
        }
    }

    /// `did` approved at the group's host.
    func approve(_ group: String, as did: String) { edit { $0.sessions.insert([did, group]) } }

    /// The next answer to `name` waits, its work done, until the gate opens.
    /// `did`: only one asked as that account.
    func hold(_ name: String, as did: String? = nil) -> FakeStoreServices.Gate {
        let gate = FakeStoreServices.Gate()
        edit { $0.held.append((name, did, gate)) }
        return gate
    }

    /// The `nth` answer from now waits, whatever was asked.
    func hold(nth: Int) -> FakeStoreServices.Gate {
        let gate = FakeStoreServices.Gate()
        edit { $0.heldAt = ($0.calls.count + nth, gate) }
        return gate
    }

    /// `name` is refused, the next time or until `accept`.
    func refuse(_ name: String, _ status: Int, _ code: String? = nil, _ message: String = "refused", once: Bool = false) {
        edit { $0.refusals.append((name, status, code, message, once)) }
    }

    func accept(_ name: String) { edit { $0.refusals.removeAll { $0.name == name } } }

    // MARK: What it heard

    var calls: [Call] { read(\.calls) }

    /// What came since the last time, as "alex act com.atproto.space.putRecord".
    func takeCalls() -> [String] {
        state.withLock { state in
            defer { state.calls = [] }
            return state.calls.map(\.description)
        }
    }

    func record(_ space: String?, _ did: String, _ collection: String, _ rkey: String = "self") -> JSONObject? {
        read { $0.rows(space, did, collection)[rkey]?.objectValue }
    }

    // MARK: Answering

    /// The answer to a request that came with `did`'s session; nil when it isn't about groups.
    func answer(_ request: HTTPRequest, as did: String) async throws -> HTTPResponse? {
        guard let call = Self.call(request, as: did) else { return nil }
        let (answer, gate) = state.withLock { state -> (Result<HTTPResponse, any Error>, FakeStoreServices.Gate?) in
            state.calls.append(call)
            let asked = call.route == "read" ? call.body["collections"]?.arrayValue?.compactMap(\.stringValue) ?? [] : []
            func isNamed(_ name: String) -> Bool { name == call.route || name == call.method || asked.contains(name) }
            var gate = state.held.firstIndex { isNamed($0.name) && ($0.did ?? did) == did }.map { state.held.remove(at: $0).gate }
            if let at = state.heldAt, at.call == state.calls.count {
                gate = at.gate
                state.heldAt = nil
            }
            if let at = state.refusals.firstIndex(where: { isNamed($0.name) }) {
                let refusal = state.refusals[at]
                if refusal.isOnce { state.refusals.remove(at: at) }
                return (Result { try Self.refused(XRPCError(status: refusal.status, code: refusal.code, message: refusal.message)) }, gate)
            }
            return (Result {
                do {
                    return try Self.reply(call, &state)
                } catch let error as XRPCError {
                    return try Self.refused(error)
                }
            }, gate)
        }
        try await gate?.wait()
        return try answer.get()
    }

    private static func call(_ request: HTTPRequest, as did: String) -> Call? {
        let body = request.method == .POST ? request.bodyJSON?.objectValue ?? [:]
            : Dictionary((URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, JSONValue.string($0.value ?? "")) }) { $1 }
        if request.path.hasPrefix("/groups/") {
            return Call(did: did, route: String(request.path.dropFirst(8)), method: body["method"]?.stringValue, group: body["group"]?.stringValue, body: body)
        }
        let space = body["space"]?.stringValue.flatMap { SpaceURI.parse($0) }
        let type = space?.type ?? body["spaceType"]?.stringValue ?? ""
        if request.path == "/spaces/read", type.hasPrefix("org.atgrp.") { return Call(did: did, route: "read", group: space?.authority, body: body) }
        if request.path == "/oauth/proxy", type.hasPrefix("org.atgrp."), let method = request.headers["X-XRPC-Method"] {
            return Call(did: did, route: "proxy", method: method, group: space?.authority, body: body)
        }
        return nil
    }

    private static func ok(_ data: JSONValue) throws -> HTTPResponse {
        try MockTransport.Answer.json(["success": true, "data": data]).get()
    }

    private static func refused(_ error: XRPCError) throws -> HTTPResponse {
        var body: JSONObject = ["success": false, "error": .string(error.message)]
        body["code"] = error.code.map(JSONValue.string)
        return try MockTransport.Answer.json(.object(body), status: error.status ?? 500).get()
    }

    private static func no(_ status: Int, _ code: String?, _ message: String? = nil) -> XRPCError {
        XRPCError(status: status, code: code, message: message ?? code ?? "")
    }

    private static func reply(_ call: Call, _ state: inout State) throws -> HTTPResponse {
        // `/groups/*` with the server's flag off.
        guard ["read", "proxy"].contains(call.route) || state.capabilities["groups"] != false else {
            throw no(503, "GroupsDisabled", "Groups are off on this server")
        }
        switch call.route {
        case "host": return try ok(.object(state.host))
        case "resolve", "login":
            let ref = AtGroups.cleanRef(call.group)
            guard let did = state.groups[ref] == nil ? state.groups.first(where: { $0.value.handle == ref })?.key : ref else { throw no(404, "GroupNotFound") }
            return try ok(call.route == "resolve"
                ? ["did": .string(did), "handle": .string(state.groups[did]?.handle ?? ""), "host": "https://groups.test", "hostDid": "did:web:groups.test"]
                : ["authUrl": "https://groups.test/oauth/authorize", "group": .string(did), "redirect_uri": call.body["redirect_uri"] ?? .null])
        case "session":
            let isIn = state.sessions.contains([call.did, call.group ?? ""])
            return try ok(["signedIn": .bool(isIn), "scope": isIn ? "atproto include:org.atgrp.authManageAdmin" : .null])
        case "logout":
            state.sessions.remove([call.did, call.group ?? ""])
            return try ok(["signedIn": false])
        case "upload":
            let type = call.body["encoding"]?.stringValue ?? "", bytes = call.body["blob"]?.stringValue.flatMap { Data(base64Encoded: $0) } ?? Data()
            guard ["image/png", "image/jpeg", "image/webp"].contains(type) else { throw no(400, nil, "A PNG, JPEG or WebP image is required") }
            guard (1 ... 2_000_000).contains(bytes.count) else { throw no(413, nil, "The image must be under 2 MB") }
            guard state.sessions.contains([call.did, call.group ?? ""]) else { throw no(401, "GROUP_SESSION_MISSING", "Sign in as the group to do this") }
            let cid = "bafkrei\(state.key())"
            state.blobs[cid] = (bytes, type)
            return try ok(["blob": ["$type": "blob", "ref": ["$link": .string(cid)], "mimeType": .string(type), "size": .int(bytes.count)]])
        case "blob":
            guard let blob = state.blobs[call.body["cid"]?.stringValue ?? ""] else { throw no(404, "BlobNotFound") }
            return HTTPResponse(status: 200, headers: ["content-type": blob.type], body: blob.data)
        case "act": return try ok(try act(call, &state))
        case "rpc": return try ok(try rpc(call, &state))
        case "read": return try ok(try read(call, state))
        case "proxy": return try ok(try proxied(call, &state))
        default: throw no(404, "NotFound")
        }
    }

    /// What a group's host does as the group.
    private static func act(_ call: Call, _ state: inout State) throws -> JSONValue {
        guard let group = call.group, let method = call.method.flatMap(GroupActMethod.init) else { throw no(400, "InvalidRequest") }
        let input = call.input ?? [:], params = call.params ?? [:]
        func text(_ key: String) -> String { (input[key] ?? params[key])?.stringValue ?? "" }
        let space = text("space"), at = SpaceURI.parse(space), collection = text("collection")
        // The server's own no, before any host is asked (`checkActTarget`).
        if [.getPublicRecord, .putPublicRecord, .deletePublicRecord].contains(method) {
            guard text("repo") == group, collection == AtGrp.declaration, text("rkey") == "self" else { throw no(403, nil, "Only the declaration") }
        } else if method.rawValue.hasPrefix("com.atproto.space."), method != .createSpace {
            guard let at else { throw no(400, nil, "A space is required") }
            guard at.authority == group || at.type == AtGrp.inbox && at.skey == "self" && [.createRecord, .deleteRecord].contains(method)
                && collection == AtGrp.invite else { throw no(403, nil, "Only the group's spaces, and invites in an inbox") }
        }
        guard state.groups[group] != nil else { throw no(404, "GroupNotFound") }
        guard state.sessions.contains([call.did, group]) else { throw no(401, "GROUP_SESSION_MISSING", "Sign in as the group to do this") }
        guard state.roles(call.did, in: group).contains(AtGrp.adminRole) else { throw no(403, "NotAuthorized") }
        switch method {
        case .createRecord, .putRecord:
            guard text("repo") == group else { throw no(403, "NotAuthorized", "Not the group's repo") }
            guard state.spaces[space] != nil else { throw no(400, "SpaceNotFound") }
            let key = method == .createRecord ? state.key() : text("rkey")
            let record = try record(input["record"], in: collection, key, of: group, state)
            state.put(record, space, group, collection, key)
            if collection == AtGrp.membership { state.groups[group]?.requests.removeAll { $0["member"]?.stringValue == key } }
            return ["uri": .string("\(space)/\(group)/\(collection)/\(key)"), "cid": "bafyrecord"]
        case .deleteRecord:
            guard text("repo") == group else { throw no(403, "NotAuthorized", "Not the group's repo") }
            state.delete(space, group, collection, text("rkey"))
            return [:]
        case .createSpace:
            guard !text("skey").isEmpty, text("skey").utf8.allSatisfy({ AtGrp.isLower($0) || AtGrp.isUpper($0) || AtGrp.isDigit($0) || "._~-".utf8.contains($0) }) else {
                throw no(400, "InvalidRequest", "Not a space key")
            }
            let made = "\(SpaceURI.prefix)\(group)/\(text("spaceType"))/\(text("skey"))"
            guard state.spaces[made] == nil else { throw no(400, "SpaceAlreadyExists") }
            state.spaces[made] = [:]
            state.policies[made] = input["policy"]?.objectValue
            state.put(["$type": .string(AtGrp.space), "space": .string(made), "createdAt": .string(now)], AtGroups.membersSpace(of: group)!, group, AtGrp.space, state.key())
            return ["space": .string(made)]
        case .getSpace:
            guard let policy = state.policies[space] else { throw no(400, "SpaceNotFound") }
            return ["space": .string(space), "policy": .object(policy)]
        case .updateSpace:
            guard input["policy"]?.objectValue?["$type"]?.stringValue == AtGrp.policy else { throw no(400, "UnsupportedPolicy") }
            state.policies[space] = input["policy"]?.objectValue
            return [:]
        case .listJoinRequests:
            let page = Int(text("cursor")) ?? 0
            guard page >= state.emptyPages else { return ["requests": [], "cursor": .string("\(page + 1)")] }
            return ["requests": .array((state.groups[group]?.requests ?? []).map(JSONValue.object))]
        case .denyJoinRequest:
            state.groups[group]?.requests.removeAll { $0["member"]?.stringValue == text("member") }
            return [:]
        case .getPublicRecord:
            guard state.groups[group]?.isListed == true else { throw no(400, "RecordNotFound", "Could not locate record") }
            return ["uri": .string("at://\(group)/\(AtGrp.declaration)/self"), "value": ["$type": .string(AtGrp.declaration)]]
        case .putPublicRecord, .deletePublicRecord:
            state.groups[group]?.isListed = method == .putPublicRecord
            return [:]
        case .getSession: return ["did": .string(group), "active": true]
        case .applyWrites, .deleteSpace, .getRecord, .listRecords: throw no(400, "InvalidRequest", "The app doesn't ask this")
        }
    }

    /// A record as the group's host takes one: the group's own, of the type its
    /// collection says, with what that type must have.
    private static func record(_ value: JSONValue?, in collection: String, _ rkey: String, of group: String, _ state: State) throws -> JSONObject {
        guard let record = value?.objectValue, record["$type"]?.stringValue == collection else { throw no(400, "InvalidRecord", "Not a \(collection)") }
        func has(_ key: String) -> Bool { !JSText.trim(record[key]?.stringValue ?? "").isEmpty }
        let isWhole = switch collection {
        case AtGrp.about: has("displayName")
        case AtGrp.rule: has("title")
        case AtGrp.role: AtGrp.isRoleId(rkey)
        case AtGrp.membership: AtGroups.isDID(rkey) && has("createdAt")
        default: true
        }
        guard isWhole else { throw no(400, "InvalidRecord", "\(collection) lacks something") }
        if collection == AtGrp.membership {
            let known = state.rows(AtGroups.membersSpace(of: group), group, AtGrp.role)
            for role in record["roles"]?.arrayValue ?? [] where known[role.stringValue ?? ""] == nil { throw no(400, "RoleNotFound") }
        }
        return record
    }

    /// What a group's host answers someone about themselves.
    private static func rpc(_ call: Call, _ state: inout State) throws -> JSONValue {
        guard let method = call.method.flatMap(GroupRPCMethod.init) else { throw no(400, "InvalidRequest") }
        let me = call.did, inbox = AtGroups.inbox(of: me)!, input = call.input ?? [:]
        if [.createGroup, .getActorInvites].contains(method), state.host["url"] == .null { throw no(503, "NoGroupHost", "This app has no group host") }
        switch method {
        case .createGroup:
            let handle = input["handle"]?.stringValue ?? ""
            guard !JSText.trim(input["displayName"]?.stringValue ?? "").isEmpty else { throw no(400, "InvalidRequest", "A name is required") }
            guard !state.groups.values.contains(where: { $0.handle == handle }) else { throw no(400, "HandleTaken") }
            let did = "did:plc:\(state.key())"
            make(did, handle, input["displayName"]?.stringValue ?? "", input["description"]?.stringValue ?? "",
                 input["joinPolicy"]?.stringValue.flatMap(AtGroupJoinPolicy.init) ?? .approval, &state)
            let members = AtGroups.membersSpace(of: did)!
            state.put(AtGroups.membershipRecord(roles: ["member", "admin"], createdAt: now), members, did, AtGrp.membership, me)
            return ["did": .string(did), "meta": .string(AtGroups.metaSpace(of: did)!), "members": .string(members)]
        case .getActorInvites:
            let rows = state.groups.sorted { $0.key < $1.key }.flatMap { did, group in
                state.rows(inbox, did, AtGrp.invite).values.map { invite -> JSONValue in
                    ["group": ["did": .string(did), "handle": .string(group.handle)], "message": invite.objectValue?["message"] ?? .null,
                     "createdAt": invite.objectValue?["createdAt"] ?? .null]
                }
            }
            return ["invites": .array(rows + state.hostOnly.map(JSONValue.object))]
        default: break
        }
        guard let did = call.group, let group = state.groups[did] else { throw no(404, "GroupNotFound") }
        let members = AtGroups.membersSpace(of: did)!, invites = state.rows(inbox, did, AtGrp.invite)
        func isMine(_ request: JSONObject) -> Bool { request["member"]?.stringValue == me }
        switch method {
        case .requestJoin:
            if let says = state.joinSays {
                state.joinSays = nil
                return ["status": .string(says)]
            }
            let policy = state.rows(AtGroups.metaSpace(of: did), did, AtGrp.config)["self"]?.objectValue?["joinPolicy"]
            if policy == "open" || !invites.isEmpty {
                state.put(AtGroups.membershipRecord(roles: [], createdAt: now), members, did, AtGrp.membership, me)
                for key in invites.keys { state.delete(inbox, did, AtGrp.invite, key) }
                return ["status": "admitted", "membership": ["uri": .string("\(members)/\(did)/\(AtGrp.membership)/\(me)")]]
            }
            guard policy != "invite" else { throw no(400, "JoinClosed") }
            var request: JSONObject = ["member": .string(me), "createdAt": .string(now)]
            request["message"] = input["message"]
            state.groups[did]?.requests = group.requests.filter { !isMine($0) } + [request]
            return ["status": "pending", "request": .object(request)]
        case .cancelJoinRequest:
            guard group.requests.contains(where: isMine) else { throw no(400, "JoinRequestNotFound") }
            state.groups[did]?.requests.removeAll(where: isMine)
            return [:]
        case .getJoinRequest:
            guard let mine = group.requests.first(where: isMine) else { throw no(404, "JoinRequestNotFound") }
            return ["request": .object(mine)]
        case .leaveGroup:
            guard !state.roles(me, in: did).isEmpty else { throw no(400, "NotAMember") }
            state.delete(members, did, AtGrp.membership, me)
            return [:]
        case .getGroup:
            var viewer: JSONObject = ["member": .bool(!state.roles(me, in: did).isEmpty)]
            if let grantable = group.grantable { viewer["grantable"] = .array(grantable.map { ["scope": .string($0)] }) }
            return ["group": ["did": .string(did), "handle": .string(group.handle), "viewer": .object(viewer)]]
        case .listInvites:
            let out = state.spaces.sorted { $0.key < $1.key }.filter { SpaceURI.parse($0.key)?.type == AtGrp.inbox }.flatMap { space, records in
                (records[did]?[AtGrp.invite] ?? [:]).sorted { $0.key < $1.key }.map { key, invite -> JSONValue in
                    ["uri": .string("\(space)/\(did)/\(AtGrp.invite)/\(key)"), "invitee": .string(SpaceURI.parse(space)?.authority ?? ""),
                     "message": invite.objectValue?["message"] ?? .null, "createdAt": invite.objectValue?["createdAt"] ?? .null]
                }
            }
            return ["invites": .array(out)]
        case .declineInvite:
            guard !invites.isEmpty else { throw no(404, "InviteNotFound") }
            for key in invites.keys { state.delete(inbox, did, AtGrp.invite, key) }
            return [:]
        case .deleteGroup:
            state.groups[did] = nil
            state.spaces = state.spaces.filter { SpaceURI.parse($0.key)?.authority != did }
            state.sessions = state.sessions.filter { $0.last != did }
            return ["tombstoned": true]
        case .createGroup, .getActorInvites: return .null
        }
    }

    /// `POST /spaces/read`: a members space is its members', a meta space
    /// whose its policy says, an inbox its owner's.
    private static func read(_ call: Call, _ state: State) throws -> JSONValue {
        let space = call.body["space"]?.stringValue ?? "", owner = SpaceURI.parse(space)?.authority ?? ""
        guard let records = state.spaces[space] else { throw no(400, "SpaceNotFound", "Space not found") }
        guard owner == call.did || !state.roles(call.did, in: owner).isEmpty || state.policies[space]?["publicRead"] == true else {
            throw no(403, "NotAuthorized")
        }
        let asked = call.body["dids"]?.arrayValue?.compactMap(\.stringValue) ?? records.keys.filter { !state.unheardOf.contains($0) }.sorted()
        let silent = asked.filter(state.silent.contains)
        var rows: [JSONValue] = []
        for did in asked where !silent.contains(did) {
            for collection in call.body["collections"]?.arrayValue?.compactMap(\.stringValue) ?? [] {
                for (key, value) in (records[did]?[collection] ?? [:]).sorted(by: { $0.key < $1.key }) {
                    rows.append(["did": .string(did), "collection": .string(collection), "rkey": .string(key), "cid": "bafyrecord",
                                 "uri": .string("\(space)/\(did)/\(collection)/\(key)"), "value": value])
                }
            }
        }
        return ["space": .string(space), "records": .array(rows), "members": .array(asked.map(JSONValue.string)), "partial": .bool(!silent.isEmpty),
                "failures": .array(silent.map { ["did": .string($0), "error": "No answer"] })]
    }

    /// The person's own calls about groups' spaces, at their own host.
    private static func proxied(_ call: Call, _ state: inout State) throws -> JSONValue {
        func text(_ key: String) -> String { call.body[key]?.stringValue ?? "" }
        let space = text("space")
        switch call.method {
        case "com.atproto.space.listSpaces":
            let mine = state.spaces.filter { SpaceURI.parse($0.key)?.type == text("spaceType") && $0.value[call.did] != nil }.keys.sorted()
            return ["spaces": .array(mine.map { ["space": .string($0)] })]
        case "com.atproto.space.createSpace":
            let made = "\(SpaceURI.prefix)\(call.did)/\(text("spaceType"))/\(text("skey"))"
            guard state.spaces[made] == nil else { throw no(400, "SpaceAlreadyExists") }
            state.spaces[made] = [:]
            state.policies[made] = call.body["policy"]?.objectValue
            return ["space": .string(made)]
        case "com.atproto.space.putRecord":
            guard text("repo") == call.did else { throw no(403, "NotAuthorized") }
            state.put(call.body["record"]?.objectValue ?? [:], space, call.did, text("collection"), text("rkey"))
            return ["uri": .string("\(space)/\(call.did)/\(text("collection"))/\(text("rkey"))"), "cid": "bafyrecord"]
        case "com.atproto.space.deleteRecord":
            guard text("repo") == call.did else { throw no(403, "NotAuthorized") }
            state.delete(space, call.did, text("collection"), text("rkey"))
            return [:]
        default: throw no(501, "MethodNotImplemented")
        }
    }

    /// The app's own spaces an account's host lists for it, of one type: a
    /// group's tracker space for whoever is in the group. Not one of `calls`.
    func appSpaces(_ request: HTTPRequest, as did: String) throws -> HTTPResponse? {
        guard request.path == "/oauth/proxy", request.headers["X-XRPC-Method"] == "com.atproto.space.listSpaces" else { return nil }
        let items = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let type = items.first { $0.name == "spaceType" }?.value
        let found = read { state in
            state.spaces.keys.sorted().filter { uri in
                guard let at = SpaceURI.parse(uri), at.type == type else { return false }
                return at.authority == did || !state.roles(did, in: at.authority).isEmpty
            }
        }
        return try Self.ok(["spaces": .array(found.map { ["space": .string($0)] })])
    }

    /// The AppView's list of the groups that asked to be found. Not one of
    /// `calls`; "declared" holds it.
    func declared() async throws -> HTTPResponse {
        let gate = state.withLock { state in state.held.firstIndex { $0.name == "declared" }.map { state.held.remove(at: $0).gate } }
        try await gate?.wait()
        let rows = read(\.groups).filter(\.value.isListed).sorted { $0.key < $1.key }.map { did, group -> JSONValue in
            ["did": .string(did), "handle": .string(group.handle), "indexed_at": .string(Self.now)]
        }
        return try MockTransport.Answer.json(.array(rows)).get()
    }
}

/// A client over a `GroupBackend`, signed in as one of several accounts, and
/// what the group code is built from. A token is "tok-" and the account's name.
struct GroupRig {
    let backend: GroupBackend
    let net: MockTransport
    let device: BFFRig.Device
    let kv: MemoryKeyValueStore
    let tokens: InMemorySessionTokenStore
    let client: BFFClient
    let spaces: SpaceService
    let db: AppViewClient?
    let ids = SequenceIDSource()

    /// `others` are signed in on the device too.
    static func signedIn(_ backend: GroupBackend = GroupBackend(), as did: String = GroupBackend.alex, others: [String] = [GroupBackend.blair]) async -> GroupRig {
        let rig = GroupRig(did, others: others, backend)
        _ = await rig.client.initialize()
        return rig
    }

    static func token(_ did: String) -> String { "tok-\(did.split(separator: ":").last ?? "")" }

    private init(_ did: String, others: [String], _ backend: GroupBackend) {
        self.backend = backend
        let accounts = Dictionary(([did] + others).map { (Self.token($0), $0) }) { $1 }
        net = MockTransport { try await Self.answer($0, accounts, backend) }
        device = BFFRig.Device(offline: false, now: BFFRig.now)
        kv = MemoryKeyValueStore()
        tokens = InMemorySessionTokenStore(tokens: Dictionary(accounts.map { ($1, $0) }) { $1 }, active: did)
        let config = AppConfig(backendURL: URL(string: BFFRig.backend), supabaseURL: URL(string: "https://db.test"), supabaseAnonKey: "anon",
                               webAppURL: URL(string: "https://app.test"), oauthCallbackURL: BFFRig.callback)
        let device = device
        client = BFFClient(config: config, transport: net, tokens: tokens, kv: kv, isKnownOffline: { device.offline }, clock: device)
        spaces = SpaceService(agent: client.agent, client: client, cache: SpaceSupportCache(kv: kv) { device.now() }, ids: ids, clock: device)
        db = AppViewClient(config: config, transport: net) { _ in }
    }

    func service(_ did: String = GroupBackend.alex) -> AtGroupService {
        AtGroupService(did: did, client: client, spaces: spaces, db: db, ids: ids, clock: device)
    }

    /// The app moves to another account signed in here, as a switch does it:
    /// the client first. The stores are the caller's.
    func switchTo(_ did: String) async {
        _ = await client.switchTo(did)
        _ = await client.open(did)
    }

    private static func answer(_ request: HTTPRequest, _ accounts: [String: String], _ backend: GroupBackend) async throws -> HTTPResponse {
        if request.path == "/rest/v1/trackerapp_group_declarations" { return try await backend.declared() }
        guard let did = request.bearer.flatMap({ accounts[$0] }), !backend.read({ $0.ended.contains(did) }) else {
            return try MockTransport.Answer.json(["success": false, "authenticated": false, "error": "Session expired"], status: 401).get()
        }
        switch request.path {
        case "/oauth/session":
            var session = BFFRig.session(did).objectValue ?? [:]
            session["capabilities"] = .object(backend.read(\.capabilities))
            return try MockTransport.Answer.json(.object(session)).get()
        case "/oauth/logout":
            // It gives back their sessions as groups with their own.
            backend.edit { state in state.sessions = state.sessions.filter { $0.first != did } }
            return try MockTransport.Answer.json(["success": true]).get()
        default:
            return try await backend.answer(request, as: did) ?? backend.appSpaces(request, as: did) ?? MockTransport.Answer.json(["success": false, "error": "Not found"], status: 404).get()
        }
    }
}
