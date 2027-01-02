// New group's steps and its pages: `src/screens/groups/NewGroup.jsx`
// (docs/ios/port/13-screens-social-you.md §6.7).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct NewGroupStateTests {
    static let me = "did:plc:me"
    static let mira = PickedPerson(did: "did:plc:mira", handle: "mira.test", displayName: "Mira Okafor")
    static let rowan = PickedPerson(did: "did:plc:rowan", handle: "rowan.test")
    static let ready = SpaceGate(state: .ready)

    static func named(_ name: String = "Crew", _ people: [PickedPerson] = [mira, rowan]) -> NewGroupState {
        var s = NewGroupState()
        s.edit(name: name)
        s.edit(people: people)
        return s
    }

    static func creating(_ groups: [String] = []) -> NewGroupState {
        var s = named()
        _ = s.create(online: true, supported: true, groups: groups, myDid: me)
        return s
    }

    @Test func theForm() {
        var s = NewGroupState()
        #expect(s.page(Self.ready, online: true, myDid: Self.me) == .form)
        #expect(!s.hasDraft && s.buttonLabel == "Create the circle" && s.preview == nil)
        #expect(s.leaveTitle == "Leave without making it?")
        #expect(s.nameError(online: true, supported: true) == nil, "nothing is wrong until Create")
        let press = s.create(online: true, supported: true, groups: [], myDid: Self.me)
        #expect(press == .fix(focusName: true))
        #expect(s.nameError(online: true, supported: true) == "Give the circle a name.")
        s.edit(name: " Crew ")
        #expect(s.nameError(online: true, supported: true) == nil)
        #expect(s.hasDraft && s.buttonLabel == "Create Crew" && s.leaveTitle == "Leave without making Crew?")
        s.edit(people: [Self.mira])
        #expect(s.preview?.title == "Crew" && s.preview?.line == "Yours · 2 members")
    }

    /// Offline, Create says why instead of running; no field is wrong.
    @Test func offline() {
        var s = Self.named()
        #expect(s.why(online: false, supported: true) == "You’re offline. Making a circle needs a connection.")
        let press = s.create(online: false, supported: true, groups: [], myDid: Self.me)
        #expect(press == .fix(focusName: false) && !s.busy)
        #expect(s.nameError(online: false, supported: true) == nil)
    }

    @Test func made() {
        var s = Self.named(" Crew ", [Self.mira, Self.rowan])
        let press = s.create(online: true, supported: true, groups: [], myDid: Self.me)
        #expect(press == .create(GroupPlan(owner: Self.me, members: ["did:plc:mira", "did:plc:rowan"], name: "Crew")))
        #expect(s.busy)
        let again = s.create(online: true, supported: true, groups: [], myDid: Self.me)
        #expect(again == .ignored, "one group a press")
        // The fields stay open; it says the name that was sent.
        s.edit(name: "Crew two")
        let landing = s.landed(GroupStepsResult(uri: "at://new", failed: nil, pending: [], named: true))
        #expect(landing == .ready(uri: "at://new", toast: "Crew is ready."))
        #expect(!s.busy && !s.hasDraft, "leaving asks nothing")
    }

    /// Another account is signed in now, or spaces went away: nothing is said.
    @Test func stale() {
        var s = Self.creating()
        #expect(s.landed(nil) == .nothing)
        #expect(!s.busy && s.page(Self.ready, online: true, myDid: Self.me) == .form)
    }

    @Test func madeButNotFinished() throws {
        var s = Self.creating()
        let landing = s.landed(GroupStepsResult(uri: "at://new", failed: .members, pending: ["did:plc:rowan"], named: false))
        #expect(landing == .half && !s.busy && !s.hasDraft)
        guard case .half(let page) = s.page(Self.ready, online: true, myDid: Self.me) else { Issue.record("not the half page"); return }
        #expect(page.title == "The circle is made, but not finished")
        #expect(page.line == SpacesView.halfMadeWords(failed: .members, pending: ["did:plc:rowan"], owner: Self.me, picked: 2))
        #expect(page.status == "" && page.action == "Finish it" && page.busyLabel == "Finishing" && page.exitLabel(own: false) == "Close")

        // Open it as it is: the person left and the name it lacks go along.
        let asIs = try #require(s.asIs(myDid: Self.me))
        #expect(asIs.uri == "at://new" && asIs.add == [Self.rowan] && asIs.name == "Crew")

        // Finish it runs the rest from where it stopped.
        let finish = s.finish(myDid: Self.me)
        #expect(finish?.plan.name == "Crew" && finish?.resume.pending == ["did:plc:rowan"] && s.busy)
        #expect(s.finish(myDid: Self.me) == nil)
        let stopped = s.finished(GroupStepsResult(uri: nil, failed: .name, pending: [], named: false))
        #expect(stopped == .half && s.half?.uri == "at://new", "the group is still the one that was made")
        guard case .half(let after) = s.page(Self.ready, online: true, myDid: Self.me) else { Issue.record("not the half page"); return }
        #expect(after.status == "It still didn’t finish. Try again in a moment.")
        guard case .half(let off) = s.page(Self.ready, online: false, myDid: Self.me) else { Issue.record("not the half page"); return }
        #expect(off.status == "You’re offline. Finishing it needs a connection.")
        _ = s.finish(myDid: Self.me)
        #expect(s.finished(GroupStepsResult(uri: "at://new", failed: nil, pending: [], named: true)) == .ready(uri: "at://new", toast: "Crew is ready."))
    }

    /// The fields stay open while it is made: who was picked meanwhile isn't
    /// in it, and is added when it is finished.
    @Test func pickedWhileItWasMade() {
        let ana = PickedPerson(did: "did:plc:ana", handle: "ana.test")
        var s = Self.creating()
        s.edit(people: [Self.mira, Self.rowan, ana])
        _ = s.landed(GroupStepsResult(uri: "at://new", failed: .members, pending: ["did:plc:rowan"], named: false))
        #expect(s.asIs(myDid: Self.me)?.add == [Self.rowan, ana])
        let finish = s.finish(myDid: Self.me)
        #expect(finish?.resume.pending == ["did:plc:rowan", "did:plc:ana"])
        // One taken off isn't.
        _ = s.finished(GroupStepsResult(uri: "at://new", failed: .members, pending: ["did:plc:rowan", "did:plc:ana"], named: false))
        s.edit(people: [ana])
        let last = s.finish(myDid: Self.me)
        #expect(last?.resume.pending == ["did:plc:ana"])

        // Everyone sent is in it, and it stopped at the name: she isn't.
        s = Self.creating()
        s.edit(people: [Self.mira, Self.rowan, ana])
        _ = s.landed(GroupStepsResult(uri: "at://new", failed: .name, pending: [], named: false))
        guard case .half(let page) = s.page(Self.ready, online: true, myDid: Self.me) else { Issue.record("not the half page"); return }
        #expect(page.line == "Adding people stopped part way, so 1 of the 3 people you picked isn’t in it yet, and it has no name yet.")
        #expect(s.asIs(myDid: Self.me)?.add == [ana])
        // Finished with everyone sent, she is still to ask for.
        _ = s.finish(myDid: Self.me)
        let leo = PickedPerson(did: "did:plc:leo", handle: "leo.test")
        s.edit(people: [Self.mira, ana, leo])
        _ = s.finished(GroupStepsResult(uri: "at://new", failed: nil, pending: [], named: true))
        #expect(s.late(myDid: Self.me) == [leo] && s.unfinished == nil)
    }

    /// The space step failed, but its answer may only have been lost: the
    /// spaces are listed again before it says nothing was made.
    @Test func aLostAnswer() {
        let lost = GroupStepsResult(uri: nil, failed: .space, pending: [], named: false)
        var s = Self.creating(["at://old"])
        #expect(s.landed(lost) == .list)
        #expect(s.busy, "still working")
        s.listed([("at://old", true), ("at://new", true)], answered: true, myDid: Self.me)
        // You are added too: making it stopped before anyone was.
        #expect(s.half == NewGroupState.Half(uri: "at://new", failed: .members, pending: [Self.me, "did:plc:mira", "did:plc:rowan"], named: false))
        #expect(s.asIs(myDid: Self.me)?.add == [Self.mira, Self.rowan])

        // Not there: nothing was made, and the draft stays to try again.
        s = Self.creating(["at://old"])
        _ = s.landed(lost)
        s.listed([("at://old", true)], answered: true, myDid: Self.me)
        #expect(s.outcome == .nothing && s.page(Self.ready, online: true, myDid: Self.me) == .form)
        #expect(s.why(online: true, supported: true) == "Nothing was made. Try again.")
        s.edit(name: "Crew 2")
        #expect(s.why(online: true, supported: true) == "")

        // Couldn't list them either: Check again before another try.
        s = Self.creating(["at://old"])
        _ = s.landed(lost)
        s.listed([("at://old", true)], answered: false, myDid: Self.me)
        guard case .unsure(let page) = s.page(Self.ready, online: true, myDid: Self.me) else { Issue.record("not the unsure page"); return }
        #expect(page.title == "Couldn’t tell whether it was made")
        #expect(page.line == "The answer didn’t come back. Check again before trying once more, so you don’t end up with two circles.")
        #expect(page.exitLabel(own: false) == "Cancel the new circle" && page.exitLabel(own: true) == "Cancel the new group or circle" && s.hasDraft)
        let first = s.check(), second = s.check()
        #expect(first && !second)
        s.checked([("at://old", true)], answered: false, myDid: Self.me)
        guard case .unsure(let still) = s.page(Self.ready, online: true, myDid: Self.me) else { Issue.record("not the unsure page"); return }
        #expect(still.status == "Still couldn’t tell. Try again in a moment.")
        _ = s.check()
        s.checked([("at://old", true), ("at://new", true)], answered: true, myDid: Self.me)
        #expect(s.half?.uri == "at://new" && !s.checkedAgain)
    }

    @Test func whereSpacesDoNotWork() {
        var s = NewGroupState()
        func page(_ i: SpaceGateInput, online: Bool = true) -> NewGroupState.Page { s.page(SpacesView.spaceGate(i, online: online), online: online, myDid: Self.me) }
        #expect(page(SpaceGateInput(status: "checking")) == .checking)
        guard case .off(let off) = page(SpaceGateInput(status: "unsupported", reason: "pds")) else { Issue.record("not off"); return }
        #expect(off.title == "Circles aren’t available here" && off.action == "See why" && !off.needsConnection)
        // No answer isn't a no.
        let quiet = SpaceGateInput(status: "unsupported", error: "timeout")
        guard case .noAnswer(let page1) = page(quiet) else { Issue.record("not the no-answer page"); return }
        #expect(page1.title == "Couldn’t check whether circles work here" && page1.line == "The check didn’t get an answer. Check again in a moment." && page1.status == "")
        _ = s.check()
        s.rechecked(answered: false)
        guard case .noAnswer(let page2) = page(quiet) else { Issue.record("not the no-answer page"); return }
        #expect(page2.status == "Still no answer. Try again in a moment.")
        guard case .noAnswer(let page3) = page(quiet, online: false) else { Issue.record("not the no-answer page"); return }
        #expect(page3.line == "You’re offline. Checking needs a connection." && page3.status == "")
        _ = s.check()
        s.rechecked(answered: true)
        #expect(!s.checkedAgain && !s.busy)
    }
}
