// The host of a preview's Atmosphere Groups, and the backend in front of it
// (docs/ios/README.md A4.3, `-groups`): `/groups/*` as
// `backend/api/groups/[action].js` takes it and `scripts/preview/groups.mjs`
// answers it, and who may read a group's spaces. The records are
// `PreviewHost`'s, so what is written as a group is there for `/spaces/read`.
//
// A group's host approves a sign-in as the group at once, or turns it down
// (`-group-session denied`). Nothing it can't answer comes back an empty
// success: a call the backend or a host would refuse is refused, in its words.
//
// Where it isn't the web's fake:
// - A sign-in says where it will end (`redirect_uri`) and names the group on
//   the way back, as the backend does. A session is one person's.
// - A membership written for someone who asked ends their request: that is how
//   an admin lets them in.
// - A group is private to its members when it is made so (`metaPublicRead`).
// - A deleted group's spaces go with it, and a group's tracker space is read
//   by its members alone.
// - A write needs a space the group has, a record of its collection and its
//   key.

#if DEBUG
import Foundation
import Synchronization

final class PreviewGroupHost: Sendable {
    /// One request to `/groups/<action>`.
    struct Call {
        enum Caller { case nobody, stranger, person(String) }

        var action: String
        var method: HTTPMethod
        var query: [(String, String)] = []
        var body: JSONObject = [:]
        /// Whose session it carries.
        var caller: Caller

        func query(_ name: String) -> String { query.first { $0.0 == name }?.1 ?? "" }

        /// Reads what only running a group does: who may use one of its spaces,
        /// whether apps can find it, the invites it has out.
        var isRunningRead: Bool {
            let method = body["method"]?.stringValue
            return action == "act" && ["com.atproto.space.getSpace", "com.atproto.repo.getRecord"].contains(method) || action == "rpc" && method == AtGrp.listInvites
        }
    }

    /// Whether someone may read one of a group's spaces.
    enum Reading { case allowed, refused, missing }

    private struct Refusal: Error {
        var status: Int
        var words: String
        var code: String?
        var endsSession = false

        init(_ status: Int, _ words: String, _ code: String? = nil, endsSession: Bool = false) {
            (self.status, self.words, self.code, self.endsSession) = (status, words, code, endsSession)
        }

        static let noGroup = Refusal(404, "That group could not be found", "GroupNotFound")
        static let noDID = Refusal(400, "A group DID is required")
        static let noSpace = Refusal(400, "Space not found", "SpaceNotFound")
        static let notReader = Refusal(403, "Not authorized to read this space", "NotAuthorized")
        static func invalid(_ words: String) -> Refusal { Refusal(400, words, "InvalidRequest") }
    }

    private struct Session: Hashable {
        var person: String
        var group: String
    }

    private struct State {
        /// In the web's order.
        var groups: [PreviewGroups.Group]
        /// Every space they have, and its policy.
        var spaces: [String: JSONObject] = [:]
        var gone: Set<String> = []
        var sessions: Set<Session> = []
        var made = 0
    }

    private let state: Mutex<State>
    private let fixture: PreviewGroups
    private let host: PreviewHost
    private let clock: any StoreClock
    private let session: PreviewArguments.GroupSession?

    /// - Parameter owner: whose `session` it is from the start.
    init(_ groups: PreviewGroups, over host: PreviewHost, clock: any StoreClock, owner: String, session: PreviewArguments.GroupSession? = nil) {
        fixture = groups
        self.host = host
        self.clock = clock
        self.session = session
        var state = State(groups: groups.groups)
        for group in groups.groups {
            state.spaces[Self.space(group.did, AtGrp.meta)] = group.metaPolicy ?? Self.metaPolicy(isPublic: true)
            state.spaces[Self.space(group.did, AtGrp.members)] = AtGroupPolicy.trackerSpace.json
        }
        for row in groups.repos.rows where row.collection == AtGrp.space {
            guard let made = row.value["space"]?.stringValue else { continue }
            state.spaces[made] = AtGroupPolicy.trackerSpace.json
        }
        if session == .signedIn, let first = groups.groups.first { state.sessions.insert(Session(person: owner, group: first.did)) }
        self.state = Mutex(state)
    }

