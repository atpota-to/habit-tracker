// 13-screens-social-you.md §6.10: an Atmosphere Group's page.
//
// What the store does with each write is `AtGroupStoreTests`'; the sheets that
// run the group have suites of their own.

import Foundation
import Testing
@testable import TrackerKit

private typealias Rig = AtGroupPageRig
private let me = Rig.me, crew = Rig.crew, walkers = Rig.walkers, alex = Rig.alex, blair = Rig.blair, casey = Rig.casey
private let offline = "info This needs a connection."

@MainActor struct AtGroupPageModelTests {
    private func rows(_ page: AtGroupPageModel) -> [AtGroupPage.RunRow.ID] {
        if case .rows(let rows) = page.run { rows.map(\.id) } else { [] }
    }

    private func waiting(_ page: AtGroupPageModel) -> [AtGroupPageModel.Request] {
        if case .list(let rows) = page.requests { rows } else { [] }
    }

    /// Casey has asked to join the Crew.
    private func asked(_ backend: GroupBackend, _ message: String? = "Let me in") {
        backend.edit {
            var request: JSONObject = ["member": .string(casey), "createdAt": .string(GroupBackend.now)]
            request["message"] = message.map(JSONValue.string)
            $0.groups[crew]?.requests = [request]
        }
    }

    // MARK: Finding it

    @Test func opensByItsHandle() async throws {
        let at = try await Rig.open()
        // One of yours needs no looking up.
        let page = AtGroupPageModel(at.cx, ref: " @Crew.groups.test")
        #expect(page.did == crew && page.body == .page && page.title == "The Crew")
        page.start()
        await at.settle()
        #expect(!at.backend.takeCalls().contains { $0.contains("resolve") })
        #expect(page.handle == "crew.groups.test" && page.kicker == "Group · 2 members" && page.about.isEmpty && page.site == nil && page.avatarCid == nil)
        #expect(page.standing == .known(.member) && !page.showsJoin && page.isIn && page.policyLabel == "People ask, and an admin lets them in")
        #expect(page.note == "Only the group’s members can open what’s in it.")
        page.stop()

        let held = at.backend.hold("resolve")
        let other = AtGroupPageModel(at.cx, ref: "walkers.groups.test")
        other.start()
        await at.settle()
        #expect(other.body == .page && other.did == nil && other.head == .loading && other.title == "A group" && other.kicker == nil)
        #expect(other.isLooking && other.loadingLabel == "Finding the group…" && !other.showsJoin)
        held.open()
        await at.settle()
        #expect(other.did == walkers && !other.isLooking && other.title == "Walkers" && other.kicker == "Group · Open to join")
        #expect(other.showsJoin && other.standing.action == "Join" && !other.isIn && other.note == "What’s in the group is for its members.")
        #expect(other.members.isEmpty && other.challenges == nil && other.run == nil && other.requests == nil && other.rules.isEmpty && other.unconfirmed == nil)
        other.stop()
    }

    /// Nothing has that name, or nobody could say: only the second is asked again.
    @Test func notFoundIsntUnreached() async throws {
        let at = try await Rig.open()
        let none = await at.page("nobody.groups.test")
        #expect(none.body == .notFound && none.title == "That group couldn’t be found" && none.kicker == nil)
        none.stop()

        at.backend.refuse("resolve", 503, nil, "down")
        let page = await at.page("walkers.groups.test")
        #expect(page.body == .unreached && page.title == "@walkers.groups.test" && page.kicker == nil && !page.showsJoin)
        // Try again says it is trying, over the line that says it failed.
        let gate = at.backend.hold("resolve")
        page.retry()
        await at.settle()
        #expect(page.body == .unreached && page.isLooking)
        gate.open()
        await at.settle()
        #expect(page.body == .unreached && !page.isLooking)
        at.backend.accept("resolve")
        page.retry()
        await at.settle()
        #expect(page.body == .page && page.title == "Walkers")
        page.stop()
    }

    @Test func theNetworkBackReadsWhatFailed() async throws {
        let at = try await Rig.open()
        at.backend.refuse("resolve", 503, nil, "down")
        let page = await at.page("walkers.groups.test")
        await at.social.set(online: false)
        at.backend.accept("resolve")
        await at.social.set(online: true)
        await at.settle()
        #expect(page.title == "Walkers")
        // Nothing failed since, so the next time asks nothing.
        _ = at.backend.takeCalls()
        await at.social.set(online: false)
        await at.social.set(online: true)
        await at.settle()
        #expect(at.backend.takeCalls().isEmpty)
        page.stop()
    }

