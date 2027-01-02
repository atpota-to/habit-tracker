// What the rest of the app makes of an Atmosphere Group's tracker space, which
// is a space of the same type as a private group's (13-screens-social-you.md
// §2.4, §4.3, §6.2, §16.2; `RemoteTrackerModel`): the lists of private groups
// leave it out, and wherever a space is named the group is.

import Foundation
import Testing
@testable import TrackerKit

private typealias Rig = AtGroupPageRig
private let me = Rig.me, blair = Rig.blair, crew = Rig.crew, walkers = Rig.walkers, tracking = Rig.tracking
private let club = StoreVectors.group
private let listMembers = "com.atproto.memberspace.listMembers"

@MainActor struct AtGroupSpacesTests {
    /// In the Crew, which keeps its trackers in a space, and in a private group of `me`'s.
    private func open(_ rows: [JSONValue] = []) async throws -> AtGroupPageRig {
        let at = try await Rig.open(Rig.crew(["member"], tracking: true))
        at.social.repo.has(space: club, members: [me])
        at.social.repo.has(space: tracking)
        at.social.net.spaces([SocialWorld.Net.row(club, me, .folder, "self", ["name": "Club", "members": []])] + rows)
        await at.social.startSpaces()
        #expect(Set(at.cx.spaces.groups.map(\.uri)) == [club, tracking])
        return at
    }

    /// Asked of each space about its name or who is in it.
    private func asked(_ at: AtGroupPageRig) -> [JSONValue?] {
        at.social.repo.calls.filter { $0.nsid == listMembers }.map { $0.input["space"] }
    }

    @Test func theListsOfPrivateGroupsLeaveItOut() async throws {
        let at = try await open()
        let rows = GroupRowsModel(at.cx), settings = SpaceSettingsModel(at.cx), page = GroupModel(at.cx, uri: tracking)
        rows.start()
        settings.start()
        page.start()
        await at.social.until { rows.groups.first?.name == "Club" }
        await at.settle()
        #expect(rows.groups.map(\.uri) == [club] && settings.groups.map(\.name) == ["Club"] && page.group == nil)
        page.stop()

        // One the app hasn't come across stays, sooner than go unseen.
        at.groups.update { ($0.mine, $0.groups) = ([], [:]) }
        #expect(rows.groups.count == 2 && settings.groups.count == 2)
        rows.stop()
        settings.stop()
    }

    /// Someone's own handle typed where a group's goes, a link with it, or an
    /// invite record of theirs: they are no group, and the private groups on
    /// their account stay private groups.
    @Test func aPersonIsNoGroup() async throws {
        let at = try await open(), hers = "at:space/\(blair)/app.ethogram.group/3kswim"
        at.social.repo.has(space: hers)
        at.social.net.spaces([SocialWorld.Net.row(club, me, .folder, "self", ["name": "Club", "members": []]),
                              SocialWorld.Net.row(hers, blair, .folder, "self", ["name": "Swims", "members": []])])
        await at.cx.spaces.refresh()
        let rows = GroupRowsModel(at.cx), strip = FriendsGroupsModel(at.cx), settings = SpaceSettingsModel(at.cx)
        rows.start()
        strip.start()
        settings.start()
        await at.social.until { rows.groups.map(\.name).sorted() == ["Club", "Swims"] }
        for person in [blair, me] {
            let page = AtGroupPageModel(at.cx, ref: person)
            page.start()
            await at.settle()
            #expect(!at.groups.isKnown(person))
            page.stop()
        }
        at.backend.invite(me, to: blair)
        await at.groups.refresh()
        await at.settle()
        #expect(rows.groups.map(\.name).sorted() == ["Club", "Swims"] && settings.groups.map(\.name).sorted() == ["Club", "Swims"])
        #expect(strip.groups.filter { $0.did == nil }.map(\.name).sorted() == ["Club", "Swims"])
        #expect(at.groups.group(ofSpace: hers) == nil && at.groups.group(ofSpace: club) == nil && at.groups.group(ofSpace: tracking) == crew)
        rows.stop()
        strip.stop()
        settings.stop()
    }

