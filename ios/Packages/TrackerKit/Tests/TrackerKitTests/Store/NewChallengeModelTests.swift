// 13-screens-social-you.md §8.5: making a challenge, in public and in a group,
// and taking part in it. The steps, the rules and the words are
// `NewChallengeStateTests`'.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", rowan = "did:plc:rowan", ana = "did:plc:ana"
private let crew = StoreVectors.group
private let createSpace = "com.atproto.space.createSpace", putMember = "com.atproto.memberspace.putMembers"
private let down = XRPCError(status: 503, code: nil, message: "down")

@MainActor struct NewChallengeModelTests {
    private var now: Date { JSDate.parse("2026-10-18T19:20:00.000Z", cal: StoreVectors.london)! }

    private func world(spaces: Bool = false) async throws -> (SocialWorld, RepoRecord) {
        let social = try await SocialWorld()
        await social.world.signIn()
        var run = social.world.create(.number, "run", name: "Run")
        run.value.merge(["inputMethod": "value", "unit": "km", "scale": 1, "color": "brick", "visibility": "public"]) { $1 }
        social.store.trackers = [run]
        if spaces { await social.startSpaces() }
        return (social, run)
    }

    /// On its last step: a total of Run's, by that name.
    private func ready(_ model: NewChallengeModel, _ run: RepoRecord, name: String = "Autumn km") {
        model.start()
        model.edit(.source(.tracker))
        model.edit(.tracker(run.uri))
        #expect(model.submit(now: now) == .next(.rules))
        model.edit(.win("most"))
        model.edit(.name(name))
        #expect(model.submit(now: now) == .next(.who))
    }

    private func said(_ social: SocialWorld) -> [String] { social.cx.toasts.toasts.map(\.message) }
    private func called(_ social: SocialWorld, _ nsid: String) -> [String] {
        social.repo.calls.filter { $0.nsid == nsid }.map { $0.people.first ?? "" }
    }

    @Test func aPublicOneCountingYourTracker() async throws {
        let (social, run) = try await world()
        let model = NewChallengeModel(social.cx, invitees: [PersonRef(did: mira, handle: "mira.test", name: "Mira Okafor")])
        #expect(model.picker.state.chosen.map(\.did) == [mira] && model.picker.state.verb == .invite && !model.hasGroups)
        ready(model, run)
        #expect(model.preview?.title == "Autumn km" && model.who.takePart == "Take part, counting Run")
        #expect(model.submit(now: now) == .create && model.state.busy)
        await model.create()
        let made = try #require(model.state.made)
        #expect(!model.state.busy && model.state.end?.main == "Write the invite post" && social.store.challenges.map(\.uri) == [made.uri])
        #expect(made.value["allowlist"]?.arrayValue?.compactMap(\.stringValue).sorted() == [me, mira].sorted())
        let mine = try #require(social.store.participation(forChallenge: made.uri))
        #expect(mine.value["tracker"] == .string(run.uri) && mine.value["joinedVia"] == "bind" && mine.value["displayName"] == "Sam Reed")
        #expect(social.store.trackers.count == 1 && said(social).isEmpty)
        model.stop()
    }

    /// The picked one says what it doesn't pass on, and only that one.
    @Test func oneThatFillsItselfInSaysSo() async throws {
        let (social, run) = try await world()
        let model = NewChallengeModel(social.cx)
        model.start()
        model.edit(.source(.tracker))
        let books = SocialBench.with(run, ["unit": "books", "connection": .object(Library.info(.books).connection)])
        #expect(model.words(for: books) == "Kept in Bookhive")
        model.edit(.tracker(run.uri))
        #expect(model.words(for: books) == "Kept in Bookhive. Anyone who joins with a new tracker logs it by hand.")
        #expect(model.words(for: run) == "An amount · km")
        model.stop()
    }