    @Test func whereGroupsDontWork() async throws {
        let at = try await Rig.open()
        let page = await at.page()
        at.groups.update { ($0.status, $0.reason) = (.off, .pds) }
        #expect(page.body == .off(hostLacksSpaces: true) && page.title == "Groups aren’t available here" && page.kicker == nil)
        at.groups.update { $0.reason = .backend }
        #expect(page.body == .off(hostLacksSpaces: false))
        page.stop()

        // Not known yet isn't no, and offline it can't be.
        at.groups.update { ($0.status, $0.reason) = (.idle, nil) }
        let early = AtGroupPageModel(at.cx, ref: "nobody.groups.test")
        early.start()
        #expect(early.body == .page && early.title == "A group" && !early.isLooking)
        await at.social.set(online: false)
        #expect(early.body == .unreached)
        // It looks as soon as groups are known to work.
        await at.social.set(online: true)
        at.groups.update { $0.status = .ready }
        await at.settle()
        #expect(early.body == .notFound)
        early.stop()
    }

    // MARK: The head

    @Test func whatItSaysOfItself() async throws {
        let backend = Rig.crew()
        backend.edit { state in
            let patch = AtGroupAboutPatch(displayName: "The Crew", description: "We run.", website: "https://crew.example/")
            state.put(AtGroups.aboutRecord(nil, patch), AtGroups.metaSpace(of: crew)!, crew, AtGrp.about, "self")
        }
        let at = try await Rig.open(backend)
        let page = await at.page(crew)
        #expect(page.handle == "crew.groups.test" && page.about == "We run." && page.head == .ready)
        #expect(page.site?.words == "crew.example" && page.site?.url.absoluteString == "https://crew.example/")
        at.set { $0.profile?.about?.avatar = ["ref": ["$link": "bafkpic"]] }
        #expect(page.avatarCid == "bafkpic")
        // Nobody has said this one's handle, and a DID isn't shown.
        #expect(AtGroupPageModel(at.cx, ref: walkers).handle == nil)
        // One only its members see.
        at.set(walkers) { ($0.handle, $0.profileState) = ("walkers.groups.test", .closed) }
        let shut = AtGroupPageModel(at.cx, ref: walkers)
        #expect(shut.head == .ready && shut.title == "@walkers.groups.test" && shut.about == "Only its members can see what this group says about itself.")
        // One that couldn't be read keeps a name to say it of.
        at.set(walkers) { $0.profileState = .error }
        #expect(shut.head == .failed && shut.title == "@walkers.groups.test" && shut.about.isEmpty && shut.kicker == "Group")
        page.stop()
    }