    /// What `/oauth/session` says it can do.
    var capabilities: JSONObject { ["groups": true, "groupHost": fixture.host["host"] ?? .null, "groupGrant": true] }

    // MARK: Reading a space

    /// nil: it is no group's. A group's profile is for anyone unless its policy
    /// says otherwise; the rest is for its members (`refuses`).
    func reading(_ space: String, as person: String?) -> Reading? {
        guard let at = SpaceURI.parse(space) else { return nil }
        return state.withLock { state in
            if state.gone.contains(at.authority) { return .missing }
            guard state.groups.contains(where: { $0.did == at.authority }) else { return nil }
            guard let policy = state.spaces[at.spaceUri] else { return .missing }
            let isMember = person.map { membership(of: $0, in: at.authority) != nil } ?? false
            return isMember || at.type == AtGrp.meta && AtGroupPolicy(json: policy).publicRead ? .allowed : .refused
        }
    }

    /// Someone's roles in a group; nil for no member of it.
    private func membership(of person: String, in group: String) -> [String]? {
        host.record(Self.repo(group, AtGrp.members), AtGrp.membership, person)
            .map { ($0.value["roles"]?.arrayValue ?? []).compactMap(\.stringValue) }
    }

    // MARK: Answers

    func answer(_ call: Call) -> HTTPResponse {
        do throws(Refusal) {
            // The backend tells a picture's request apart before the others.
            guard ["host", "resolve", "login", "session", "logout", "act", "upload", "rpc", "blob"].contains(call.action) else {
                throw Refusal(404, "Not found")
            }
            let isWrite = ["logout", "act", "upload", "rpc"].contains(call.action)
            guard (call.method == .POST) == isWrite else { throw Refusal(405, "Method not allowed") }
            let person: String
            switch call.caller {
            case .nobody: throw Refusal(401, "Missing authorization")
            case .stranger: throw Refusal(401, "Invalid or expired session", endsSession: true)
            case .person(let did): person = did
            }
            if call.action == "blob" { return try picture(call, person) }
            let data = try state.withLock { state throws(Refusal) in try answer(call, person, &state) }
            return PreviewTransport.ok(data)
        } catch {
            var body: JSONObject = ["success": false, "error": .string(error.words)]
            if let code = error.code { body["code"] = .string(code) }
            if error.endsSession { body["authenticated"] = false }
            return .previewJSON(.object(body), status: error.status)
        }
    }

    private func answer(_ call: Call, _ person: String, _ state: inout State) throws(Refusal) -> JSONObject {
        let body = call.body
        switch call.action {
        case "host":
            return fixture.host
        case "resolve":
            let group = try state.groups[find(call.query("group"), in: state)]
            return ["did": .string(group.did), "handle": .string(group.handle), "host": fixture.host["url"] ?? .null, "hostDid": fixture.host["did"] ?? .null]
        case "login":
            return try login(call, person, &state)
        case "session":
            let session = Session(person: person, group: try Self.did(call.query("group")))
            let isIn = state.sessions.contains(session)
            return ["signedIn": .bool(isIn), "scope": isIn ? "atproto include:org.atgrp.authManageAdmin" : .null]
        case "logout":
            state.sessions.remove(Session(person: person, group: try Self.did(body["group"]?.stringValue)))
            return ["signedIn": false]
        case "act":
            return try act(body, person, &state)
        case "upload":
            return try upload(body, person, state)
        default:
            return try rpc(body, person, &state)
        }
    }

    /// `resolveGroup`: where a group named by its handle or DID is in the list.
    private func find(_ ref: String?, in state: State) throws(Refusal) -> Int {
        guard AtGroups.isRef(ref) else { throw Refusal(400, "Name a group by its handle or DID", "InvalidGroup") }
        let name = AtGroups.cleanRef(ref)
        guard let at = state.groups.firstIndex(where: { $0.did == name || $0.handle == name }) else { throw .noGroup }
        return at
    }

