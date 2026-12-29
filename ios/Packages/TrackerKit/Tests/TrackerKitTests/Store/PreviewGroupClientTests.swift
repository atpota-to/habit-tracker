// The app's own client and sign-in over a preview's group host
// (docs/ios/README.md A4.3, `-groups`), one flow after another as its screens
// go through them: what `AtGroupService` sends is taken, and what comes back
// it can read. `PreviewGroupHostTests` holds the answers to the web's.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite(.enabled(if: PreviewRig.isInRepo, "the app's fixtures aren't here"))
struct PreviewGroupClientTests {
    private static let me = "did:plc:preview7harness7fixturez"
    private static let longrun = "did:plc:preview7group7longrun", walkers = "did:plc:preview7group7walkers", track = "did:plc:preview7group7track"
    private static let jo = "did:plc:preview7member7jo", sam = "did:plc:preview7member7sam", kai = "did:plc:preview7member7kai"

    private struct Picture: PreparedImage {
        var data = Data([1, 2, 3])
        var mimeType = "image/png"
    }

    private func service(_ run: PreviewRun) async -> AtGroupService {
        _ = await run.client.initialize()
        return AtGroupService(did: Self.me, client: run.client, spaces: run.spaceService, db: run.db, ids: run.world.ids, clock: run.world.clock)
    }

    @Test func joiningAndLeaving() async throws {
        let run = try PreviewRun(PreviewArguments(social: true, groups: true)), groups = await service(run)
        let host = try await groups.host()
        #expect(host?.host == "groups.test" && host?.domains == [".groups.test"])
        #expect(try await groups.myGroups() == [Self.longrun])
        try await groups.ensureInbox()
        #expect(try await groups.invites().invites.map(\.group) == [Self.walkers])
        #expect(await groups.hostInvites()?.map(\.group) == [Self.walkers])
        #expect(try await groups.declaredGroups()?.compactMap(\.handle) == ["swim.groups.test", "closed.groups.test", "walkers.groups.test"])
        #expect(try await groups.resolve("walkers.groups.test").did == Self.walkers)
        #expect(try await groups.profile(Self.walkers).about?.displayName == "Riverside Walkers")

        // Its roster is its members', and mine once I'm one.
        await #expect(throws: XRPCError.self) { try await groups.roster(Self.walkers) }
        #expect(try await groups.requestJoin(Self.walkers) == .admitted)
        try await groups.confirmMembership(Self.walkers)
        #expect(try await groups.roster(Self.walkers).members.first { $0.did == Self.me }?.isConfirmed == true)
        #expect(try await Set(groups.myGroups()) == [Self.longrun, Self.walkers])
        #expect(try await groups.invites().invites.isEmpty)
        try await groups.leave(Self.walkers)
        await #expect(throws: XRPCError.self) { try await groups.roster(Self.walkers) }

        // One that asks people in.
        #expect(await groups.myJoinRequest(Self.track) == .gone)
        #expect(try await groups.requestJoin(Self.track, message: " Hello ") == .pending)
        #expect(await groups.myJoinRequest(Self.track) == .waiting)
        try await groups.cancelJoinRequest(Self.track)
        #expect(await groups.myJoinRequest(Self.track) == .gone)

        let made = try #require(try await groups.createGroup(handle: "canal.groups.test", displayName: "Canal Club", joinPolicy: .invite, metaPublicRead: false))
        #expect(try await groups.profile(made).config?.joinPolicy == "invite")
        #expect(try await groups.roster(made).members.map(\.did) == [Self.me])
        #expect(await groups.detail(made)?.grantable?.isEmpty == false)
        try await groups.deleteGroup(made)
        await #expect(throws: XRPCError.self) { try await groups.profile(made) }
    }