    @Test func somethingNewGetsATrackerInItsColour() async throws {
        let (social, _) = try await world()
        let model = NewChallengeModel(social.cx)
        model.edit(.source(.scratch))
        model.edit(.kind("count"))
        _ = model.submit(now: now)
        model.edit(.win("most"))
        model.edit(.name("Press-ups"))
        _ = model.submit(now: now)
        #expect(model.submit(now: now) == .create)
        await model.create()
        let made = try #require(model.state.made)
        let mine = try #require(social.store.participation(forChallenge: made.uri)), copy = try #require(social.store.trackers.first)
        #expect(mine.value["joinedVia"] == "clone" && mine.value["tracker"] == .string(copy.uri) && copy.value["name"] == "Press-ups")
        #expect(copy.value["color"] == .string(Groups.challengeColor(made)))

        // Not taking part makes nothing beside it.
        let other = NewChallengeModel(social.cx)
        other.edit(.source(.scratch))
        other.edit(.kind("count"))
        _ = other.submit(now: now)
        other.edit(.win("most"))
        other.edit(.name("Sit-ups"))
        other.edit(.takePart(false))
        _ = other.submit(now: now)
        _ = other.submit(now: now)
        await other.create()
        #expect(other.state.made != nil && social.store.participations.count == 1 && social.store.trackers.count == 2)
    }

    @Test func inANewGroup() async throws {
        let (social, run) = try await world(spaces: true)
        let model = NewChallengeModel(social.cx)
        #expect(model.hasGroups)
        ready(model, run)
        model.edit(.where(.group))
        #expect(model.picker.state.verb == .add && model.who.pickerLabel == "Add people")
        #expect(model.submit(now: now) == .fix(.group) && model.error(.group, now: now) == "Name the new circle, or pick one.")
        #expect(model.footLine(now: now) == "Name the new circle, or pick one." && model.error(.name, now: now) == nil)
        #expect(!model.goesBack(now: now))
        model.edit(.groupName(" Night runs "))
        // A name cleared since is on the step before.
        model.edit(.name(""))
        #expect(model.goesBack(now: now))
        model.edit(.name("Autumn km"))
        model.picker.hold([PickedPerson(did: mira), PickedPerson(did: rowan)])
        #expect(model.submit(now: now) == .create)

        // A group that can't be made makes nothing else.
        social.repo.fail(createSpace, with: down)
        await model.create()
        #expect(model.state.made == nil && !model.state.busy && social.store.challenges.isEmpty && said(social).isEmpty)
        #expect(model.footLine(now: now) == "Nothing was made. Try again." && model.stoppedGroup == nil)
        #expect(model.submit(now: now) == .create)
        await model.create()
        let made = try #require(model.state.made), space = try #require(made.spaceURI)
        #expect(social.cx.spaces.groups.map(\.uri).contains(space) && social.cx.spaces.labelsBySpace[space] == "Night runs")
        #expect(called(social, putMember).suffix(2) == [mira, rowan] && made.value["allowlist"] == nil)
        // Run is public, so what counts in the group is a new one kept there.
        let mine = try #require(social.store.participation(forChallenge: made.uri))
        #expect(mine.value["joinedVia"] == "clone" && SpaceURI.spaceOf(mine.value["tracker"]?.stringValue) == space)
        #expect(model.state.end?.shares == false)
        model.stop()
    }

    /// On its last step, for a new group with these people in it.
    private func readyInANewGroup(_ social: SocialWorld, _ run: RepoRecord, _ people: [String] = [mira, rowan]) -> NewChallengeModel {
        let model = NewChallengeModel(social.cx)
        ready(model, run)
        model.edit(.where(.group))
        model.edit(.groupName("Night runs"))
        model.picker.hold(people.map { PickedPerson(did: $0) })
        return model
    }

    private func press(_ model: NewChallengeModel) async {
        #expect(model.submit(now: now) == .create)
        await model.create()
        #expect(!model.state.busy)
    }