    private static func did(_ text: String?) throws(Refusal) -> String {
        guard let text, AtGroups.isDID(text) else { throw .noDID }
        return text
    }

    // MARK: The session as a group

    /// The host's own page is one that has answered: `PreviewAuthenticator`
    /// takes the way back out of its address.
    private func login(_ call: Call, _ person: String, _ state: inout State) throws(Refusal) -> JSONObject {
        let group = try state.groups[find(call.query("group"), in: state)].did
        // Anywhere but the app's own address, the backend ends the trip on the website.
        let asked = call.query("redirect_uri")
        let home = AppConfig.defaultOAuthCallback.absoluteString
        let back = asked == home ? home : PreviewTransport.webApp
        var said: QueryItems = [("group-signin", .string("done")), ("group", .string(group))]
        if session == .denied {
            said = [("group-signin", .string("failed")), ("error", .string(Self.denied))]
        } else {
            state.sessions.insert(Session(person: person, group: group))
        }
        let returned = "\(back)?\(FormURLEncoding.query(items: said))"
        return ["authUrl": .string("\(PreviewTransport.pds)/oauth/authorize?" + FormURLEncoding.query(items: [("return", .string(returned))])),
                "group": .string(group), "redirect_uri": .string(back)]
    }

    /// The OAuth client's words for a sign-in its server refused.
    static let denied = "The request was denied"

    /// The group's place, for someone who holds a session as it.
    private func signedIn(as did: String, _ person: String, _ state: State) throws(Refusal) -> Int {
        let at = try find(did, in: state)
        guard state.sessions.contains(Session(person: person, group: did)) else {
            throw Refusal(401, "Sign in as the group to do this", "GROUP_SESSION_MISSING")
        }
        return at
    }

    // MARK: As the group

    /// `ACT_METHODS`.
    private static let actMethods: Set<String> = Set(["createRecord", "putRecord", "deleteRecord", "applyWrites", "createSpace", "updateSpace",
                                                      "deleteSpace", "getSpace", "getRecord", "listRecords"].map { "com.atproto.space.\($0)" }
        + ["getRecord", "putRecord", "deleteRecord"].map { "com.atproto.repo.\($0)" }
        + ["com.atproto.server.getSession", AtGrp.listJoinRequests, AtGrp.denyJoinRequest])

    private func act(_ body: JSONObject, _ person: String, _ state: inout State) throws(Refusal) -> JSONObject {
        let did = try Self.did(body["group"]?.stringValue), method = body["method"]?.stringValue ?? ""
        let input = body["input"]?.objectValue ?? [:], params = body["params"]?.objectValue ?? [:]
        guard Self.actMethods.contains(method) else { throw .invalid("Not a method the app calls as a group: \(method)") }
        try Self.checkTarget(method, group: did, input: input, params: params)
        let at = try signedIn(as: did, person, state)
        switch method {
        case "com.atproto.space.putRecord", "com.atproto.space.createRecord":
            return try write(input, isNew: method.hasSuffix("createRecord"), at, &state)
        case "com.atproto.space.deleteRecord":
            let space = try writable(input, by: did, state)
            guard let collection = Self.text(input, "collection"), let rkey = Self.text(input, "rkey") else { throw .invalid("collection and rkey are required") }
            host.remove(PreviewHost.Repo(did: did, space: space), collection, rkey)
            return [:]
        case "com.atproto.space.createSpace":
            return try createSpace(input, did, &state)
        case "com.atproto.space.getSpace":
            guard let space = Self.text(params, "space") else { throw .invalid("space is required") }
            guard let policy = state.spaces[space] else { throw .noSpace }
            return ["space": .string(space), "policy": .object(policy)]
        case "com.atproto.space.updateSpace":
            guard let space = Self.text(input, "space") else { throw .invalid("space is required") }
            guard state.spaces[space] != nil else { throw .noSpace }
            state.spaces[space] = try Self.policy(input)
            return [:]
        // Its declaration in its public repo: Who can find it.
        case "com.atproto.repo.getRecord":
            guard state.groups[at].isDeclared else { throw Refusal(400, "Could not locate record", "RecordNotFound") }
            return ["uri": .string(Self.declaration(of: did)), "value": ["$type": .string(AtGrp.declaration)]]
        case "com.atproto.repo.putRecord":
            _ = try Self.record(input, of: AtGrp.declaration)
            state.groups[at].isDeclared = true
            return ["uri": .string(Self.declaration(of: did)), "cid": "bafyreipreviewdecl"]
        case "com.atproto.repo.deleteRecord":
            state.groups[at].isDeclared = false
            return [:]
        case AtGrp.listJoinRequests:
            return ["requests": .array(state.groups[at].requests.map(JSONValue.object))]
        case AtGrp.denyJoinRequest:
            guard let member = Self.text(input, "member"), AtGroups.isDID(member) else { throw .invalid("member must be a valid did") }
            state.groups[at].forget(member)
            return [:]
        case "com.atproto.server.getSession":
            return ["did": .string(did), "handle": .string(state.groups[at].handle), "active": true]
        default:
            // The backend passes it on, and the app never asks it.
            throw .invalid("Not a method the app calls as a group: \(method)")
        }
    }