    /// For as long as its members can't be read, it is one you're in: never
    /// offered to join, nor told that it is for its members as a stranger is.
    @Test func oneOfYoursBeforeItsMembersAreRead() async throws {
        let at = try await Rig.open(Rig.crew(tracking: true))
        at.set { $0.roster = nil }
        // Its profile's read and its members'.
        let gates = [at.backend.hold("read"), at.backend.hold("read")]
        at.backend.refuse("read", 503, nil, "down")
        let page = await at.page()
        #expect(page.standing == .reading && page.isIn && !page.showsJoin && page.membersState == .loading && page.members.isEmpty)
        let words = (note: "Only the group’s members can open what’s in it.", policy: "People ask, and an admin lets them in")
        #expect(page.note == words.note && page.policyLabel == words.policy)
        // Its space was kept, so what is in it shows meanwhile.
        guard case .list(Rig.tracking, _, _) = page.challenges else { return #expect(Bool(false), "no challenges") }
        for gate in gates { gate.open() }
        await at.settle()
        #expect(page.standing == .reading && page.membersState == .failed && page.run == nil)
        #expect(page.note == words.note && page.policyLabel == words.policy)
        at.backend.accept("read")
        page.retry()
        await at.settle()
        #expect(page.standing == .known(.member) && page.membersState == .list)

        // Put out of it, by a host that then has nothing to say.
        at.set { ($0.roster, $0.rosterState) = (nil, .closed) }
        #expect(at.groups.mine == [crew] && !page.isIn && page.standing.action == "Ask to join" && page.challenges == nil)
        #expect(page.note == "What’s in the group is for its members." && page.policyLabel.isEmpty)
        page.stop()
    }

    // MARK: Joining

    @Test func joinsAnOpenGroup() async throws {
        let at = try await Rig.open()
        let page = await at.page(walkers)
        let gate = at.backend.hold("rpc")
        let press = Task { await page.press() }
        await at.settle()
        #expect(page.doing == .join && page.standing.busyLabel == "Asking")
        // A second press meanwhile isn't a second request.
        await page.press()
        gate.open()
        await press.value
        await at.settle()
        #expect(at.said == ["success You’re in Walkers."] && page.doing == nil && page.standing.isMember && page.kicker == "Group · 1 member")
        #expect(at.backend.takeCalls().filter { $0.hasSuffix("requestJoin") }.count == 1)
        page.stop()
    }

    /// The answer is there before the list that has you in it: the button is on
    /// its way out, or gone.
    @Test func inBeforeItsListSaysSo() async throws {
        let at = try await Rig.open()
        let page = await at.page(walkers)
        #expect(page.showsJoin && !page.isComingIn)
        let gate = at.backend.hold("read")
        await page.press()
        #expect(at.said == ["success You’re in Walkers."] && page.doing == nil && page.showsJoin == page.isComingIn)
        gate.open()
        await at.settle()
        #expect(!page.showsJoin && !page.isComingIn && page.standing.isMember)
        page.stop()
    }

    @Test func asksToJoinWithAMessage() async throws {
        let at = try await Rig.open(Rig.crew([]))
        let page = await at.page()
        #expect(page.standing == .known(.approval) && page.joinLine == "An admin lets people in." && page.joinWaits == nil)
        await page.press()
        #expect(page.sheet == .ask && page.doing == nil)
        page.message = "I run on Sundays"
        // Refused: the sheet stays, and what was typed.
        at.backend.refuse("rpc", 503, nil, "down", once: true)
        await page.sendRequest()
        #expect(page.sheet == .ask && page.message == "I run on Sundays" && at.said.isEmpty && at.refusals == ["error Couldn’t ask to join."])
        await page.sendRequest()
        #expect(page.sheet == nil && page.message.isEmpty && at.said == ["success Asked. An admin lets you in."])
        #expect(at.backend.read { $0.groups[crew]?.requests.first?["message"] } == "I run on Sundays")

        // And takes it back.
        #expect(page.standing == .known(.pending) && page.standing.isQuiet && page.joinLine == "You asked to join. An admin lets you in.")
        at.clear()
        await page.press()
        #expect(at.said == ["success Your request is withdrawn."] && page.standing == .known(.approval))
        page.stop()
    }

    /// Let in, but their own side couldn't be written: the page has moved on to
    /// Confirm, so Ask to join gives way.
    @Test func letInButNotConfirmed() async throws {
        let at = try await Rig.open(Rig.crew([]))
        let page = await at.page()
        await page.press()
        // An invite made elsewhere has it let them in at once.
        at.backend.invite(me, to: crew)
        at.backend.refuse("com.atproto.space.putRecord", 503, nil, "down", once: true)
        await page.sendRequest()
        await at.settle()
        #expect(at.said.isEmpty && at.refusals == ["error Couldn’t confirm it."])
        #expect(page.standing == .known(.confirm) && page.sheet == nil && page.isIn && page.note == "What’s in the group is for its members.")
        await page.press()
        #expect(at.said == ["success You’re in The Crew."] && page.standing.isMember)
        page.stop()
    }

    @Test func takesUpAnInviteOrTurnsItDown() async throws {
        let backend = Rig.crew([])
        backend.invite(me, to: crew, message: "Come and run")
        backend.invite(me, to: walkers)
        let at = try await Rig.open(backend)
        let page = await at.page()
        #expect(page.standing.canTurnDown && page.standing.action == "Join" && page.joinLine == "The group invited you: “Come and run”" && page.invite?.group == crew)
        await page.press()
        await at.settle()
        #expect(at.said == ["success You’re in The Crew."] && page.invite == nil && page.standing.isMember)
        page.stop()

        at.clear()
        let other = await at.page(walkers)
        #expect(other.joinLine == "The group invited you.")
        await other.turnDown()
        #expect(at.said == ["success The invite is turned down."] && other.standing == .known(.open))
        // Nothing left to turn down.
        await other.turnDown()
        #expect(at.said.count == 1)
        other.stop()
    }

    /// The host's answer said neither: the store says it couldn't, and the
    /// sheet stays with the message.
    @Test func anAnswerNobodyCanRead() async throws {
        let at = try await Rig.open(Rig.crew([]))
        let page = await at.page()
        await page.press()
        page.message = "Hello"
        at.backend.edit { $0.joinSays = "waitlisted" }
        await page.sendRequest()
        #expect(at.refusals == ["error Couldn’t ask to join."] && at.said.isEmpty && page.sheet == .ask && page.message == "Hello")
        page.stop()
    }

    // MARK: Offline

    @Test func offlineAPressSaysWhy() async throws {
        let at = try await Rig.open(Rig.crew(), signedIn: true)
        let page = await at.page(), other = await at.page(walkers)
        await at.social.set(online: false)
        at.clear()
        func press(_ words: String = offline, _ act: () async -> Void) async {
            await act()
            #expect(at.said == [words] && page.sheet == nil && other.sheet == nil && page.doing == nil && other.doing == nil)
            at.clear()
        }
        #expect(other.joinWaits == "This needs a connection." && page.joinWaits == nil)
        await press { await other.press() }
        await press { await page.setUp() }
        await press { await page.signOut() }
        await press { await page.open(.details) }
        await press { page.openDelete() }
        await press("info Leaving needs a connection.") { page.openLeave() }
        let blairs = try #require(page.members.first { !$0.isYou })
        await press { page.openRoles(blairs) }
        await press { page.openRemove(blairs) }
        await press("info Leaving needs a connection.") { #expect(await !page.carryOut(.leave)) }
        await press { await page.letIn(AtGroupPageModel.Request(person: blairs.person, title: "Casey", subtitle: "")) }
        #expect(at.backend.takeCalls().isEmpty)
        page.stop()
        other.stop()
    }

    // MARK: Challenges

    private func challenge(_ did: String, _ rkey: String, _ name: String, _ end: String) -> JSONValue {
        SocialWorld.Net.row(Rig.tracking, did, .challenge, rkey, ["name": .string(name), "startDate": "2026-10-01", "endDate": .string(end)])
    }

    @Test func itsChallenges() async throws {
        let at = try await Rig.open(Rig.crew(["member"], tracking: true))
        at.social.net.space([challenge(blair, "late", "Late", "2026-10-31"), challenge(blair, "soon", "Soon", "2026-10-20")])
        let page = await at.page()
        func names() -> [String] {
            if case .list(Rig.tracking, let rows, .ready) = page.challenges { rows.compactMap { $0.value["name"]?.stringValue } } else { [] }
        }
        #expect(names() == ["Soon", "Late"])
        // One of yours shows before it is read back.
        var mine = StoreVectors.row("challenge", "mine", ["name": "Mine", "startDate": "2026-10-01", "endDate": "2026-10-25"])
        mine.uri = "\(Rig.tracking)/\(me)/\(TrackerCollection.challenge.nsid)/mine"
        mine.space = Rig.tracking
        at.social.store.challenges.append(mine)
        #expect(names() == ["Soon", "Mine", "Late"])

        // Try again reads them again: the web reads only the group.
        at.social.net.fail("read")
        page.retry()
        await at.settle()
        guard case .list(_, let kept, .error) = page.challenges else { return #expect(Bool(false), "it didn’t fail") }
        #expect(kept.count == 3)
        at.social.net.mend("read")
        page.retry()
        await at.settle()
        #expect(names().count == 3)
        page.stop()
    }

    @Test func beforeItHasSomewhereToKeepThem() async throws {
        let member = try await Rig.open(Rig.crew(["member"]))
        let theirs = await member.page()
        #expect(theirs.challenges == .noTracking(canSetUp: false) && theirs.run == nil)
        theirs.stop()

        // Setting it up takes a permission of its own: being an admin isn't enough.
        let backend = Rig.crew()
        let admin = try await Rig.open(backend)
        let page = await admin.page()
        #expect(page.challenges == .noTracking(canSetUp: false))
        page.stop()
    }

    /// The Crew's admins may make its tracker space.
    private func maySetUp() -> GroupBackend {
        let backend = Rig.crew()
        backend.edit { state in
            state.put(["$type": .string(AtGrp.role), "canAssign": ["*"],
                       "permissions": [.string(AtGrp.PermissionSet.admin), .string("space:\(AtGrp.trackerSpaceType)?manage=create&manage=update")]],
                      AtGroups.membersSpace(of: crew)!, crew, AtGrp.role, "admin")
        }
        return backend
    }

    @Test func setsUpTrackingAfterSigningIn() async throws {
        let at = try await Rig.open(maySetUp())
        let page = await at.page()
        #expect(page.challenges == .noTracking(canSetUp: true) && page.run == .signIn && !page.isSignedIn)
        // Closed, or turned away: nothing is made.
        at.groups.signIn = { _, _ in .cancelled }
        await page.setUp()
        #expect(at.said.isEmpty && at.refusals.isEmpty && page.doing == nil)
        at.groups.signIn = { _, _ in .refused("Not you") }
        await page.setUp()
        #expect(at.said == ["error Couldn’t sign in as the group: Not you"] && page.challenges == .noTracking(canSetUp: true))
        at.clear()

        at.groups.signIn = { [backend = at.backend] group, did in
            backend.approve(group, as: did)
            return .signedIn
        }
        let gate = at.backend.hold("com.atproto.space.createSpace")
        let press = Task { await page.setUp() }
        await at.settle()
        #expect(page.doing == .setUp && page.isSignedIn && at.said == ["success You’re signed in as the group."])
        gate.open()
        await press.value
        await at.settle()
        #expect(at.said.last == "success Tracking is set up. Start a challenge in the group.")
        guard case .list(_, let none, _) = page.challenges else { return #expect(Bool(false), "nowhere to keep them") }
        #expect(none.isEmpty && !rows(page).contains(.setUp) && rows(page).contains(.tracking))
        page.stop()
    }

    @Test func setsUpTrackingFromItsRow() async throws {
        let at = try await Rig.open(maySetUp(), signedIn: true)
        let page = await at.page()
        #expect(rows(page).contains(.setUp) && !rows(page).contains(.tracking))
        await page.open(.setUp)
        #expect(at.said == ["success Tracking is set up. Start a challenge in the group."] && page.sheet == nil)
        page.stop()
    }

    // MARK: Members and rules

    @Test func whoIsInIt() async throws {
        let backend = Rig.crew()
        backend.edit { state in
            state.put(AtGroups.membershipRecord(roles: ["member"], createdAt: GroupBackend.now), AtGroups.membersSpace(of: crew)!, crew, AtGrp.membership, casey)
            for (rkey, title) in [("a", "Be kind"), ("b", "Be on time")] {
                state.put(["$type": .string(AtGrp.rule), "title": .string(title)], AtGroups.membersSpace(of: crew)!, crew, AtGrp.rule, rkey)
            }
        }
        let at = try await Rig.open(backend)
        let page = await at.page()
        #expect(page.members.map(\.title).sorted() == ["Blair Reed", "You"] && page.kicker == "Group · 2 members" && !page.isPartial)
        let mine = try #require(page.members.first { $0.isYou }), hers = try #require(page.members.first { !$0.isYou })
        #expect(mine.id == me && mine.subtitle == "Admin" && hers.id == blair && hers.subtitle == "@blair.test")
        // Roles and Remove are done as the group.
        #expect(!hers.mayRoles && !hers.mayRemove)
        at.set { $0.session = AtGroupSession(isSignedIn: true) }
        let now = try #require(page.members.first { !$0.isYou })
        #expect(now.mayRoles && now.mayRemove && page.members.first(where: \.isYou)?.mayRemove == false)
        #expect(page.unconfirmed == "One person it let in hasn’t confirmed yet." && page.rules.map(\.title) == ["Be kind", "Be on time"])
        at.set { $0.roster?.isPartial = true }
        #expect(page.isPartial)
        page.stop()

        // Who hasn't confirmed is for whoever lets people in.
        let plain = Rig.crew(["member"])
        plain.edit { $0.put(AtGroups.membershipRecord(roles: ["member"], createdAt: GroupBackend.now), AtGroups.membersSpace(of: crew)!, crew, AtGrp.membership, casey) }
        let other = try await Rig.open(plain)
        let theirs = await other.page()
        #expect(theirs.members.count == 2 && theirs.unconfirmed == nil && theirs.members.first(where: \.isYou)?.subtitle == "")
        theirs.stop()
    }

    @Test func putsSomeoneOut() async throws {
        let at = try await Rig.open(signedIn: true)
        let page = await at.page()
        let hers = try #require(page.members.first { !$0.isYou })
        page.openRemove(hers)
        let ask = AtGroupPage.Confirm.remove(did: blair, name: "Blair Reed")
        #expect(page.sheet == .confirm(ask))
        at.backend.refuse("act", 503, nil, "down", once: true)
        #expect(await !page.carryOut(ask))
        #expect(page.sheet == .confirm(ask) && at.said.isEmpty && at.refusals.count == 1 && !page.isConfirming)
        #expect(await !page.carryOut(ask))
        await at.settle()
        #expect(page.sheet == nil && at.said == ["success Blair Reed is out of The Crew."] && page.members.map(\.title) == ["You"])
        page.stop()
    }

    // MARK: Who waits to join

    @Test func letsSomeoneIn() async throws {
        let backend = Rig.crew()
        asked(backend)
        let at = try await Rig.open(backend)
        let page = await at.page()
        #expect(page.requests == nil)
        let gate = at.backend.hold("org.atgrp.listJoinRequests")
        await page.signIn()
        await at.settle()
        #expect(at.said == ["success You’re signed in as the group."] && page.requests == .loading)
        gate.open()
        await at.settle()
        let casey = try #require(waiting(page).first)
        #expect(casey.title == "@casey.test" && casey.subtitle == "Let me in")
        at.clear()

        // One answer at a time.
        let slow = at.backend.hold("com.atproto.space.putRecord")
        let press = Task { await page.letIn(casey) }
        await at.settle()
        #expect(page.answering == .init(did: casey.id, isLettingIn: true))
        await page.turnAway(casey)
        slow.open()
        await press.value
        #expect(page.answering == nil && at.said == ["success @casey.test is in."] && page.requests == .list([]))
        #expect(page.unconfirmed != nil)
        page.stop()
    }

    @Test func turnsSomeoneAway() async throws {
        let backend = Rig.crew()
        asked(backend, nil)
        let at = try await Rig.open(backend, signedIn: true)
        let page = await at.page()
        let casey = try #require(waiting(page).first)
        #expect(casey.subtitle.isEmpty)
        at.backend.refuse("act", 503, nil, "down", once: true)
        await page.turnAway(casey)
        #expect(at.said.isEmpty && at.refusals.count == 1 && waiting(page).count == 1)
        await page.turnAway(casey)
        #expect(at.said == ["success @casey.test’s request is turned down."] && waiting(page).isEmpty)
        page.stop()
    }

    @Test func requestsThatCantBeRead() async throws {
        let backend = Rig.crew()
        asked(backend)
        backend.refuse("org.atgrp.listJoinRequests", 503, nil, "down")
        let at = try await Rig.open(backend, signedIn: true)
        let page = await at.page()
        #expect(page.requests == .failed)
        at.backend.accept("org.atgrp.listJoinRequests")
        page.retry()
        await at.settle()
        #expect(waiting(page).count == 1)
        page.stop()

        // A host that won't show them to these roles: nothing is said.
        let shut = Rig.crew()
        shut.refuse("org.atgrp.listJoinRequests", 403, "Forbidden")
        let other = try await Rig.open(shut, signedIn: true)
        let theirs = await other.page()
        #expect(theirs.requests == nil)
        theirs.stop()
    }

    // MARK: Run the group

    @Test func whetherYouAreSignedInAsIt() async throws {
        let at = try await Rig.open()
        at.set { ($0.session, $0.sessionState) = (nil, .idle) }
        let gate = at.backend.hold("session")
        at.backend.refuse("session", 503, nil, "down")
        let page = await at.page()
        #expect(page.run == .loading)
        gate.open()
        await at.settle()
        // The web keeps loading here.
        #expect(page.run == .failed)
        at.backend.accept("session")
        page.retry()
        await at.settle()
        #expect(page.run == .signIn && !page.canDelete)
        await page.signIn()
        await at.settle()
        #expect(rows(page) == [.details, .joinPolicy, .visibility, .listing, .roles, .rules, .invite, .invitesOut] && page.canDelete)
        // What two of them say is read once it may be.
        guard case .rows(let said) = page.run else { return }
        #expect(said.first { $0.id == .visibility }?.value == "Anyone" && said.first { $0.id == .listing }?.value == "Not listed")
        #expect(said.first { $0.id == .joinPolicy }?.value == "Ask to join")

        await page.open(.details)
        #expect(page.sheet == .run(.details))
        page.sheet = nil
        at.clear()
        await page.signOut()
        #expect(at.said == ["success You’re signed out as the group."] && page.run == .signIn && page.requests == nil)
        page.stop()
    }

    @Test func aSignInThatDoesntCome() async throws {
        let at = try await Rig.open()
        let page = await at.page()
        for (end, said, refused) in [(AtGroupSignIn.cancelled, [String](), [String]()), (.refused(""), ["error Couldn’t sign in as the group."], []),
                                     (.failed(XRPCError(status: nil, code: nil, message: "")), [], ["error Couldn’t reach the group’s host."])] {
            at.clear()
            at.groups.signIn = { _, _ in end }
            await page.signIn()
            #expect(at.said == said && at.refusals == refused && page.doing == nil && !page.isSignedIn)
        }
        page.stop()
    }

    /// A plain member runs nothing, and nothing is asked for it.
    @Test func aPlainMember() async throws {
        let at = try await Rig.open(Rig.crew(["member"]))
        let page = await at.page()
        #expect(page.run == nil && page.requests == nil && !page.canDelete && page.standing.isMember)
        #expect(!at.backend.takeCalls().contains { $0.hasSuffix(" session") || $0.contains(" act ") })
        page.stop()
    }

    // MARK: Its sheets

    /// A sheet goes with what it was for, and only then.
    @Test func sheetsGoWithWhatTheyWereFor() async throws {
        let at = try await Rig.open(Rig.crew(tracking: true), signedIn: true)
        let page = await at.page()
        let hers = try #require(page.members.first { !$0.isYou }), roster = page.entry?.roster
        func closes(_ open: AtGroupPageModel.Sheet, _ change: (inout AtGroupEntry) -> Void) async {
            page.sheet = open
            // Signed out of the group: what was typed stays.
            at.set { $0.session = AtGroupSession(isSignedIn: false) }
            await at.social.settle()
            #expect(page.sheet == open)
            at.set { change(&$0) }
            await at.social.settle()
            #expect(page.sheet == nil, "\(open)")
            at.set { ($0.roster, $0.session) = (roster, AtGroupSession(isSignedIn: true)) }
            await at.social.settle()
        }
        func demoted(_ entry: inout AtGroupEntry) {
            for i in entry.roster?.members.indices ?? 0 ..< 0 where entry.roster?.members[i].did == me { entry.roster?.members[i].roles = ["member"] }
        }
        func withoutBlair(_ entry: inout AtGroupEntry) { entry.roster?.members.removeAll { $0.did == blair } }
        await closes(.run(.details), demoted)
        await closes(.memberRoles(did: hers.id, name: hers.title), withoutBlair)
        await closes(.memberRoles(did: hers.id, name: hers.title), demoted)
        await closes(.confirm(.remove(did: hers.id, name: hers.title)), withoutBlair)
        await closes(.confirm(.delete), demoted)
        await closes(.confirm(.leave)) { $0.roster?.members.removeAll { $0.did == me } }
        page.openRoles(hers)
        #expect(page.sheet == .memberRoles(did: blair, name: "Blair Reed"))
        page.stop()
    }

    // MARK: Leaving and deleting

    @Test func leaves() async throws {
        let at = try await Rig.open(Rig.crew(["member"]))
        let page = await at.page()
        page.openLeave()
        #expect(page.sheet == .confirm(.leave))
        at.backend.refuse("rpc", 503, nil, "down", once: true)
        #expect(await !page.carryOut(.leave))
        // It stays, and so does the question.
        #expect(page.sheet == .confirm(.leave) && page.standing.isMember && at.said.isEmpty)
        let gate = at.backend.hold("rpc")
        let press = Task { await page.carryOut(.leave) }
        await at.settle()
        #expect(page.isConfirming)
        #expect(await !page.carryOut(.leave))
        gate.open()
        #expect(await press.value)
        await at.settle()
        // Out of it, and the page goes as it was.
        #expect(at.groups.mine.isEmpty && at.said == ["success You left The Crew."] && page.sheet == nil && page.standing.isMember && page.members.count == 2)
        // Unless it isn't going: another page came over it meanwhile.
        page.stay(after: .leave)
        #expect(page.body == .page && page.standing == .known(.approval) && !page.isIn && page.members.isEmpty)
        page.stop()
        let again = await at.page()
        #expect(again.standing == .known(.approval) && !again.isIn)
        again.stop()
    }

    @Test func deletesIt() async throws {
        let at = try await Rig.open(signedIn: true)
        let page = await at.page()
        page.openDelete()
        #expect(page.sheet == .confirm(.delete))
        #expect(await page.carryOut(.delete))
        await at.settle()
        #expect(at.said == ["success The Crew is deleted."] && at.groups.groups[crew] == nil && page.title == "The Crew" && page.sheet == nil && page.body == .page)
        page.stay(after: .delete)
        #expect(page.body == .notFound)
        page.stop()
    }

    // MARK: Another account

    /// One thing done from the page, and what its answer waits at.
    enum Act: String, CaseIterable, Sendable {
        case join, ask, withdraw, confirm, turnDown, signIn, setUp, setUpAfterSigningIn, signOut, letIn, turnAway, remove, leave, delete
    }

    /// The account changed while the answer was on its way: nothing is said to
    /// the next one, and nothing goes on as it. `page`: the groups' store hasn't
    /// heard yet, so it is the page's own look that has to say so.
    @Test(arguments: Act.allCases, ["both", "page"]) func theAccountGoesInTheMiddle(_ act: Act, _ who: String) async throws {
        let backend: GroupBackend = switch act {
        case .ask, .turnDown, .withdraw: Rig.crew([])
        case .confirm: Rig.crew(unconfirmed: true)
        default: maySetUp()
        }
        if act == .turnDown { _ = backend.invite(me, to: crew) }
        asked(backend)
        let at = try await Rig.open(backend, signedIn: ![.signIn, .setUpAfterSigningIn, .ask, .turnDown, .withdraw, .confirm].contains(act))
        if act == .withdraw { #expect(await at.groups.join(crew) == .pending) }
        if act == .confirm { at.groups.update { $0.mine = []; $0.asked = [:] } }
        let page = await at.page(act == .join ? walkers : crew)
        let hers = page.members.first { !$0.isYou }
        if act == .ask { await page.press() }
        page.message = "Hello"
        at.clear()

        let gate = FakeStoreServices.Gate()
        if [.signIn, .setUpAfterSigningIn].contains(act) {
            at.groups.signIn = { _, _ in
                try? await gate.wait()
                return .signedIn
            }
        }
        let held = [.signIn, .setUpAfterSigningIn].contains(act) ? gate : at.backend.hold(nth: 1)
        let press = Task { () -> Bool in
            switch act {
            case .join, .withdraw, .confirm: await page.press()
            case .ask: await page.sendRequest()
            case .turnDown: await page.turnDown()
            case .signIn: await page.signIn()
            case .setUp, .setUpAfterSigningIn: await page.setUp()
            case .signOut: await page.signOut()
            case .letIn: await page.letIn(waiting(page)[0])
            case .turnAway: await page.turnAway(waiting(page)[0])
            case .remove: return await page.carryOut(.remove(did: blair, name: hers?.title ?? ""))
            case .leave: return await page.carryOut(.leave)
            case .delete: return await page.carryOut(.delete)
            }
            return false
        }
        await at.settle()
        #expect(page.doing != nil || page.answering != nil || page.isConfirming, "it never began")
        if who == "both" { await at.change() } else { await at.social.change(to: alex) }
        _ = at.backend.takeCalls()
        held.open()
        #expect(await !press.value)
        await at.settle()
        #expect(at.said.isEmpty && at.refusals.isEmpty)
        #expect(page.doing == nil && page.answering == nil && !page.isConfirming)
        let after = at.backend.takeCalls()
        #expect(!after.contains { $0.contains("alex act") || $0.contains("alex rpc org.atgrp.requestJoin") })
        // A sign-in that came through too late sets nothing up.
        #expect(act != .setUpAfterSigningIn || !after.contains { $0.contains("createSpace") })
        page.stop()
    }

    /// A look-up on its way for you says nothing to the next account, which
    /// asks for itself.
    @Test func theAccountGoesWhileItIsLookedUp() async throws {
        let at = try await Rig.open()
        let gate = at.backend.hold("resolve", as: me)
        let page = await at.page("walkers.groups.test")
        #expect(page.did == nil && page.isLooking)
        await at.change()
        await at.settle()
        #expect(page.did == walkers && page.title == "Walkers" && !page.isLooking)
        gate.open()
        await at.settle()
        #expect(page.did == walkers && at.backend.takeCalls().contains("alex resolve"))
        page.stop()
    }

    /// A page that went asks nothing more, and one that is back reads again.
    @Test func stopsAndStarts() async throws {
        let at = try await Rig.open()
        let page = await at.page()
        page.stop()
        _ = at.backend.takeCalls()
        page.retry()
        await at.settle()
        #expect(at.backend.takeCalls().isEmpty)
        page.start()
        await at.settle()
        #expect(at.backend.takeCalls().contains { $0.hasSuffix(" read") })
        page.stop()
    }
}