    /// Under its own name and picture. The web says "A private group" (C-294).
    @Test func friendsStripNamesTheGroup() async throws {
        let at = try await open()
        at.set { $0.profile?.about?.avatar = ["ref": ["$link": "bafkpic"]] }
        let strip = FriendsGroupsModel(at.cx)
        strip.start()
        await at.social.until { strip.groups.contains { $0.name == "Club" } }
        await at.settle()
        #expect(Set(strip.groups) == [
            FriendsGroup(uri: club, mine: true, name: "Club", members: 1),
            FriendsGroup(uri: tracking, mine: false, name: "The Crew", members: 2, did: crew, avatarCid: "bafkpic", ref: "crew.groups.test"),
        ])
        // Its members come from its own roster, never from the space.
        #expect(asked(at) == [.string(club)])
        // Before its profile is read, and its members for the first time.
        at.set { ($0.handle, $0.profile, $0.roster, $0.lastCount) = (nil, nil, nil, nil) }
        let bare = try #require(strip.groups.first { $0.uri == tracking })
        #expect(bare.name == "A group" && bare.members == nil && bare.ref == crew && bare.avatarCid == nil)
        strip.stop()
    }

    /// Whose spaces they are: a private group's while one shows, or a challenge
    /// in one.
    @Test func friendsStripSaysWhoseSpaceItIs() async throws {
        let at = try await open(), strip = FriendsGroupsModel(at.cx), store = at.social.store
        #expect(strip.spaceNote == "Private groups and their standings are in a private space.")
        at.cx.spaces.update { spaces in spaces.groups.removeAll { $0.uri == club } }
        #expect(strip.groups.map(\.did) == [crew] && strip.spaceNote == "Only the group’s members can open what’s in it.")
        func challenge(in space: String) -> RepoRecord {
            RepoRecord(uri: "\(space)/\(me)/\(TrackerCollection.challenge.nsid)/km", rkey: "km", collection: TrackerCollection.challenge.nsid,
                       value: ["name": "Km", "startDate": "2026-10-01T00:00:00Z", "endDate": "2026-10-31T00:00:00Z"])
        }
        store.challenges = [challenge(in: tracking)]
        #expect(strip.entries.count == 1 && strip.spaceNote == "Only the group’s members can open what’s in it.")
        store.challenges = [challenge(in: club)]
        #expect(strip.entries.count == 1 && strip.spaceNote == "Private groups and their standings are in a private space.")
        store.challenges = []
        at.groups.update { ($0.mine, $0.groups) = ([], [:]) }
        #expect(strip.spaceNote != nil)
    }

    /// Its page's head: the web says "Private group" of any space (C-301).
    @Test(arguments: [true, false]) func aChallengeSaysWhichKindOfGroupItIsIn(_ isAtGroup: Bool) async throws {
        let at = try await open(), space = isAtGroup ? tracking : club, uri = "\(space)/\(me)/\(TrackerCollection.challenge.nsid)/km"
        let challenge = RepoRecord(uri: uri, rkey: "km", collection: TrackerCollection.challenge.nsid, space: space,
                                   value: ["name": "Km", "startDate": "2026-10-01T00:00:00Z", "endDate": "2026-10-31T00:00:00Z"])
        at.social.store.challenges = [challenge]
        let page = ChallengePageModel(at.cx, uri: uri), facts = page.facts(challenge, now: at.cx.clock.now()) { _ in PageFoot() }
        #expect(facts.inSpace && facts.inAtGroup == isAtGroup)
        #expect(Groups.eyebrowFor(space: facts.inSpace, atGroup: facts.inAtGroup, visibility: nil, count: 3)
            == (isAtGroup ? "Group · 3 people" : "Private group · 3 people"))
    }

    /// New tracker's Which space, and anywhere else a space is named.
    @Test func whatASpaceIsCalled() async throws {
        let at = try await open()
        let spaces = at.cx.spaces, groups = at.groups
        #expect(spaces.groupName(club, groups).isEmpty)
        await spaces.loadLabel(club)
        #expect(spaces.groupName(club, groups) == "Club" && spaces.groupName(tracking, groups) == "The Crew")
        at.set { $0.profile = nil }
        #expect(spaces.groupName(tracking, groups) == "@crew.groups.test")
        at.set { $0.handle = nil }
        #expect(spaces.groupName(tracking, groups).isEmpty)
        #expect(groups.group(ofSpace: tracking) == crew && groups.group(ofSpace: club) == nil && groups.group(ofSpace: nil) == nil)
    }

    /// Its handle, its DID and its space are one page's.
    @Test func whichGroupAnAddressNames() async throws {
        let at = try await open(), groups = at.groups
        for ref in ["crew.groups.test", " @Crew.groups.test ", crew, tracking] { #expect(groups.did(named: ref) == crew, "\(ref)") }
        // A DID is one whether or not anyone has asked about it.
        #expect(groups.did(named: "did:plc:nobody7knows7this7one7x") == "did:plc:nobody7knows7this7one7x")
        for ref in ["nobody.groups.test", club, ""] { #expect(groups.did(named: ref) == nil, "\(ref)") }
    }

    @Test func aMembersTrackerSaysWhoseSpaceItIsIn() async throws {
        let km = "\(tracking)/\(blair)/\(TrackerCollection.number.nsid)/km"
        let at = try await open([SocialWorld.Net.row(tracking, blair, .number, "km", ["name": "Crew km", "inputMethod": "value", "unit": "km"])])
        let page = RemoteTrackerModel(at.cx, uri: km)
        page.start()
        await at.settle()
        #expect(page.group == tracking && page.groupName == "The Crew")
        // No name is looked for in the space itself.
        #expect(at.cx.spaces.labelsBySpace[tracking] == nil)
        page.stop()
    }

    @Test func aRowAboutAGroupWearsItsPicture() async throws {
        let at = try await open()
        at.set { $0.profile?.about?.avatar = ["ref": ["$link": "bafkpic"]] }
        let page = NotificationsPageModel(at.cx, NotificationStore(kv: at.social.world.device.kv, connectivity: at.social.world.network) { _ in (true, []) })
        func row(_ type: String, _ did: String, _ name: String? = nil) -> NotificationRow { NotificationRow(type: type, actorDid: did, groupName: name) }
        let about = try #require(page.group(row("group_requests", crew, "The Crew")))
        #expect(about == (crew, "The Crew", "bafkpic"))
        let other = try #require(page.group(row("group_invite", walkers)))
        #expect(other == (walkers, "A group", nil))
        #expect(page.group(row("follow", blair)) == nil)
    }
}