    /// `checkActTarget`: a group writes in its own spaces, an invite in
    /// someone's inbox, and its public repo's declaration.
    private static func checkTarget(_ method: String, group: String, input: JSONObject, params: JSONObject) throws(Refusal) {
        if method.hasPrefix("com.atproto.repo.") {
            let on = method.hasSuffix("getRecord") ? params : input
            guard text(on, "repo") == group, text(on, "collection") == AtGrp.declaration, text(on, "rkey") == "self" else {
                throw Refusal(403, "As the group, the app writes to its public repo only to list it for finding")
            }
            return
        }
        guard method != "com.atproto.space.createSpace" else { return }
        guard let space = text(input, "space") ?? text(params, "space") else {
            guard method.hasPrefix("com.atproto.space.") else { return }
            throw Refusal(400, "A space is required")
        }
        guard let at = SpaceURI.parse(space) else { throw Refusal(400, "Not a space URI") }
        let isInvite = at.type == AtGrp.inbox && at.skey == "self" && text(input, "collection") == AtGrp.invite
            && ["com.atproto.space.createRecord", "com.atproto.space.deleteRecord"].contains(method)
        guard at.authority == group || isInvite else {
            throw Refusal(403, "As the group, the app writes only in the group’s spaces and invites in someone’s inbox")
        }
    }

    /// The space a write names: one the group has, or an inbox it is inviting into.
    private func writable(_ input: JSONObject, by group: String, _ state: State) throws(Refusal) -> String {
        guard Self.text(input, "repo") == group else { throw .invalid("repo must be the group's own") }
        guard let space = Self.text(input, "space"), let at = SpaceURI.parse(space), at.spaceUri == space else { throw .invalid("space must be a valid space URI") }
        guard at.authority != group || state.spaces[space] != nil else { throw .noSpace }
        return space
    }

    private func write(_ input: JSONObject, isNew: Bool, _ at: Int, _ state: inout State) throws(Refusal) -> JSONObject {
        let group = state.groups[at], space = try writable(input, by: group.did, state)
        guard let collection = Self.text(input, "collection") else { throw .invalid("collection is required") }
        guard let rkey = Self.text(input, "rkey") ?? (isNew ? host.ids.tid() : nil) else { throw .invalid("rkey is required") }
        let record = try Self.record(input, of: collection)
        let made = host.put(record, in: PreviewHost.Repo(did: group.did, space: space), collection, rkey)
        if collection == AtGrp.config, let policy = Self.text(record, "joinPolicy") { state.groups[at].policy = policy }
        if collection == AtGrp.membership { state.groups[at].forget(rkey) }
        return ["uri": .string(made.uri), "cid": .string(made.cid ?? ""), "validationStatus": "valid"]
    }

