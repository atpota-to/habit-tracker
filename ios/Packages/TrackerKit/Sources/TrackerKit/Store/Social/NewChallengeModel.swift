// Start something together (docs/ios/port/13-screens-social-you.md §8;
// `src/screens/groups/NewChallenge.jsx`): it holds the draft and the people
// picked, and makes the challenge. A circle is made over the network
// first, as New group makes one (`NewGroupModel`): where that stops part way the
// next press goes on with the same group, and the challenge waits until everyone
// still picked is in it. In an Atmosphere Group it goes into the tracker space
// the group has, which every member can open, so nobody is added. The challenge
// and your part in it go through the store. The steps, the rules and the words
// are `NewChallengeState`'s.
//
//     let model = NewChallengeModel(cx, group: hint?.group, invitees: hint?.invitees ?? [])
//     if model.submit(now: now) == .create { await model.create() }

import Foundation
import Observation

@MainActor @Observable public final class NewChallengeModel {
    public private(set) var state: NewChallengeState
    /// Who it's for.
    public let picker: PeoplePickerModel
    /// The circle it goes into, where that is a new one.
    private let newGroup: NewGroupModel
    /// Who is in that group already: no longer picked for it, and picked again
    /// for anywhere else.
    @ObservationIgnored private var added: [PickedPerson] = []
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()

    /// - Parameters:
    ///   - group: A group's page opened it, so it runs there.
    ///   - invitees: Whom a profile sent along.
    public init(_ cx: SocialContext, group: String? = nil, invitees: [PersonRef] = []) {
        self.cx = cx
        let state = NewChallengeState(invitees: invitees, group: group, myDid: cx.store.did, now: cx.clock.now(), cal: cx.clock.cal)
        self.state = state
        picker = PeoplePickerModel(cx, verb: state.draft.where == .group ? .add : .invite, chosen: state.people)
        newGroup = NewGroupModel(cx, picker: picker)
    }

