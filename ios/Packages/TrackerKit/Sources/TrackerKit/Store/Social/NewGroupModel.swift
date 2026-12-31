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
        /// On to the group. `waiting`: whom it didn't add, someone picked while
        /// it was made with them; `name`: the one it couldn't give.
        case open(String, waiting: [PickedPerson], name: String?)
    }

    public private(set) var state = NewGroupState()
    /// Who's in it.
    public let picker: PeoplePickerModel
    @ObservationIgnored private let cx: SocialContext

    /// - Parameter picker: The page's own, where the group is only part of what
    ///   it makes.
    public init(_ cx: SocialContext, picker: PeoplePickerModel? = nil) {
        self.cx = cx
        self.picker = picker ?? PeoplePickerModel(cx, verb: .add)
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
        let result = await cx.spaces.createGroupSteps(name: plan.name, members: plan.members, resume: resume)
        // Who is picked by now, which what it says of them counts.
        peopleChanged()
        return result
    }

    private func went(_ landing: NewGroupState.Landing) async -> Next {
        switch landing {
        case .nothing, .half: return .stay
        case .ready(let uri, let toast):
            cx.toasts.push(toast, .success)
            return .open(uri, waiting: state.late(myDid: myDid), name: nil)
        case .list:
            // It may have been made, and only its answer lost.
            let listed = await cx.spaces.refresh().listed
            state.listed(groups, answered: listed, myDid: myDid)
            return .stay
        }
    }

    private var groups: [(uri: String, mine: Bool)] { cx.spaces.groups.map { ($0.uri, $0.mine) } }

    // MARK: On a page that keeps its form

    /// One press for all of it, where the group is only part of what is made (a
    /// new challenge's): makes it with the people picked, goes on with one that
    /// stopped part way, or looks again where that couldn't be told. The group
    /// once everyone is in it and it has its name; nil when it isn't there yet,
    /// which `failure` and `stopped` say.
    public func press(name: String) async -> String? {
        if state.outcome == .unsure {
            await checkMade()
            return nil
        }
        self.name = name
        peopleChanged()
        let landing: NewGroupState.Landing
        if let (plan, resume) = state.finish(myDid: myDid) {
            landing = state.finished(await make(plan, from: resume))
        } else if case .create(let plan) = state.create(online: online, supported: supported, groups: cx.spaces.groups.map(\.uri), myDid: myDid) {
            landing = state.landed(await make(plan))
        } else {
            return nil
        }
        if case .ready(let uri, _) = landing { return uri }
        _ = await went(landing)
        return nil
    }

    /// The page it would have where it stopped part way, or couldn't be told:
    /// nil while there is nothing to go on with.
    public var stopped: NewGroupState.StatePage? {
        guard state.unfinished != nil || state.outcome == .unsure else { return nil }
        // The page it is part of says when it is offline.
        return switch state.page(SpaceGate(state: .ready), online: true, myDid: myDid) {
        case .half(let words), .unsure(let words): words
        default: nil
        }
    }

    /// How the last press went, in one line; "" for nothing to say.
    public var failure: String {
        stopped.map { $0.status.isEmpty ? $0.title : $0.status } ?? state.why(online: true, supported: supported)
    }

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