    /// Makes a space, and lists it among the group's.
    private func createSpace(_ input: JSONObject, _ group: String, _ state: inout State) throws(Refusal) -> JSONObject {
        let skey = Self.text(input, "skey") ?? host.ids.tid()
        guard let type = Self.text(input, "spaceType"), let made = SpaceURI.build(authority: group, type: type, skey: skey) else {
            throw .invalid("spaceType is required")
        }
        guard type != AtGrp.trackerSpaceType || TID.isTID(skey) else { throw .invalid("skey does not match the space type's key") }
        let policy = try Self.policy(input)
        guard state.spaces[made] == nil else { throw Refusal(400, "Space already exists", "SpaceAlreadyExists") }
        state.spaces[made] = policy
        host.open([PreviewHost.Space(uri: made, type: type, skey: skey, policy: policy)], members: [made: []])
        host.put(["$type": .string(AtGrp.space), "space": .string(made), "createdAt": .string(now)],
                 in: Self.repo(group, AtGrp.members), AtGrp.space, host.ids.tid())
        return ["space": .string(made)]
    }

    private func upload(_ body: JSONObject, _ person: String, _ state: State) throws(Refusal) -> JSONObject {
        let did = try Self.did(body["group"]?.stringValue), encoding = body["encoding"]?.stringValue ?? ""
        guard ["image/png", "image/jpeg", "image/webp"].contains(encoding) else { throw Refusal(400, "A PNG, JPEG or WebP image is required") }
        let bytes = Data(base64Encoded: body["blob"]?.stringValue ?? "") ?? Data()
        guard 1 ... 2_000_000 ~= bytes.count else { throw Refusal(413, "The image must be under 2 MB") }
        _ = try signedIn(as: did, person, state)
        let cid = host.upload(PreviewHost.Blob(type: encoding, data: bytes), to: did)
        return ["blob": ["$type": "blob", "ref": ["$link": .string(cid)], "mimeType": .string(encoding), "size": .int(bytes.count)]]
    }

    // MARK: As the person