    @Test func runningOne() async throws {
        let run = try PreviewRun(PreviewArguments(groups: true)), groups = await service(run)
        let group = Self.longrun, meta = try #require(AtGroups.metaSpace(of: group))
        let auth = AuthSession(client: run.client, web: run.world.authenticator, kv: run.world.kv, coordinator: FakeCoordinator(), clock: run.world.clock)
        await auth.start()
        #expect(try await groups.session(group) == .signedOut)
        await #expect(throws: XRPCError.self) { try await groups.joinRequests(group) }
        #expect(await auth.signInAsGroup("longrun.groups.test", as: Self.me) == .signedIn)
        #expect(try await groups.session(group).isSignedIn)

        // Who is in it.
        #expect(try await groups.joinRequests(group).map(\.member) == [Self.jo])
        _ = try await groups.putMembership(group, member: Self.jo, roles: ["pacer"])
        #expect(try await groups.joinRequests(group).isEmpty)
        #expect(try await groups.roster(group).members.first { $0.did == Self.jo }?.roles.contains("pacer") == true)
        try await groups.removeMembership(group, member: Self.sam)
        #expect(try await !groups.roster(group).members.contains { $0.did == Self.sam })
        #expect(try await groups.invitesSent(group).map(\.invitee) == [Self.kai])
        let sent = try #require(try await groups.sendInvite(group, to: Self.sam, message: "Come back"))
        #expect(try await groups.invitesSent(group).first?.uri == sent)
        try await groups.revokeInvite(group, uri: sent)
        #expect(try await groups.invitesSent(group).count == 1)

        // Its profile, its picture among it.
        let about = try await groups.profile(group).about
        let blob = try await groups.uploadAvatar(group, Picture())
        _ = try await groups.saveAbout(group, about, AtGroupAboutPatch(displayName: "Sunday Long Run", avatar: blob))
        try await groups.saveJoinPolicy(group, .open)
        let saved = try await groups.profile(group)
        #expect(saved.about?.displayName == "Sunday Long Run" && saved.config?.joinPolicy == "open")
        let cid = try #require(saved.about?.avatar?.objectValue?["ref"]?.objectValue?["$link"]?.stringValue)
        #expect(try await run.client.groupBlob(space: meta, repo: group, cid: cid, as: Self.me).data == Picture().data)

        // Its roles, rules and spaces, and whether it is found.
        _ = try await groups.putRole(group, id: "route-lead", AtGroupRoleDraft(displayName: "Route lead", capabilities: [.invite]))
        let rule = try await groups.putRule(group, AtGroupRuleDraft(title: "Lights after dark"))
        let space = try #require(try await groups.createTrackerSpace(group))
        let roster = try await groups.roster(group)
        #expect(roster.roles.map(\.id).contains("route-lead") && roster.rules.map(\.rkey).contains(rule.rkey) && roster.spaces.map(\.space).contains(space))
        try await groups.deleteRole(group, id: "route-lead")
        try await groups.deleteRule(group, rkey: rule.rkey)
        #expect(try await groups.policy(group, space: space) == .trackerSpace)
        let open = try #require(try await groups.policy(group, space: meta))
        #expect(open.publicRead)
        try await groups.setPolicy(group, space: meta, .trackerSpace)
        #expect(try await groups.policy(group, space: meta) == .trackerSpace)
        #expect(try await !groups.isListed(group))
        try await groups.setListed(group, true)
        #expect(try await groups.isListed(group))
        try await groups.setListed(group, false)
        #expect(try await !groups.isListed(group))

        try await groups.signOut(group)
        #expect(try await groups.session(group) == .signedOut)
    }

    /// `-groups error`: what only running a group reads fails, and nothing else.
    @Test func aGroupsSettingsDontCome() async throws {
        let run = try PreviewRun(PreviewArguments(groupReads: .error, groupSession: .signedIn)), groups = await service(run)
        let meta = try #require(AtGroups.metaSpace(of: Self.longrun))
        await #expect(throws: (any Error).self) { try await groups.policy(Self.longrun, space: meta) }
        await #expect(throws: (any Error).self) { try await groups.isListed(Self.longrun) }
        await #expect(throws: (any Error).self) { try await groups.invitesSent(Self.longrun) }
        #expect(try await !groups.roster(Self.longrun).roles.isEmpty)
        #expect(try await groups.session(Self.longrun).isSignedIn)
    }

    /// `-group-session denied`: the host's words reach whoever asked.
    @Test func aHostThatSaysNo() async throws {
        let run = try PreviewRun(PreviewArguments(groupSession: .denied))
        let auth = AuthSession(client: run.client, web: run.world.authenticator, kv: run.world.kv, coordinator: FakeCoordinator(), clock: run.world.clock)
        await auth.start()
        #expect(await auth.signInAsGroup(Self.longrun, as: Self.me) == .refused("The request was denied"))
    }
}
