// The people a challenge invites or a group adds:
// `src/screens/groups/PeoplePicker.jsx`
// (docs/ios/port/13-screens-social-you.md §6.8). The component ran against
// this in Node 22 over random typing, answers and picks, with no difference.

import Testing
@testable import TrackerKit

@Suite struct PeoplePickerStateTests {
    static let mira = ActorSummary(did: "did:plc:mira", handle: "mira.test", displayName: "Mira Okafor")
    static let rowan = ActorSummary(did: "did:plc:rowan", handle: "rowan.test")
    static let hidden: Set<String> = ["did:plc:me"]

    /// Typed and answered.
    private func found(_ picker: inout PeoplePickerState, _ people: [ActorSummary]) {
        guard let search = picker.type("m", online: true) else { return }
        picker.answered(search, people)
    }

    @Test func choosingSomeone() {
        var picker = PeoplePickerState(verb: .invite)
        let search = picker.type("mira", online: true)
        #expect(search?.limit == 6 && picker.heard(online: true, hidden: Self.hidden) == "Searching")
        if let search { picker.answered(search, [Self.mira, Self.rowan, ActorSummary(did: "did:plc:me")]) }
        #expect(picker.matches(hidden: Self.hidden) == [Self.mira, Self.rowan])
        #expect(picker.heard(online: true, hidden: Self.hidden) == "2 people found" && picker.status(online: true, hidden: Self.hidden).isEmpty)

        let added = picker.add(PickedPerson(Self.mira))
        #expect(added && picker.text.isEmpty && picker.chosen.map(\.did) == ["did:plc:mira"])
        #expect(picker.heard(online: true, hidden: Self.hidden) == "Mira Okafor added, 1 invited")
        let twice = picker.add(PickedPerson(Self.mira))
        #expect(!twice && picker.said.n == 1)
        // Typing clears what was said, and the chosen aren't offered again.
        found(&picker, [Self.mira, Self.rowan])
        #expect(picker.said.text.isEmpty && picker.matches(hidden: Self.hidden) == [Self.rowan])
        #expect(picker.heard(online: true, hidden: Self.hidden) == "1 person found")
        _ = picker.add(PickedPerson(Self.rowan))
        #expect(picker.said.text == "@rowan.test added, 2 invited" && picker.chosenLabel == "Invited")
    }

    @Test func removingMovesFocus() {
        var picker = PeoplePickerState(verb: .add, chosen: [PickedPerson(Self.mira), PickedPerson(Self.rowan)])
        #expect(picker.chosenLabel == "To add")
        let next = picker.remove(at: 0)
        #expect(next == 0 && picker.said.text == "Mira Okafor removed")
        _ = picker.add(PickedPerson(Self.mira))
        #expect(picker.said.text == "Mira Okafor added, 2 to add")
        let before = picker.remove(at: 1), field = picker.remove(at: 0), none = picker.remove(at: 0)
        #expect(before == 0 && field == nil && none == nil && picker.said.text == "@rowan.test removed")
        #expect(picker.said.n == 4)
    }

    @Test func aFullListTakesNoMore() {
        var picker = PeoplePickerState(verb: .add, chosen: [PickedPerson(Self.mira)], max: 1)
        let added = picker.add(PickedPerson(Self.rowan))
        #expect(picker.isFull && !added && PeoplePickerState.most == 50)
        #expect(!PeoplePickerState(verb: .add).isFull)
    }

    @Test func whatTheSearchSays() throws {
        var picker = PeoplePickerState(verb: .invite)
        let searchAsked = picker.type("zz", online: true)
        let search = try #require(searchAsked)
        #expect(picker.status(online: true, hidden: []).isEmpty)
        picker.answered(search, [])
        #expect(picker.status(online: true, hidden: []) == "Nobody matches that yet." && picker.heard(online: true, hidden: []).isEmpty)
        let againAsked = picker.retry()
        let again = try #require(againAsked)
        picker.answered(again, [], failed: true)
        #expect(picker.searchFailed(online: true) && picker.status(online: true, hidden: []) == "Couldn’t search just now.")

        // Offline nothing is searched; back online it asks again.
        let off = picker.reached(online: false)
        #expect(off == nil && picker.status(online: false, hidden: []) == "Finding people needs a connection."
            && !picker.searchFailed(online: false))
        let back = picker.reached(online: true)
        #expect(back?.query == "zz")
        let typedOff = picker.type("mira", online: false)
        #expect(typedOff == nil && picker.text == "mira")
        #expect(PeoplePickerState.placeholder == "Find people by name or handle" && PeoplePickerState.searchingAgain == "Searching again")
    }
}
