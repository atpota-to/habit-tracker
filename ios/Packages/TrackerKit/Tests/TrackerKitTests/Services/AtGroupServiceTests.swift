// `AtGroupService` against `src/services/groupService.js`, call by call
// (docs/ios/port/03-services.md §2.8.17): what each sends, word for word, and
// what an answer that is short, missing or refused means.

import Foundation
import Testing
@testable import TrackerKit

struct AtGroupServiceTests {
    private static let alex = GroupBackend.alex, blair = GroupBackend.blair, casey = GroupBackend.casey
    private static let crew = GroupBackend.crew, walkers = GroupBackend.walkers
    private static let meta = "at:space/did:plc:crew/org.atgrp.meta/self", members = "at:space/did:plc:crew/org.atgrp.members/self"
    private static let now = GroupBackend.now
    private static let down = XRPCError(status: 502, code: nil, message: "down")

    /// alex, signed in as the Crew.
    private func inTheCrew(_ backend: GroupBackend = GroupBackend()) async -> GroupRig {
        backend.approve(Self.crew, as: Self.alex)
        return await .signedIn(backend)
    }

    /// The body of the last call to a method, and who it went as.
    private func sent(_ rig: GroupRig, _ method: String) throws -> (route: String, body: JSONObject) {
        let call = try #require(rig.backend.calls.last { $0.method == method })
        #expect(call.did == Self.alex)
        return (call.route, call.body)
    }

    // MARK: As the person

    @Test func whichGroups() async throws {
        let rig = await GroupRig.signedIn(), service = rig.service()
        #expect(try await service.myGroups() == [Self.crew])
        #expect(try await rig.service(Self.blair).myGroups() == [Self.crew])
        let ask = rig.backend.calls[0]
        #expect(ask.description == "alex proxy com.atproto.space.listSpaces" && ask.body == ["limit": "100", "spaceType": "org.atgrp.members"])
        // A listing that failed isn't an account in no groups.
        rig.backend.refuse("com.atproto.space.listSpaces", 502, nil, "down")
        await #expect(throws: Self.down) { try await service.myGroups() }
    }

