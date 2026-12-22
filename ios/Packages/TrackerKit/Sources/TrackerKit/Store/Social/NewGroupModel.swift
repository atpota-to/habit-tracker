// Making a private group (docs/ios/port/13-screens-social-you.md §6.7;
// `src/screens/groups/NewGroup.jsx`): `NewGroupState` says what each press does
// and what each answer means; this runs the writes, which are the space's own
// and made at once, and tells the page where to go.
//
//     let next = await model.create()
//     if case .open(let uri, let waiting, let name) = next { … }

import Observation

@MainActor @Observable public final class NewGroupModel {
    /// What the page does after a press.
    public enum Next: Sendable, Hashable {
        case stay
        /// The name is what it lacks: focus goes to it.
        case name
        /// On to the group. `waiting`: whom it didn't add; `name`: the one it
        /// couldn't give.
        case open(String, waiting: [PickedPerson], name: String?)
    }

    public private(set) var state = NewGroupState()
    /// Who's in it.
    public let picker: PeoplePickerModel
    @ObservationIgnored private let cx: SocialContext

    public init(_ cx: SocialContext) {
        self.cx = cx
        picker = PeoplePickerModel(cx, verb: .add)
    }

    // MARK: What it shows

    private var online: Bool { cx.sync.online }
    private var supported: Bool { cx.spaces.supported }
    private var myDid: String? { cx.store.did }

    public var page: NewGroupState.Page {
        state.page(SpacesView.spaceGate(cx.spaces.gateInput, online: online), online: online, myDid: myDid)
    }
    public var nameError: String? { state.nameError(online: online, supported: supported) }
    /// The line over Create, "" for none.
    public var why: String { state.why(online: online, supported: supported) }

    public var name: String {
        get { state.name }
        set { if newValue != state.name { state.edit(name: newValue) } }
    }

    /// The people picked are the draft's.
    public func peopleChanged() {
        if picker.state.chosen != state.people { state.edit(people: picker.state.chosen) }
    }

    // MARK: Making it

    public func create() async -> Next {
        peopleChanged()
        switch state.create(online: online, supported: supported, groups: cx.spaces.groups.map(\.uri), myDid: myDid) {
        case .ignored: return .stay
        case .fix(let focusName): return focusName ? .name : .stay
        case .create(let plan): return await went(state.landed(await make(plan)))
        }
    }

    /// Finish it: what is left of one that stopped part way.
    public func finish() async -> Next {
        guard let (plan, resume) = state.finish(myDid: myDid) else { return .stay }
        return await went(state.finished(await make(plan, from: resume)))
    }

    private func make(_ plan: GroupPlan, from resume: GroupStepsResult? = nil) async -> GroupStepsResult? {
        await cx.spaces.createGroupSteps(name: plan.name, members: plan.members, resume: resume)
    }

    private func went(_ landing: NewGroupState.Landing) async -> Next {
        switch landing {
        case .nothing, .half: return .stay
        case .ready(let uri, let toast):
            cx.toasts.push(toast, .success)
            return .open(uri, waiting: [], name: nil)
        case .list:
            // It may have been made, and only its answer lost.
            let listed = await cx.spaces.refresh().listed
            state.listed(groups, answered: listed, myDid: myDid)
            return .stay
        }
    }

    private var groups: [(uri: String, mine: Bool)] { cx.spaces.groups.map { ($0.uri, $0.mine) } }

    // MARK: Looking again

    /// Whether it was made, where that couldn't be told.
    public func checkMade() async {
        guard state.check() else { return }
        let listed = await cx.spaces.refresh().listed
        state.checked(groups, answered: listed, myDid: myDid)
    }

    /// Whether spaces work here at all, where the check had no answer.
    public func checkSupport() async {
        guard state.check() else { return }
        state.rechecked(answered: await cx.spaces.refresh(force: true).answered)
    }

    /// Open it as it is: who isn't in it yet waits in its Add people, and the
    /// name it didn't get is there to give.
    public func openAsIs() -> Next {
        state.asIs(myDid: myDid).map { .open($0.uri, waiting: $0.add, name: $0.name) } ?? .stay
    }
}