    /// Your groups' names, which Which group shows.
    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [spaces = cx.spaces] in
            spaces.groups.filter { $0.mine && spaces.labelsBySpace[$0.uri] == nil }.map(\.uri)
        }) { [spaces = cx.spaces] unnamed in
            for uri in unnamed { Task { await spaces.loadLabel(uri) } }
        }
        // Which of your Atmosphere Groups can be tracked in is on their rosters.
        watch.follow({ [sync = cx.sync] in sync.online }) { [groups = cx.groups] online in
            guard online else { return }
            for did in groups.mine where groups.groups[did]?.rosterState == .error { Task { await groups.loadOwnRoster(did) } }
        }
        watch.follow({ [picker] in picker.state.chosen }) { [weak self] _ in self?.takePeople() }
    }

    public func stop() { watch.stop() }

    /// The people picked are the draft's.
    private func takePeople() {
        if picker.state.chosen != state.people { state.edit(.invitees(picker.state.chosen)) }
    }

    /// Who is in the group made here already isn't asked for in it again.
    private func sortPeople() {
        let inside = isInNewGroup && newGroup.state.unfinished != nil ? newGroup.state.inside : []
        let people = added + picker.state.chosen.filter { person in !added.contains { $0.did == person.did } }
        added = people.filter { inside.contains($0.did) }
        picker.exclude = inside
        picker.hold(people.filter { !inside.contains($0.did) })
        takePeople()
    }

    /// It goes into a group made here: a new one, or the one that stopped part
    /// way, which Which group lists by then.
    private var isInNewGroup: Bool {
        draft.where == .group && (draft.group == nil || draft.group == newGroup.state.unfinished?.uri)
    }

    // MARK: What it shows

    private var viewer: UnitsViewer { cx.store.unitsViewer }
    private var trackers: [TrackerRef] { cx.store.trackers }
    private var cal: JSCalendar { cx.clock.cal }
    private var locale: Locale { cx.clock.locale }
    private var words: DateWords { DateWords(locale: locale, cal: cal) }

    public var draft: ChallengeDraft { state.draft }
    /// Your trackers it can be built from.
    public var sources: [TrackerRef] { Groups.sourceTrackers(trackers) }
    /// What one of them is, and on the picked one what it doesn't pass on.
    public func words(for source: TrackerRef) -> String? {
        let words = NewChallengeState.sourceWords(source, viewer: viewer), note = Groups.sourceNote(source)
        guard source.uri == draft.trackerUri, !note.isEmpty else { return words }
        return [words, note].compactMap(\.self).joined(separator: ". ")
    }

    /// What it counts, as everyone's tracker will be set up.
    public var metric: DraftMetric? { Groups.metricOf(draft, trackers: trackers) }
    public var wins: [WinOption] { Groups.winOptions(metric, viewer: viewer) }
    public var target: (label: String, unit: String) { NewChallengeState.targetField(metric, viewer: viewer) }

    /// Circles work here, so there is a choice of where it runs.
    public var hasGroups: Bool { cx.spaces.supported }
    /// One of them is an Atmosphere Group, so the choice names both kinds.
    public var hasAtGroups: Bool { atGroups.contains { $0.trackerSpace != nil } }
    /// Yours, for Which one: the circles you made, then the
    /// Atmosphere Groups you're in that have a tracker space.
    public var groups: [Groups.GroupChoice] {
        let spaces = cx.spaces
        let made = spaces.groups.filter(\.mine).map { (uri: $0.uri, name: spaces.labelsBySpace[$0.uri] ?? nil, skey: Optional($0.skey)) }
        let joined = atGroups.compactMap { entry in
            entry.trackerSpace.map { (uri: $0, name: Optional(AtGroups.name(entry.profile, handle: entry.handle)), skey: SpaceURI.parse($0)?.skey) }
        }
        return Groups.groupChoices(made + joined, words: words)
    }

    private var atGroups: [AtGroupEntry] { cx.groups.mine.compactMap { cx.groups.groups[$0] } }

    public var who: NewChallengeState.Who {
        state.who(trackers: trackers, inAtGroup: cx.groups.group(ofSpace: draft.group) != nil, room: cx.store.room)
    }
    public var steps: [NewChallengeState.StepRow] { state.steps(trackers: trackers, words: words, cal: cal, viewer: viewer) }
    public var preview: NewChallengeState.Preview? { state.preview(trackers: trackers, words: words, cal: cal, viewer: viewer) }

    /// The words under a field once the button was pressed with it wrong.
    public func error(_ field: DraftField, now: Date) -> String? {
        guard state.tried, let problem = state.problem(trackers: trackers, now: now, cal: cal, viewer: viewer, locale: locale), problem.field == field else { return nil }
        return problem.message
    }

    /// Where making its circle stopped, in New group's words: under the
    /// group's name.
    public var stoppedGroup: NewGroupState.StatePage? { state.step == .who && state.made == nil && isInNewGroup ? newGroup.stopped : nil }

    /// The line over the button: what is missing, else how its group went.
    public func footLine(now: Date) -> String {
        let line = state.footLine(trackers: trackers, now: now, cal: cal, viewer: viewer, locale: locale)
        guard line.isEmpty, state.step == .who, state.made == nil, isInNewGroup else { return line }
        return newGroup.failure
    }

    /// What is read aloud as that line comes: what its group is missing, too.
    public func footHeard(now: Date) -> String {
        let line = footLine(now: now)
        return stoppedGroup.flatMap { line == newGroup.failure ? $0.heard : nil } ?? line
    }

    /// The foot's button, which looks for the group again before it makes
    /// another.
    public var buttonLabel: String { looksAgain?.action ?? state.buttonLabel }
    public var busyLabel: String { looksAgain?.busyLabel ?? NewChallengeState.busyLabel }
    private var looksAgain: NewGroupState.StatePage? { newGroup.state.outcome == .unsure ? stoppedGroup : nil }

    // MARK: Changing it

    public func edit(_ edit: NewChallengeState.Edit) {
        state.edit(edit)
        switch edit {
        case .where(let place):
            picker.change(verb: place == .group ? .add : .invite)
            sortPeople()
        case .group: sortPeople()
        default: break
        }
    }

    public func back(to step: DraftStep? = nil) { state.back(to: step) }

    /// Whether the foot's button leads back, to an earlier step it stops at.
    public func goesBack(now: Date) -> Bool {
        guard let problem = state.problem(trackers: trackers, now: now, cal: cal, viewer: viewer, locale: locale) else { return false }
        return DraftStep.allCases.firstIndex(of: problem.step).map { $0 + 1 < state.position } ?? false
    }

    /// The foot's button: on, back to what is wrong, or `.create`, which
    /// `create()` then does.
    public func submit(now: Date) -> NewChallengeState.Press {
        takePeople()
        return state.submit(trackers: trackers, now: now, cal: cal, viewer: viewer, locale: locale)
    }

    // MARK: Making it

    public func create() async {
        // As it was when it was asked for: its fields stay open while a group
        // is made.
        var asked = state
        defer { if state.made == nil { state.stopped() } }
        let store = cx.store, did = store.did
        guard asked.busy, did != nil else { return }
        var space: String?
        switch asked.space(online: cx.sync.online) {
        case .yours: break
        case .offline:
            cx.toasts.push(NewChallengeState.offlineToast(isNew: (draft.group ?? "").isEmpty), .error)
            return
        // Its members are the group's to change, on its page.
        case .group(let uri, _) where cx.groups.group(ofSpace: uri) != nil: space = uri
        case .group(let uri, _) where uri != newGroup.state.unfinished?.uri:
            guard await addPeople(&asked, to: uri) else { return }
            space = uri
        case .group, .newGroup:
            space = await newGroup.press(name: asked.draft.groupName)
            guard store.did == did else { return }
            guard let space else {
                sortPeople()
                return
            }
            // It is there from now on, whatever comes of the challenge.
            asked.edit(.group(space))
            if isInNewGroup { state.edit(.group(space)) }
            guard await addPeople(&asked, to: space, inside: newGroup.state.inside) else { return }
        }
        // Another account may have come in while the group was made.
        guard store.did == did, let fields = Groups.challengeFields(asked.draft, trackers: store.trackers, myDid: did, viewer: viewer, locale: locale),
              let challenge = store.createChallenge(fields.json, space: space) else { return }
        let name = cx.me()?.displayName
        switch asked.part(in: challenge, trackers: store.trackers, room: store.room) {
        case .bind(let tracker):
            store.joinChallenge(challengeUri: challenge.uri, trackerUri: tracker, substrate: fields.substrate.rawValue, joinedVia: "bind",
                                displayName: name)
        case .copy(let color):
            let copy = store.joinChallengeByClone(challenge, displayName: name)
            if let copy, let color, !jsTruthy(copy.value["color"]) { store.updateTracker(copy, ["color": .set(.string(color))]) }
        case nil: break
        }
        asked.finished(challenge)
        state = asked
    }

    /// Adds whom it is for to a group that is there, someone picked while the
    /// others were being added with them. One who couldn't be added is said, and
    /// stops nothing. False once another account is in: the rest aren't its to
    /// add.
    private func addPeople(_ asked: inout NewChallengeState, to group: String, inside: Set<String> = []) async -> Bool {
        let did = cx.store.did
        var tried = inside
        while true {
            // The picks are this group's only while the form still says so.
            if draft.where == .group, draft.group == group { asked.edit(.invitees(picker.state.chosen)) }
            guard let next = asked.draft.invitees.first(where: { !tried.contains($0.did) })?.did else { return true }
            tried.insert(next)
            await cx.spaces.addMember(group, did: next)
            guard cx.store.did == did else { return false }
        }
    }
}
