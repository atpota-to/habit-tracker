// 13-screens-social-you.md §8.5: making a challenge, in public and in a group,
// and taking part in it. The steps, the rules and the words are
// `NewChallengeStateTests`'.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", rowan = "did:plc:rowan"
private let crew = StoreVectors.group
private let createSpace = "com.atproto.simplespace.createSpace", putMember = "com.atproto.simplespace.putMember"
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
        social.repo.calls.filter { $0.nsid == nsid }.map { $0.input["did"]?.stringValue ?? "" }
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
        #expect(model.submit(now: now) == .fix(.group) && model.error(.group, now: now) == "Name the new group, or pick one.")
        #expect(model.footLine(now: now) == "Name the new group, or pick one." && model.error(.name, now: now) == nil)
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
        #expect(model.state.made == nil && !model.state.busy && social.store.challenges.isEmpty && said(social) == ["Couldn’t create the group space."])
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
        let words = "The group is made, but not finished. Adding people stopped part way, so 1 of the 2 people you picked isn’t in it yet, and it has no name yet."
        #expect(model.footLine(now: now) == words)
        // Who is picked now is who isn't in it.
        #expect(model.picker.state.chosen.map(\.did) == [rowan] && model.draft.invitees.map(\.did) == [rowan])

        await press(model)
        #expect(model.state.made == nil && social.store.challenges.isEmpty && called(social, putMember) == [me, mira, rowan, rowan])
        #expect(model.footLine(now: now) == "The group is made, but not finished. Adding people stopped part way, so the person you picked isn’t in it yet, and it has no name yet. It still didn’t finish. Try again in a moment.")

        // Left out, the rest goes ahead without them, in the same group.
        model.picker.remove(rowan)
        await press(model)
        #expect(model.state.made?.spaceURI == group && social.store.challenges.count == 1 && model.footLine(now: now).isEmpty)
        #expect(called(social, createSpace).count == 1 && social.cx.spaces.groups.map(\.uri) == [group])
        #expect(social.cx.spaces.labelsBySpace[group] == "Night runs")
        #expect(Set(await social.cx.spaces.loadMembers(group).map(\.did)) == [me, mira])
        model.stop()
    }

    /// Only its name is missing: it takes the one the field has by then.
    @Test func aGroupWhoseNameDidNotSave() async throws {
        let (social, run) = try await world(spaces: true), model = readyInANewGroup(social, run)
        social.repo.fail("com.atproto.space.putRecord", with: down)
        await press(model)
        let group = try #require(social.cx.spaces.groups.first?.uri)
        #expect(model.state.made == nil && social.store.challenges.isEmpty && said(social).isEmpty)
        #expect(model.footLine(now: now) == "The group is made, but not finished. Everyone you picked is in it, but its name didn’t save, so it shows as “A private group” for now.")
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
        social.repo.fail("com.atproto.space.listSpaces", with: down)
        await press(model)
        #expect(model.footLine(now: now) == "Couldn’t tell whether it was made. The answer didn’t come back. Check again before trying once more, so you don’t end up with two groups.")
        // The words of its page, which the edit of a field doesn't take away.
        model.edit(.groupName("Dawn runs"))
        social.repo.has(space: crew, members: [me])
        await press(model)
        #expect(model.state.made == nil && model.footLine(now: now).hasPrefix("The group is made, but not finished. Adding people stopped part way, so the 2 people"))
        await press(model)
        #expect(model.state.made?.spaceURI == crew && called(social, createSpace).count == 1)
        #expect(social.cx.spaces.labelsBySpace[crew] == "Dawn runs" && called(social, putMember).suffix(2) == [mira, rowan])
        model.stop()
    }

    /// Anywhere but in that group, who is in it already is still picked.
    @Test func thePicksComeBackForAnotherPlace() async throws {
        let (social, run) = try await world(spaces: true), model = readyInANewGroup(social, run)
        social.repo.fail("\(putMember):\(rowan)", with: down)
        await press(model)
        #expect(model.picker.state.chosen.map(\.did) == [rowan])
        model.edit(.where(.public))
        #expect(model.picker.state.chosen.map(\.did) == [mira, rowan] && model.footLine(now: now).isEmpty)
        await press(model)
        #expect(model.state.made?.spaceURI == nil)
        #expect(model.state.made?.value["allowlist"]?.arrayValue?.compactMap(\.stringValue).sorted() == [me, mira, rowan].sorted())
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
        #expect(model.state.made == nil && !model.state.busy && said(social).last == NewChallengeState.offlineToast)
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
}