    @Test func theInbox() async throws {
        let backend = GroupBackend(), inbox = "at:space/did:plc:alex/org.atgrp.inbox/self"
        backend.edit { $0.spaces[inbox] = nil }
        let rig = await GroupRig.signedIn(backend), service = rig.service()
        try await service.ensureInbox()
        #expect(try sent(rig, "com.atproto.space.createSpace") == ("proxy", [
            "spaceType": "org.atgrp.inbox", "skey": "self", "policy": [
                "$type": "com.atproto.memberspace.policy", "publicRead": false, "publicWrite": true, "publishPolicy": false, "publishMembers": false,
            ],
        ]))
        // There already: the same thing. Anything else isn't.
        try await service.ensureInbox()
        backend.refuse("com.atproto.space.createSpace", 502, nil, "down")
        await #expect(throws: Self.down) { try await service.ensureInbox() }
    }

    @Test func theInvites() async throws {
        let rig = await GroupRig.signedIn(), service = rig.service()
        #expect(try await service.invites().invites == [])
        let old = "2026-10-01T00:00:00.000Z"
        let uri = rig.backend.invite(Self.alex, to: Self.walkers, message: "Come along")
        rig.backend.invite(Self.alex, to: Self.crew, at: old)
        rig.backend.invite(Self.alex, to: "did:plc:gone", at: old, expiresAt: "2026-10-02T00:00:00.000Z")
        var read = try await service.invites()
        #expect(read.invites == [AtGroupInvite(group: Self.walkers, uri: uri, message: "Come along", createdAt: Self.now),
                                 AtGroupInvite(group: Self.crew, uri: read.invites.last?.uri, createdAt: old)] && !read.isPartial)
        #expect(rig.backend.calls.last?.body == ["space": "at:space/did:plc:alex/org.atgrp.inbox/self", "collections": ["org.atgrp.invite"]])
        // Somebody's host didn't answer: there may be more.
        rig.backend.edit { $0.silent = [Self.walkers] }
        read = try await service.invites()
        #expect(read.invites.map(\.group) == [Self.crew] && read.isPartial)
        rig.backend.refuse("read", 400, "SpaceNotFound", "No such space")
        await #expect(throws: XRPCError(status: 400, code: "SpaceNotFound", message: "No such space")) { try await service.invites() }
    }

    @Test func aProfile() async throws {
        let rig = await GroupRig.signedIn(), service = rig.service()
        #expect(try await service.profile(Self.crew) == AtGroupProfile(about: .init(displayName: "The Crew"), config: .init(joinPolicy: "approval")))
        #expect(rig.backend.calls.last?.body == ["space": .string(Self.meta), "collections": ["org.atgrp.about", "org.atgrp.config"], "dids": [.string(Self.crew)]])
        // What isn't an account's DID is asked about nowhere.
        let asked = rig.backend.calls.count
        await #expect(throws: XRPCError.self) { try await service.profile("crew.groups.test") }
        await #expect(throws: XRPCError.self) { try await service.sendInvite(Self.crew, to: "") }
        #expect(rig.backend.calls.count == asked)
    }

    @Test func aRoster() async throws {
        let backend = GroupBackend()
        backend.add("did:plc:big", "big.groups.test", "Big", .open, members: [Self.alex: ["member"], Self.blair: ["member"], Self.casey: ["member"]],
                    unconfirmed: [Self.casey])
        let rig = await GroupRig.signedIn(backend), service = rig.service()
        var roster = try await service.roster("did:plc:big")
        #expect(roster.members.map(\.did).sorted() == [Self.alex, Self.blair, Self.casey] && !roster.isPartial)
        #expect(Set(roster.members.filter { $0.isConfirmed == true }.map(\.did)) == [Self.alex, Self.blair])
        let asked = rig.backend.calls.filter { $0.route == "read" }.map(\.body), space: JSONValue = "at:space/did:plc:big/org.atgrp.members/self"
        #expect(Set(asked) == [
            ["space": space, "collections": ["org.atgrp.role", "org.atgrp.membership", "org.atgrp.space", "org.atgrp.rule", "org.atgrp.confirmation"],
             "dids": ["did:plc:big", .string(Self.alex)]],
            ["space": space, "collections": ["org.atgrp.confirmation"]],
        ])
        // One member's host away: who they are is still known, and that it isn't all.
        rig.backend.edit { $0.silent = [Self.blair] }
        roster = try await service.roster("did:plc:big")
        #expect(roster.members.count == 3 && roster.isPartial)
        // Not in it.
        await #expect(throws: XRPCError(status: 403, code: "NotAuthorized", message: "NotAuthorized")) { try await service.roster(Self.walkers) }
    }

    /// The group's own host didn't answer: a group with nobody in it and no
    /// name is not what that says.
    @Test func aGroupsHostAway() async {
        let rig = await GroupRig.signedIn(), service = rig.service()
        rig.backend.edit { $0.silent = [Self.crew] }
        for read in [{ _ = try await service.roster(Self.crew) }, { _ = try await service.profile(Self.crew) }] as [@Sendable () async throws -> Void] {
            await #expect(throws: XRPCError.self) { try await read() }
        }
    }

    /// What the server can do is said of the account the app is in, so another
    /// one's service has no answer.
    @Test func whatTheServerCanDo() async {
        let rig = await GroupRig.signedIn(), service = rig.service()
        #expect(await service.capabilities()?.takesGroups == true)
        #expect(await rig.service(Self.blair).capabilities() == nil)
        await rig.switchTo(Self.blair)
        #expect(await service.capabilities() == nil)
        #expect(await rig.service(Self.blair).capabilities()?.groupHost == "groups.test")
    }

    /// Between its two writes the caller is asked whether the second may go.
    @Test func leavingStopped() async throws {
        let rig = await GroupRig.signedIn(), service = rig.service()
        try await service.leave(Self.crew) { false }
        #expect(rig.backend.takeCalls() == ["alex rpc org.atgrp.leaveGroup"])
    }

    @Test func asking() async throws {
        let rig = await GroupRig.signedIn(), service = rig.service(), group = JSONValue.string(Self.walkers)
        rig.backend.add("did:plc:runs", "runs.groups.test", "Runs", .approval, members: [:])
        #expect(try await service.requestJoin("did:plc:runs", message: "  Hello \n", invite: "") == .pending)
        #expect(try sent(rig, AtGrp.requestJoin) == ("rpc", ["method": "org.atgrp.requestJoin", "group": "did:plc:runs",
                                                             "input": ["group": "did:plc:runs", "message": "Hello"]]))
        #expect(await service.myJoinRequest("did:plc:runs") == .waiting)
        #expect(try sent(rig, AtGrp.getJoinRequest).body["params"] == ["group": "did:plc:runs"])
        try await service.cancelJoinRequest("did:plc:runs")
        #expect(await service.myJoinRequest("did:plc:runs") == .gone)

        #expect(try await service.requestJoin(Self.walkers, message: "  ", invite: "at:space/x") == .admitted)
        #expect(try sent(rig, AtGrp.requestJoin).body["input"] == ["group": group, "invite": "at:space/x"])
        try await service.confirmMembership(Self.walkers)
        #expect(try sent(rig, "com.atproto.space.putRecord") == ("proxy", [
            "space": "at:space/did:plc:walkers/org.atgrp.members/self", "repo": .string(Self.alex), "collection": "org.atgrp.confirmation", "rkey": "self",
            "record": ["$type": "org.atgrp.confirmation", "createdAt": .string(Self.now)],
        ]))
        #expect(try await service.myGroups().sorted() == [Self.crew, Self.walkers])
    }

    /// A failure is not "no request".
    @Test func whetherARequestWaits() async {
        let rig = await GroupRig.signedIn(), service = rig.service()
        for (status, code, reads): (Int, String?, AtGroupWaiting) in [
            (400, "JoinRequestNotFound", .gone), (404, nil, .gone), (501, "MethodNotImplemented", .unknown), (502, nil, .unknown), (401, "OAUTH_SESSION_MISSING", .unknown),
        ] {
            rig.backend.refuse(AtGrp.getJoinRequest, status, code, once: true)
            #expect(await service.myJoinRequest(Self.crew) == reads, "\(status) \(code ?? "-")")
        }
        #expect(AtGroupJoinOutcome([:]) == .unknown)
    }

    @Test func leaving() async throws {
        let rig = await GroupRig.signedIn(), service = rig.service()
        // Refused, the confirmation stays: they are still in it.
        rig.backend.refuse(AtGrp.leaveGroup, 400, "LastConfigurer", once: true)
        await #expect(throws: XRPCError.self) { try await service.leave(Self.crew) }
        #expect(rig.backend.record(Self.members, Self.alex, AtGrp.confirmation) != nil)
        // Let go by the host, and the confirmation that won't go is nobody's to say.
        rig.backend.refuse("com.atproto.space.deleteRecord", 502, once: true)
        _ = rig.backend.takeCalls()
        try await service.leave(Self.crew)
        #expect(rig.backend.takeCalls() == ["alex rpc org.atgrp.leaveGroup", "alex proxy com.atproto.space.deleteRecord"])
        #expect(rig.backend.record(Self.members, Self.crew, AtGrp.membership, Self.alex) == nil)
    }

    @Test func starting() async throws {
        let rig = await GroupRig.signedIn(), service = rig.service()
        let did = try #require(try await service.createGroup(handle: "new.groups.test", displayName: "New", description: "", joinPolicy: .open))
        #expect(try sent(rig, AtGrp.createGroup) == ("rpc", ["method": "org.atgrp.internal.createGroup", "input": [
            "handle": "new.groups.test", "displayName": "New", "joinPolicy": "open", "metaPublicRead": true,
        ]]))
        #expect(rig.backend.read { $0.roles(Self.alex, in: did) } == ["member", "admin"])
        _ = try await service.createGroup(handle: "b.groups.test", displayName: "B", description: "Us", metaPublicRead: false)
        #expect(try sent(rig, AtGrp.createGroup).body["input"] == ["handle": "b.groups.test", "displayName": "B", "description": "Us", "metaPublicRead": false])
        await #expect(throws: XRPCError(status: 400, code: "HandleTaken", message: "HandleTaken")) { try await service.createGroup(handle: "b.groups.test", displayName: "B") }
    }

    @Test func theHostsWord() async throws {
        let rig = await GroupRig.signedIn(), service = rig.service(), group: JSONValue = .string(Self.crew)
        #expect(try await service.host()?.domains == ["groups.test"])
        #expect(try await service.resolve("@crew.groups.test").did == Self.crew)

        #expect(await service.detail(Self.crew) == AtGroupDetail(grantable: [AtGrp.PermissionSet.admin, AtGrp.PermissionSet.members]))
        #expect(try sent(rig, AtGrp.getGroup) == ("rpc", ["method": "org.atgrp.internal.getGroup", "group": group, "params": ["group": group]]))
        // A long permission comes whole.
        let long = "space:org.atgrp.members?" + String(repeating: "collection=org.atgrp.membership&", count: 20)
        rig.backend.edit { $0.groups[Self.crew]?.grantable = [long] }
        #expect(await service.detail(Self.crew)?.grantable == [long])
        // It doesn't say, and it doesn't answer.
        rig.backend.edit { $0.groups[Self.crew]?.grantable = nil }
        #expect(await service.detail(Self.crew) == AtGroupDetail())
        rig.backend.refuse(AtGrp.getGroup, 501, "MethodNotImplemented")
        #expect(await service.detail(Self.crew) == nil)

        rig.backend.invite(Self.alex, to: Self.walkers, message: "Come")
        #expect(await service.hostInvites() == [AtGroupInvite(group: Self.walkers, message: "Come", createdAt: Self.now, handle: "walkers.groups.test", name: "")])
        #expect(try sent(rig, AtGrp.getActorInvites).body == ["method": "org.atgrp.internal.getActorInvites", "params": [:]])
        try await service.declineInvite(Self.walkers)
        #expect(await service.hostInvites() == [])
        rig.backend.refuse(AtGrp.getActorInvites, 502)
        #expect(await service.hostInvites() == nil)
        rig.backend.accept(AtGrp.getActorInvites)

        try await service.deleteGroup(Self.crew)
        #expect(try sent(rig, AtGrp.deleteGroup).body["input"] == ["group": group])
        #expect(rig.backend.read { $0.groups[Self.crew] == nil })

        // A server with no group host has none to ask of invites either.
        rig.backend.edit { $0.host = ["url": .null, "host": .null, "did": .null, "domains": []] }
        #expect(try await service.host() == nil)
        #expect(await service.hostInvites() == nil)
    }

    @Test func groupsToFind() async throws {
        let rig = await GroupRig.signedIn(), service = rig.service()
        rig.backend.edit { $0.groups["crew"] = .init(handle: "not.a.did", isListed: true) }
        #expect(try await service.declaredGroups() == [AtGroupDeclared(did: Self.walkers, handle: "walkers.groups.test", indexedAt: Self.now)])
        #expect(rig.net.urls.last == "https://db.test/rest/v1/trackerapp_group_declarations?select=did%2Chandle%2Cindexed_at&order=indexed_at.desc&limit=40")
        let dark = AtGroupService(did: Self.alex, client: rig.client, spaces: rig.spaces, db: nil, ids: rig.ids, clock: rig.device)
        #expect(try await dark.declaredGroups() == nil)
        let refused = MockTransport(.json(["code": "42P01", "message": "relation does not exist"], status: 404))
        let config = AppConfig(backendURL: nil, supabaseURL: URL(string: "https://db.test"), supabaseAnonKey: "anon", webAppURL: nil, oauthCallbackURL: BFFRig.callback)
        let down = AtGroupService(did: Self.alex, client: rig.client, spaces: rig.spaces, db: AppViewClient(config: config, transport: refused), ids: rig.ids, clock: rig.device)
        await #expect(throws: PostgRESTError.self) { try await down.declaredGroups() }
    }

    // MARK: As the group

    @Test func theSession() async throws {
        let rig = await GroupRig.signedIn(), service = rig.service()
        #expect(try await service.session(Self.crew) == .signedOut)
        await #expect(throws: XRPCError(status: 401, code: "GROUP_SESSION_MISSING", message: "Sign in as the group to do this")) {
            try await service.saveJoinPolicy(Self.crew, .open)
        }
        #expect(await rig.client.needsSignIn == false)
        rig.backend.approve(Self.crew, as: Self.alex)
        #expect(try await service.session(Self.crew).isSignedIn)
        // It is this person's: another's isn't.
        #expect(try await rig.service(Self.blair).session(Self.crew) == .signedOut)
        try await service.signOut(Self.crew)
        #expect(try await service.session(Self.crew) == .signedOut)
    }

    /// Every write into a space goes as the group, to its own repo there.
    private func put(_ space: String, _ collection: String, _ rkey: String, _ record: JSONValue) -> JSONObject {
        ["method": "com.atproto.space.putRecord", "group": .string(Self.crew), "input": [
            "space": .string(space), "repo": .string(Self.crew), "collection": .string(collection), "rkey": .string(rkey), "record": record,
        ]]
    }

    private func delete(_ space: String, _ collection: String, _ rkey: String) -> JSONObject {
        ["method": "com.atproto.space.deleteRecord", "group": .string(Self.crew), "input": [
            "space": .string(space), "repo": .string(Self.crew), "collection": .string(collection), "rkey": .string(rkey),
        ]]
    }

    @Test func itsProfile() async throws {
        let rig = await inTheCrew(), service = rig.service(), blob: JSONValue = ["$type": "blob", "ref": ["$link": "bafkold"]]
        let prev = AtGroupProfile.About(displayName: "The Crew", description: "Us", website: "https://crew.test", avatar: blob)
        let about: JSONObject = ["$type": "org.atgrp.about", "displayName": "Crew", "website": "https://crew.test", "avatar": blob]
        #expect(try await service.saveAbout(Self.crew, prev, AtGroupAboutPatch(displayName: " Crew ", description: "")) == about)
        #expect(try sent(rig, "com.atproto.space.putRecord") == ("act", put(Self.meta, "org.atgrp.about", "self", .object(about))))
        try await service.saveJoinPolicy(Self.crew, .invite)
        #expect(try sent(rig, "com.atproto.space.putRecord").body == put(Self.meta, "org.atgrp.config", "self", ["$type": "org.atgrp.config", "joinPolicy": "invite"]))
        #expect(try await service.profile(Self.crew).joinPolicy == .invite)

        let made = try await service.uploadAvatar(Self.crew, Picture(data: Data([1, 2]), mimeType: ""))
        #expect(rig.backend.calls.last?.body == ["group": .string(Self.crew), "blob": "AQI=", "encoding": "image/jpeg"])
        let cid = try #require(AtGroupProfile.cid(of: made))
        #expect(rig.backend.read { $0.blobs[cid]?.data } == Data([1, 2]))
    }

    private struct Picture: PreparedImage {
        var data: Data
        var mimeType: String
    }

    @Test func aPictureThatDidntGo() async {
        let rig = await BFFRig.signedIn(Self.alex)
        let spaces = SpaceService(agent: rig.client.agent, client: rig.client, cache: SpaceSupportCache(kv: rig.kv) { BFFRig.now }, ids: SequenceIDSource(), clock: rig.device)
        let service = AtGroupService(did: Self.alex, client: rig.client, spaces: spaces, db: nil, ids: SequenceIDSource(), clock: rig.device)
        for data: JSONValue in [.null, [:], ["blob": .null]] {
            rig.net.enqueue(.json(["success": true, "data": data]))
            #expect(await rig.refusal { _ = try await service.uploadAvatar(Self.crew, Picture(data: Data(), mimeType: "image/png")) }
                == XRPCError(status: nil, code: nil, message: "Upload failed."))
        }
    }

    @Test func itsMembers() async throws {
        let backend = GroupBackend()
        backend.edit { $0.groups[Self.crew]?.requests = [["member": .string(Self.casey), "createdAt": .string(Self.now), "message": "Me too"], ["createdAt": "x"]] }
        let rig = await inTheCrew(backend), service = rig.service()
        // One that names nobody is nobody's request.
        #expect(try await service.joinRequests(Self.crew).map(\.member) == [Self.casey])
        #expect(try sent(rig, AtGrp.listJoinRequests) == ("act", ["method": "org.atgrp.listJoinRequests", "group": .string(Self.crew), "params": ["limit": 100]]))

        #expect(try await service.putMembership(Self.crew, member: Self.casey, roles: ["admin", "Nope", "member"]) == ["member", "admin"])
        #expect(try sent(rig, "com.atproto.space.putRecord").body == put(Self.members, "org.atgrp.membership", Self.casey, [
            "$type": "org.atgrp.membership", "roles": ["member", "admin"], "createdAt": .string(Self.now),
        ]))
        try await service.putMembership(Self.crew, member: Self.casey, roles: [], createdAt: "2026-01-01T00:00:00.000Z")
        #expect(rig.backend.record(Self.members, Self.crew, AtGrp.membership, Self.casey)?["createdAt"] == "2026-01-01T00:00:00.000Z")
        #expect(try await service.joinRequests(Self.crew) == [])
        try await service.removeMembership(Self.crew, member: Self.casey)
        #expect(try sent(rig, "com.atproto.space.deleteRecord").body == delete(Self.members, "org.atgrp.membership", Self.casey))
        try await service.denyJoinRequest(Self.crew, member: Self.casey)
        #expect(try sent(rig, AtGrp.denyJoinRequest).body["input"] == ["member": .string(Self.casey)])
        // The host's no is the host's no.
        rig.backend.refuse("com.atproto.space.putRecord", 403, "NotAssignable", "No")
        await #expect(throws: XRPCError(status: 403, code: "NotAssignable", message: "No")) { try await service.putMembership(Self.crew, member: Self.casey, roles: []) }
    }

    /// Five pages, and no further than a cursor that comes back the same.
    @Test func whereTheRequestsStop() async throws {
        func read(_ cursors: [JSONValue]) async throws -> (members: [String], asked: [JSONValue?]) {
            let rig = await BFFRig.signedIn(Self.alex)
            for (n, cursor) in cursors.enumerated() {
                rig.net.enqueue(.json(["success": true, "data": ["requests": [["member": .string("did:plc:\(n)")]], "cursor": cursor]]))
            }
            let spaces = SpaceService(agent: rig.client.agent, client: rig.client, cache: SpaceSupportCache(kv: rig.kv) { BFFRig.now }, ids: SequenceIDSource(), clock: rig.device)
            let service = AtGroupService(did: Self.alex, client: rig.client, spaces: spaces, db: nil, ids: SequenceIDSource(), clock: rig.device)
            let members = try await service.joinRequests(Self.crew).map(\.member)
            return (members, rig.net.requests.dropFirst().map { $0.bodyJSON?.objectValue?["params"]?.objectValue?["cursor"] })
        }
        var out = try await read(["a", "b", .null])
        #expect(out.members == ["did:plc:0", "did:plc:1", "did:plc:2"] && out.asked == [nil, "a", "b"])
        out = try await read(["a", "a", "never"])
        #expect(out.members.count == 2 && out.asked == [nil, "a"])
        out = try await read(["a", "b", "c", "d", "e", "never"])
        #expect(out.members.count == 5 && out.asked.last == "d")
        // A page with no list on it wasn't read, which isn't nobody waiting.
        let rig = await inTheCrew()
        rig.backend.refuse(AtGrp.listJoinRequests, 502, nil, "down")
        await #expect(throws: Self.down) { try await rig.service().joinRequests(Self.crew) }
    }

    @Test func itsInvites() async throws {
        let rig = await inTheCrew(), service = rig.service(), inbox = "at:space/did:plc:casey/org.atgrp.inbox/self"
        let uri = try #require(try await service.sendInvite(Self.crew, to: Self.casey, message: " Join us "))
        #expect(try sent(rig, "com.atproto.space.createRecord") == ("act", ["method": "com.atproto.space.createRecord", "group": .string(Self.crew), "input": [
            "space": .string(inbox), "repo": .string(Self.crew), "collection": "org.atgrp.invite",
            "record": ["$type": "org.atgrp.invite", "createdAt": .string(Self.now), "message": "Join us"],
        ]]))
        #expect(try await service.invitesSent(Self.crew) == [AtGroupSentInvite(uri: uri, invitee: Self.casey, message: "Join us", createdAt: Self.now)])
        #expect(try sent(rig, AtGrp.listInvites).body["params"] == ["group": .string(Self.crew), "limit": 100])
        try await service.revokeInvite(Self.crew, uri: uri)
        #expect(try sent(rig, "com.atproto.space.deleteRecord").body == delete(inbox, "org.atgrp.invite", String(uri.split(separator: "/").last!)))
        #expect(try await service.invitesSent(Self.crew) == [])
        // An address with no record in it is asked about nowhere.
        _ = rig.backend.takeCalls()
        try await service.revokeInvite(Self.crew, uri: inbox)
        try await service.revokeInvite(Self.crew, uri: "")
        #expect(rig.backend.takeCalls() == [])
        rig.backend.refuse(AtGrp.listInvites, 501, "MethodNotImplemented")
        await #expect(throws: XRPCError.self) { try await service.invitesSent(Self.crew) }
        // Some hosts name who it is for whole.
        #expect(AtGroupSentInvite(json: ["uri": "u", "invitee": ["did": "did:plc:b"], "message": .null]) == AtGroupSentInvite(uri: "u", invitee: "did:plc:b"))
        #expect(AtGroupSentInvite(json: ["invitee": "did:plc:b"]) == nil)
    }

    @Test func itsRolesAndRules() async throws {
        let rig = await inTheCrew(), service = rig.service()
        let role = try await service.putRole(Self.crew, id: "coach", AtGroupRoleDraft(displayName: " Coach ", canAssign: ["member"]))
        #expect(role == ["$type": "org.atgrp.role", "displayName": "Coach", "permissions": [], "canAssign": ["member"]])
        #expect(try sent(rig, "com.atproto.space.putRecord").body == put(Self.members, "org.atgrp.role", "coach", .object(role)))
        try await service.deleteRole(Self.crew, id: "coach")
        #expect(try sent(rig, "com.atproto.space.deleteRecord").body == delete(Self.members, "org.atgrp.role", "coach"))

        let rule = try await service.putRule(Self.crew, AtGroupRuleDraft(title: "Be kind", order: 1))
        #expect(rule.record == ["$type": "org.atgrp.rule", "title": "Be kind", "text": "", "order": 1] && rule.rkey == SequenceIDSource().tid())
        let again = try await service.putRule(Self.crew, AtGroupRuleDraft(title: "Be kinder"), rkey: rule.rkey)
        #expect(again.rkey == rule.rkey)
        #expect(try sent(rig, "com.atproto.space.putRecord").body == put(Self.members, "org.atgrp.rule", rule.rkey, .object(again.record)))
        #expect(try await service.roster(Self.crew).rules.map(\.title) == ["Be kinder"])
        try await service.deleteRule(Self.crew, rkey: rule.rkey)
        #expect(try await service.roster(Self.crew).rules.isEmpty)
    }

    @Test func itsSpaces() async throws {
        let rig = await inTheCrew(), service = rig.service(), group: JSONValue = .string(Self.crew)
        let space = try #require(try await service.createTrackerSpace(Self.crew)), at = try #require(SpaceURI.parse(space))
        #expect(at.authority == Self.crew && at.type == "app.ethogram.group" && at.skey == SequenceIDSource().tid())
        #expect(try sent(rig, "com.atproto.space.createSpace") == ("act", ["method": "com.atproto.space.createSpace", "group": group, "input": [
            "spaceType": "app.ethogram.group", "skey": .string(at.skey),
            "policy": ["$type": "org.atgrp.policy", "grants": [["role": "member", "read": true, "write": true]]],
        ]]))
        #expect(try await service.roster(Self.crew).spaces.map(\.space) == [space])
        let policy = try #require(try await service.policy(Self.crew, space: space))
        #expect(policy == .trackerSpace)
        #expect(try sent(rig, "com.atproto.space.getSpace").body["params"] == ["space": .string(space)])
        try await service.setPolicy(Self.crew, space: space, policy.with(publicRead: true))
        #expect(try sent(rig, "com.atproto.space.updateSpace").body["input"] == ["space": .string(space), "policy": .object(policy.with(publicRead: true).json)])
        #expect(try await service.policy(Self.crew, space: space)?.publicRead == true)
    }

    @Test func whetherItIsListed() async throws {
        let rig = await inTheCrew(), service = rig.service(), group: JSONValue = .string(Self.crew)
        let at: JSONObject = ["repo": group, "collection": "org.atgrp.declaration", "rkey": "self"]
        #expect(try await service.isListed(Self.crew) == false)
        #expect(try sent(rig, "com.atproto.repo.getRecord") == ("act", ["method": "com.atproto.repo.getRecord", "group": group, "params": .object(at)]))
        try await service.setListed(Self.crew, true)
        #expect(try sent(rig, "com.atproto.repo.putRecord").body["input"] == .object(at.merging(["record": ["$type": "org.atgrp.declaration"]]) { $1 }))
        #expect(try await service.isListed(Self.crew))
        try await service.setListed(Self.crew, false)
        #expect(try sent(rig, "com.atproto.repo.deleteRecord").body["input"] == .object(at))
        // No answer isn't "not listed".
        rig.backend.refuse("com.atproto.repo.getRecord", 502, nil, "down")
        await #expect(throws: Self.down) { try await service.isListed(Self.crew) }
    }

    // MARK: As the account it is for

    /// The app moves to another account while a call is out, and the rest of
    /// them go as the one they were asked for.
    @Test func whileTheAccountChanges() async throws {
        let rig = await inTheCrew(), service = rig.service()
        let gate = rig.backend.hold(AtGrp.listJoinRequests)
        async let requests = service.joinRequests(Self.crew)
        while !gate.isWaiting { await Task.yield() }
        await rig.switchTo(Self.blair)
        #expect(await rig.client.userDid == Self.blair)
        gate.open()
        #expect(try await requests.isEmpty)
        try await service.saveJoinPolicy(Self.crew, .open)
        _ = try await service.myGroups()
        _ = try await service.roster(Self.crew)
        #expect(rig.backend.calls.allSatisfy { $0.did == Self.alex })
        // The next account's own session decides for it.
        #expect(await rig.client.needsSignIn == false)
        await #expect(throws: XRPCError.self) { try await rig.service(Self.blair).saveJoinPolicy(Self.crew, .invite) }
        #expect(rig.backend.record(Self.meta, Self.crew, AtGrp.config)?["joinPolicy"] == "open")
    }
}