    private func rpc(_ body: JSONObject, _ person: String, _ state: inout State) throws(Refusal) -> JSONObject {
        let method = body["method"]?.stringValue ?? ""
        let input = body["input"]?.objectValue ?? [:], params = body["params"]?.objectValue ?? [:]
        let inbox = Self.space(person, AtGrp.inbox)
        func invites(from group: String) -> [RepoRecord] { host.records(PreviewHost.Repo(did: group, space: inbox), AtGrp.invite) }
        func forgetInvites(from group: String) {
            for row in invites(from: group) { host.remove(PreviewHost.Repo(did: group, space: inbox), AtGrp.invite, row.rkey) }
        }

        switch method {
        case AtGrp.createGroup:
            return try createGroup(input, person, &state)
        case AtGrp.getActorInvites:
            return ["invites": .array(state.groups.flatMap { group in
                invites(from: group.did).map { row in
                    Self.said(row, ["group": ["did": .string(group.did), "handle": .string(group.handle), "displayName": .string(group.name)]])
                }
            })]
        case AtGrp.requestJoin, AtGrp.cancelJoinRequest, AtGrp.getJoinRequest, AtGrp.leaveGroup, AtGrp.getGroup, AtGrp.listInvites,
             AtGrp.declineInvite, AtGrp.deleteGroup:
            break
        default:
            throw .invalid("Not a group method the app calls for you: \(method)")
        }

        let at = try find(Self.text(body, "group") ?? Self.text(input, "group") ?? Self.text(params, "group"), in: state)
        let group = state.groups[at], members = Self.repo(group.did, AtGrp.members)
        let asked = group.requests.first { $0["member"]?.stringValue == person }
        switch method {
        case AtGrp.requestJoin:
            if group.policy == AtGroupJoinPolicy.open.rawValue || !invites(from: group.did).isEmpty {
                let made = host.put(AtGroups.membershipRecord(roles: [], createdAt: now), in: members, AtGrp.membership, person)
                forgetInvites(from: group.did)
                state.groups[at].forget(person)
                return ["status": "admitted", "membership": ["uri": .string(made.uri), "cid": .string(made.cid ?? "")]]
            }
            guard group.policy != AtGroupJoinPolicy.invite.rawValue else { throw Refusal(400, "The group is invite-only.", "JoinClosed") }
            var request: JSONObject = ["member": .string(person), "createdAt": .string(now)]
            if let message = Self.text(input, "message") { request["message"] = .string(message) }
            state.groups[at].forget(person)
            state.groups[at].requests.append(request)
            return ["status": "pending", "request": .object(request)]
        case AtGrp.cancelJoinRequest:
            guard asked != nil else { throw Refusal(400, "No request", "JoinRequestNotFound") }
            state.groups[at].forget(person)
            return [:]
        case AtGrp.getJoinRequest:
            guard let asked else { throw Refusal(404, "No request", "JoinRequestNotFound") }
            return ["request": .object(asked)]
        case AtGrp.leaveGroup:
            host.remove(members, AtGrp.membership, person)
            return [:]
        case AtGrp.getGroup:
            let roles = membership(of: person, in: group.did)
            let scopes = roles?.contains(AtGrp.adminRole) == true ? fixture.grantable : []
            return ["group": ["did": .string(group.did), "handle": .string(group.handle), "viewer": [
                "member": .bool(roles != nil), "grantable": .array(scopes.map { ["scope": .string($0)] }),
            ]]]
        case AtGrp.listInvites:
            let out = host.records(of: group.did, in: AtGrp.inbox, AtGrp.invite).map { row in
                Self.said(row, ["uri": .string(row.uri), "invitee": .string(SpaceURI.parse(row.uri)?.authority ?? "")])
            }
            return ["invites": .array(out.sorted { Self.sentAt($0) > Self.sentAt($1) })]
        case AtGrp.declineInvite:
            guard !invites(from: group.did).isEmpty else { throw Refusal(404, "No invite", "InviteNotFound") }
            forgetInvites(from: group.did)
            return [:]
        default:
            state.groups.remove(at: at)
            state.gone.insert(group.did)
            state.sessions = state.sessions.filter { $0.group != group.did }
            for space in state.spaces.keys where AtGroups.groupDid(ofSpace: space) == group.did {
                state.spaces[space] = nil
                host.close(space)
            }
            return ["tombstoned": true]
        }
    }

    /// Starts a group, whoever asks its first admin.
    private func createGroup(_ input: JSONObject, _ person: String, _ state: inout State) throws(Refusal) -> JSONObject {
        let handle = Self.text(input, "handle") ?? "", name = Self.text(input, "displayName") ?? ""
        let domains = (fixture.host["domains"]?.arrayValue ?? []).compactMap(\.stringValue)
        guard domains.contains(where: { handle.hasSuffix($0) && AtGrp.isAddress(String(handle.dropLast($0.count))) }) else {
            throw Refusal(400, "Invalid handle", "InvalidHandle")
        }
        guard !name.isEmpty else { throw .invalid("displayName is required") }
        guard !state.groups.contains(where: { $0.handle == handle }) else { throw Refusal(400, "Handle taken", "HandleTaken") }
        state.made += 1
        let did = "did:plc:preview7group7made\(state.made)"
        let policy = Self.text(input, "joinPolicy") ?? AtGroupJoinPolicy.approval.rawValue
        let meta = Self.repo(did, AtGrp.meta), members = Self.repo(did, AtGrp.members)
        state.groups.append(PreviewGroups.Group(did: did, handle: handle, name: name, policy: policy))
        state.spaces[Self.space(did, AtGrp.meta)] = Self.metaPolicy(isPublic: input["metaPublicRead"] != .bool(false))
        state.spaces[Self.space(did, AtGrp.members)] = AtGroupPolicy.trackerSpace.json

        var about: JSONObject = ["$type": .string(AtGrp.about), "displayName": .string(name)]
        if let description = Self.text(input, "description") { about["description"] = .string(description) }
        host.put(about, in: meta, AtGrp.about, "self")
        host.put(["$type": .string(AtGrp.config), "joinPolicy": .string(policy)], in: meta, AtGrp.config, "self")
        host.put(["$type": .string(AtGrp.role), "permissions": [.string(AtGrp.PermissionSet.admin), "space:*?manage=create&manage=delete"], "canAssign": ["*"]],
                 in: members, AtGrp.role, AtGrp.adminRole)
        host.put(["$type": .string(AtGrp.role), "default": true, "permissions": []], in: members, AtGrp.role, AtGrp.memberRole)
        host.put(AtGroups.membershipRecord(roles: [AtGrp.adminRole], createdAt: now), in: members, AtGrp.membership, person)
        return ["did": .string(did), "meta": .string(Self.space(did, AtGrp.meta)), "members": .string(Self.space(did, AtGrp.members))]
    }