    /// The group is there once its space is: it is said to be, with who isn't
    /// in it yet, and the next press goes on with that one.
    @Test func someoneWhoCannotBeAdded() async throws {
        let (social, run) = try await world(spaces: true), model = readyInANewGroup(social, run)
        social.repo.fail("\(putMember):\(rowan)", with: down, down)
        await press(model)
        let group = try #require(social.cx.spaces.groups.first?.uri)
        #expect(model.state.made == nil && social.store.challenges.isEmpty && said(social).isEmpty)
        #expect(model.footLine(now: now) == "The circle is made, but not finished" && model.buttonLabel == "Create Autumn km")
        let line = "Adding people stopped part way, so 1 of the 2 people you picked isn’t in it yet, and it has no name yet."
        #expect(model.stoppedGroup?.line == line && model.footHeard(now: now) == "The circle is made, but not finished. \(line)")
        // Who is picked now is who isn't in it, and she isn't offered again.
        #expect(model.picker.state.chosen.map(\.did) == [rowan] && model.draft.invitees.map(\.did) == [rowan])
        #expect(model.picker.exclude == [me, mira])

        await press(model)
        #expect(model.state.made == nil && social.store.challenges.isEmpty && called(social, putMember) == [me, mira, rowan, rowan])
        #expect(model.footLine(now: now) == "It still didn’t finish. Try again in a moment." && model.stoppedGroup?.line == line)
        // What the form itself is missing is said before it.
        model.edit(.name(""))
        #expect(model.submit(now: now) == .back(to: .rules, .name) && model.footHeard(now: now) == model.footLine(now: now))
        #expect(model.stoppedGroup == nil)
        model.edit(.name("Autumn km"))
        #expect(model.submit(now: now) == .next(.who) && model.stoppedGroup?.line == line)

        // Left out, the rest goes ahead without them, in the same group.
        model.picker.remove(rowan)
        await press(model)
        #expect(model.state.made?.spaceURI == group && social.store.challenges.count == 1)
        #expect(model.footLine(now: now).isEmpty && model.stoppedGroup == nil)
        #expect(called(social, createSpace).count == 1 && social.cx.spaces.groups.map(\.uri) == [group])
        #expect(social.cx.spaces.labelsBySpace[group] == "Night runs" && called(social, putMember).count == 4)
        model.stop()
    }

    /// Someone else can be picked in the meantime, and the group is the same
    /// one where Which group has it by then.
    @Test func goingOnWithTheOneThatWasMade() async throws {
        let (social, run) = try await world(spaces: true), model = readyInANewGroup(social, run)
        social.repo.fail("\(putMember):\(rowan)", with: down)
        await press(model)
        let group = try #require(model.groups.first?.value)
        model.edit(.group(group))
        #expect(model.picker.state.chosen.map(\.did) == [rowan] && model.stoppedGroup != nil)
        model.picker.hold(model.picker.state.chosen + [PickedPerson(did: ana)])
        await press(model)
        #expect(model.state.made?.spaceURI == group && called(social, putMember) == [me, mira, rowan, rowan, ana])
        #expect(social.cx.spaces.labelsBySpace[group] == "Night runs" && called(social, createSpace).count == 1)
        model.stop()
    }

    /// Only its name is missing: it takes the one the field has by then.
    @Test func aGroupWhoseNameDidNotSave() async throws {
        let (social, run) = try await world(spaces: true), model = readyInANewGroup(social, run)
        social.repo.fail("com.atproto.space.putRecord", with: down)
        await press(model)
        let group = try #require(social.cx.spaces.groups.first?.uri)
        #expect(model.state.made == nil && social.store.challenges.isEmpty && said(social).isEmpty)
        #expect(model.footLine(now: now) == "The circle is made, but not finished")
        #expect(model.stoppedGroup?.line
            == "Everyone you picked is in it, but its name didn’t save, so it shows as “A circle” for now.")
        model.edit(.groupName("Dawn runs"))
        await press(model)
        #expect(model.state.made?.spaceURI == group && social.cx.spaces.labelsBySpace[group] == "Dawn runs")
        #expect(called(social, createSpace).count == 1 && called(social, putMember) == [me, mira, rowan])
        model.stop()
    }

    /// The space's answer was lost and the list didn't come either: it looks
    /// again before another could be made.
    @Test func aGroupThatMayBeThere() async throws {
        let (social, run) = try await world(spaces: true), model = readyInANewGroup(social, run)
        social.repo.fail(createSpace, with: down)
        social.repo.fail("com.atproto.space.listSpaces:\(SpaceType.group.nsid)", with: down, down)
        await press(model)
        // An edit doesn't take it away.
        model.edit(.groupName("Dawn runs"))
        #expect(model.footLine(now: now) == "Couldn’t tell whether it was made" && model.buttonLabel == "Check again")
        #expect(model.busyLabel == "Checking")
        #expect(model.stoppedGroup?.line
            == "The answer didn’t come back. Check again before trying once more, so you don’t end up with two circles.")
        await press(model)
        #expect(model.footLine(now: now) == "Still couldn’t tell. Try again in a moment." && called(social, createSpace).count == 1)

        social.repo.has(space: crew, members: [me])
        await press(model)
        #expect(model.state.made == nil && model.buttonLabel == "Create Autumn km" && model.busyLabel == "Creating")
        #expect(model.stoppedGroup?.line
            == "Adding people stopped part way, so the 2 people you picked aren’t in it yet, and it has no name yet.")
        await press(model)
        #expect(model.state.made?.spaceURI == crew && called(social, createSpace).count == 1)
        #expect(social.cx.spaces.labelsBySpace[crew] == "Dawn runs" && called(social, putMember).suffix(2) == [mira, rowan])
        model.stop()
    }

    /// The fields stay open while the group is made: who is picked by then is
    /// in it, too, and who was taken off since isn't asked for.
    @Test func pickedWhileTheGroupIsMade() async throws {
        let (social, run) = try await world(spaces: true), model = readyInANewGroup(social, run, [mira])
        let gate = social.repo.hold("com.atproto.space.putRecord")
        #expect(model.submit(now: now) == .create)
        let making = Task { await model.create() }
        await social.until { gate.isWaiting }
        model.picker.hold([PickedPerson(did: mira), PickedPerson(did: ana)])
        gate.open()
        await making.value
        #expect(model.state.made?.spaceURI != nil && called(social, putMember) == [me, mira, ana])
        #expect(model.draft.invitees.map(\.did) == [mira, ana] && said(social).isEmpty)
        model.stop()
    }

    /// So in a group of yours, while the first of them is on their way.
    @Test func pickedWhileOthersAreAdded() async throws {
        let social = try await SocialWorld.inGroups([SocialWorld.Net.row(crew, me, .folder, "self", ["name": "Crew", "members": []])])
        var run = social.world.create(.number, "run", name: "Run")
        run.value.merge(["inputMethod": "value", "unit": "km", "scale": 1]) { $1 }
        social.store.trackers = [run]
        let model = NewChallengeModel(social.cx, group: crew)
        ready(model, run)
        model.picker.hold([PickedPerson(did: rowan), PickedPerson(did: mira)])
        #expect(model.submit(now: now) == .create)
        let gate = social.repo.hold(putMember)
        let making = Task { await model.create() }
        await social.until { gate.isWaiting }
        model.picker.hold([PickedPerson(did: rowan), PickedPerson(did: ana)])
        social.repo.fail("\(putMember):\(ana)", with: down)
        gate.open()
        await making.value
        #expect(called(social, putMember) == [rowan, ana] && model.state.made?.spaceURI == crew)
        #expect(said(social).count == 1)
        model.stop()
    }

    /// Anywhere but in that group, who is in it already is still picked.
    @Test func thePicksComeBackForAnotherPlace() async throws {
        let (social, run) = try await world(spaces: true), model = readyInANewGroup(social, run)
        social.repo.fail("\(putMember):\(rowan)", with: down)
        await press(model)
        #expect(model.picker.state.chosen.map(\.did) == [rowan])
        model.edit(.where(.public))
        #expect(model.picker.state.chosen.map(\.did) == [mira, rowan] && model.picker.exclude.isEmpty)
        #expect(model.footLine(now: now).isEmpty && model.stoppedGroup == nil)
        // And leave again as it goes back in.
        model.edit(.where(.group))
        #expect(model.picker.state.chosen.map(\.did) == [rowan] && model.stoppedGroup != nil)
        model.edit(.where(.public))
        await press(model)
        let made = try #require(model.state.made), invited = made.value["allowlist"]?.arrayValue?.compactMap(\.stringValue)
        #expect(made.spaceURI == nil && invited?.sorted() == [me, mira, rowan].sorted())
        model.stop()
    }

    @Test func inAGroupOfYoursAndOffline() async throws {
        let social = try await SocialWorld.inGroups([SocialWorld.Net.row(crew, me, .folder, "self", ["name": "Crew", "members": []])])
        var run = social.world.create(.number, "run", name: "Run")
        run.value.merge(["inputMethod": "value", "unit": "km", "scale": 1]) { $1 }
        social.store.trackers = [run]
        let model = NewChallengeModel(social.cx, group: crew)
        #expect(model.draft.where == .group && model.draft.group == crew && model.picker.state.verb == .add)
        ready(model, run)
        await social.until { model.groups.contains { $0.label == "Crew" } }
        #expect(model.submit(now: now) == .create)
        await social.set(online: false)
        await model.create()
        #expect(model.state.made == nil && !model.state.busy && said(social).last == NewChallengeState.offlineToast(isNew: false))
        await social.set(online: true)
        model.picker.hold([PickedPerson(did: rowan)])
        #expect(model.submit(now: now) == .create)
        await model.create()
        #expect(model.state.made?.spaceURI == crew && called(social, putMember) == [rowan])
        model.stop()
    }

    /// Another account is in while the first person is still on their way: the
    /// rest aren't asked for in its name, and it gets no challenge.
    @Test func whoIsLeftIsNotAddedAsSomeoneElse() async throws {
        let social = try await SocialWorld.inGroups([SocialWorld.Net.row(crew, me, .folder, "self", ["name": "Crew", "members": []])])
        var run = social.world.create(.number, "run", name: "Run")
        run.value.merge(["inputMethod": "value", "unit": "km", "scale": 1]) { $1 }
        social.store.trackers = [run]
        let model = NewChallengeModel(social.cx, group: crew)
        ready(model, run)
        model.picker.hold([PickedPerson(did: rowan), PickedPerson(did: mira)])
        #expect(model.submit(now: now) == .create)
        let gate = social.repo.hold(putMember)
        let making = Task { await model.create() }
        await social.until { gate.isWaiting }
        await social.change(to: "did:plc:other")
        await social.world.spaces.initialize(did: "did:plc:other")
        gate.open()
        await making.value
        #expect(called(social, putMember) == [rowan] && social.store.challenges.isEmpty && said(social).isEmpty)
        model.stop()
    }

    // MARK: In an Atmosphere Group

    /// Alex's, who has Run, and is in the Crew, which has a tracker space, and
    /// the Choir, where nobody has set tracking up. The Hall let them in, and
    /// waits for a yes.
    private func amongGroups() async throws -> (AtGroupSheetRig, RepoRecord, NewChallengeModel) {
        let backend = AtGroupDeed.world()
        backend.add("did:plc:choir", "choir.groups.test", "The Choir", .open, members: [GroupBackend.alex: ["member"]])
        let sheet = try await AtGroupSheetRig.tracking(backend), social = sheet.social
        await social.startSpaces()
        var run = social.world.create(.number, "run", name: "Run")
        run.value.merge(["inputMethod": "value", "unit": "km", "scale": 1, "visibility": "public"]) { $1 }
        social.store.trackers = [run]
        let model = NewChallengeModel(sheet.cx, invitees: [PersonRef(did: mira, handle: "mira.test", name: "Mira Okafor")])
        ready(model, run)
        return (sheet, run, model)
    }

    /// Which group has it; nobody is added, and it says why where the picker
    /// would be.
    @Test func inAnAtmosphereGroup() async throws {
        let (sheet, _, model) = try await amongGroups(), social = sheet.social, space = try #require(sheet.crew?.trackerSpace)
        #expect(model.groups.map(\.value) == [space] && model.groups.map(\.label) == ["The Crew"])
        #expect(model.who.everyone == nil)
        model.edit(.where(.group))
        #expect(model.who.everyone == nil && model.picker.state.chosen.map(\.did) == [mira], "a new group takes people")
        model.edit(.group(space))
        #expect(model.who.everyone == "Everyone in the group can open it and join.")
        #expect(model.submit(now: now) == .create)
        await model.create()
        let made = try #require(model.state.made)
        #expect(made.spaceURI == space && made.value["allowlist"] == nil && model.state.end?.shares == false)
        #expect(called(social, putMember).isEmpty && called(social, createSpace).isEmpty && said(social).isEmpty && sheet.refusals.isEmpty)
        // What counts in it is kept there, too.
        let mine = try #require(social.store.participation(forChallenge: made.uri))
        #expect(SpaceURI.spaceOf(mine.value["tracker"]?.stringValue) == space)
        model.stop()
    }

    /// Whoever was picked is still picked for anywhere else.
    @Test func thePicksWaitForAnotherPlace() async throws {
        let (sheet, _, model) = try await amongGroups(), space = try #require(sheet.crew?.trackerSpace)
        model.edit(.where(.group))
        model.edit(.group(space))
        model.edit(.where(.public))
        #expect(model.who.everyone == nil && model.picker.state.chosen.map(\.did) == [mira] && model.picker.state.verb == .invite)
        #expect(model.submit(now: now) == .create)
        await model.create()
        #expect(model.state.made?.value["allowlist"]?.arrayValue?.compactMap(\.stringValue).contains(mira) == true)
        model.stop()
    }

    /// Its page opened it: it runs there.
    @Test func openedFromItsPageAndOffline() async throws {
        let (sheet, run, other) = try await amongGroups(), space = try #require(sheet.crew?.trackerSpace)
        other.stop()
        let model = NewChallengeModel(sheet.cx, group: space)
        ready(model, run)
        #expect(model.draft.where == .group && model.draft.group == space && model.who.everyone != nil)
        await sheet.social.set(online: false)
        #expect(model.submit(now: now) == .create)
        await model.create()
        #expect(model.state.made == nil && !model.state.busy && said(sheet.social) == [NewChallengeState.offlineToast(isNew: false)])
        await sheet.social.set(online: true)
        #expect(model.submit(now: now) == .create)
        await model.create()
        #expect(model.state.made?.spaceURI == space)
        model.stop()
    }

    /// A group whose spaces couldn't be read isn't said to have none, and is
    /// asked again once there is a connection.
    @Test func aGroupThatCouldNotBeRead() async throws {
        let (sheet, _, model) = try await amongGroups()
        model.stop()
        sheet.set { entry in
            entry.roster = nil
            entry.rosterState = .error
            entry.trackerSpace = nil
        }
        await sheet.social.set(online: false)
        model.start()
        await sheet.settle()
        #expect(model.groups.isEmpty)
        await sheet.social.set(online: true)
        await sheet.rig.settle { !model.groups.isEmpty }
        #expect(model.groups.map(\.label) == ["The Crew"])
        model.stop()
    }
}