    // MARK: A picture

    private func picture(_ call: Call, _ person: String) throws(Refusal) -> HTTPResponse {
        let cid = call.query("cid"), space = SpaceURI.parse(call.query("space"))
        guard let space, space.did == nil, AtGroups.isDID(call.query("repo")), 20 ... 120 ~= cid.utf8.count,
              cid.utf8.allSatisfy({ (0x32 ... 0x37).contains($0) || (0x61 ... 0x7A).contains($0 | 0x20) }) else {
            throw Refusal(400, "A space, a repo and a CID are required")
        }
        switch reading(space.spaceUri, as: person) {
        case .allowed: break
        case .refused: throw .notReader
        case .missing: throw .noSpace
        case nil: guard host.spaces.contains(where: { $0.uri == space.spaceUri }) else { throw .noSpace }
        }
        let held = host.blob(cid) ?? fixture.picture
        return HTTPResponse(status: 200, headers: ["Content-Type": held.type, "Cache-Control": "no-store"], body: held.data)
    }

    // MARK: Words and shapes

    private var now: String { ISOTime.string(clock.now()) }

    private static func space(_ did: String, _ type: String) -> String { "\(SpaceURI.prefix)\(did)/\(type)/self" }
    /// The group's own repo in one of its two spaces.
    private static func repo(_ group: String, _ type: String) -> PreviewHost.Repo { PreviewHost.Repo(did: group, space: space(group, type)) }
    private static func declaration(of group: String) -> String { buildAtUri(did: group, collection: AtGrp.declaration, rkey: "self") }

    private static func metaPolicy(isPublic: Bool) -> JSONObject {
        var out: JSONObject = ["$type": .string(AtGrp.policy), "grants": [["role": .string(AtGrp.memberRole), "read": true]]]
        if isPublic { out["publicRead"] = true }
        return out
    }

    /// A string with something in it.
    private static func text(_ o: JSONObject, _ name: String) -> String? {
        o[name]?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
    }

    private static func policy(_ input: JSONObject) throws(Refusal) -> JSONObject {
        guard let policy = input["policy"]?.objectValue, text(policy, "$type") == AtGrp.policy else {
            throw Refusal(400, "Unsupported policy", "UnsupportedPolicy")
        }
        return policy
    }

    private static func record(_ input: JSONObject, of collection: String) throws(Refusal) -> JSONObject {
        guard let record = input["record"]?.objectValue else { throw .invalid("record is required") }
        guard text(record, "$type") == collection else { throw .invalid("Invalid $type: expected \(collection)") }
        return record
    }

    /// An invite as the host lists it: what it said, and when.
    private static func said(_ row: RepoRecord, _ more: JSONObject) -> JSONValue {
        var out = more
        for key in ["message", "createdAt"] { if let value = row.value[key] { out[key] = value } }
        return .object(out)
    }

    private static func sentAt(_ invite: JSONValue) -> String { invite.objectValue?["createdAt"]?.stringValue ?? "" }
}

extension PreviewGroups.Group {
    /// Someone's request, answered one way or the other.
    fileprivate mutating func forget(_ member: String) {
        requests.removeAll { $0["member"]?.stringValue == member }
    }
}
#endif
