// Start something together (docs/ios/port/13-screens-social-you.md §8;
// `src/screens/groups/NewChallenge.jsx`): it holds the draft and the people
// picked, and makes the challenge. A private group is made over the network
// first; the challenge and your part in it go through the store. The steps,
// the rules and the words are `NewChallengeState`'s.
//
//     let model = NewChallengeModel(cx, group: hint?.group, invitees: hint?.invitees ?? [])
//     if model.submit(now: now) == .create { await model.create() }

import Foundation
import Observation

@MainActor @Observable public final class NewChallengeModel {
    public private(set) var state: NewChallengeState
    /// Who it's for.
    public let picker: PeoplePickerModel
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
    }

    /// Your groups' names, which Which group shows.
    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [spaces = cx.spaces] in
            spaces.groups.filter { $0.mine && spaces.labelsBySpace[$0.uri] == nil }.map(\.uri)
        }) { [spaces = cx.spaces] unnamed in
            for uri in unnamed { Task { await spaces.loadLabel(uri) } }
        }
        watch.follow({ [picker] in picker.state.chosen }) { [weak self] _ in self?.takePeople() }
    }

    public func stop() { watch.stop() }

    /// The people picked are the draft's.
    private func takePeople() {
        if picker.state.chosen != state.people { state.edit(.invitees(picker.state.chosen)) }
    }

    // MARK: What it shows

    private var viewer: UnitsViewer { cx.store.unitsViewer }
    private var trackers: [TrackerRef] { cx.store.trackers }
    private var cal: JSCalendar { cx.clock.cal }
    private var words: DateWords { DateWords(locale: cx.clock.locale, cal: cal) }

    public var draft: ChallengeDraft { state.draft }
    /// Your trackers it can be built from.
    public var sources: [TrackerRef] { Groups.sourceTrackers(trackers) }
    public func words(for source: TrackerRef) -> String? { NewChallengeState.sourceWords(source, viewer: viewer) }

    /// What it counts, as everyone's tracker will be set up.
    public var metric: DraftMetric? { Groups.metricOf(draft, trackers: trackers) }
    public var wins: [WinOption] { Groups.winOptions(metric, viewer: viewer) }
    public var target: (label: String, unit: String) { NewChallengeState.targetField(metric, viewer: viewer) }

    /// Private groups work here, so there is a choice of where it runs.
    public var hasGroups: Bool { cx.spaces.supported }
    /// Your groups, for Which group.
    public var groups: [Groups.GroupChoice] {
        let spaces = cx.spaces
        return Groups.groupChoices(spaces.groups.filter(\.mine).map { ($0.uri, spaces.labelsBySpace[$0.uri] ?? nil, $0.skey) }, words: words)
    }

    public var who: NewChallengeState.Who { state.who(trackers: trackers) }
    public var steps: [NewChallengeState.StepRow] { state.steps(trackers: trackers, words: words, cal: cal, viewer: viewer) }
    public var preview: NewChallengeState.Preview? { state.preview(trackers: trackers, words: words, cal: cal, viewer: viewer) }

    /// The words under a field once the button was pressed with it wrong.
    public func error(_ field: DraftField, now: Date) -> String? {
        guard state.tried, let problem = state.problem(trackers: trackers, now: now, cal: cal), problem.field == field else { return nil }
        return problem.message
    }

    public func footLine(now: Date) -> String { state.footLine(trackers: trackers, now: now, cal: cal) }

    // MARK: Changing it

    public func edit(_ edit: NewChallengeState.Edit) {
        state.edit(edit)
        if case .where(let place) = edit { picker.change(verb: place == .group ? .add : .invite) }
    }

    public func back(to step: DraftStep? = nil) { state.back(to: step) }

    /// Whether the foot's button leads back, to an earlier step it stops at.
    public func goesBack(now: Date) -> Bool {
        guard let problem = state.problem(trackers: trackers, now: now, cal: cal) else { return false }
        return DraftStep.allCases.firstIndex(of: problem.step).map { $0 + 1 < state.position } ?? false
    }

    /// The foot's button: on, back to what is wrong, or `.create`, which
    /// `create()` then does.
    public func submit(now: Date) -> NewChallengeState.Press {
        takePeople()
        return state.submit(trackers: trackers, now: now, cal: cal)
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
            cx.toasts.push(NewChallengeState.offlineToast, .error)
            return
        case .group(let uri, let people):
            // One who couldn't be added is said, and stops nothing.
            for person in people {
                await cx.spaces.addMember(uri, did: person)
                // The rest aren't another account's to add.
                guard store.did == did else { return }
            }
            space = uri
        case .newGroup(let name, let people):
            space = await cx.spaces.createGroup(name: name, members: people)
            if space == nil { return }
        }
        // Another account may have come in while the group was made.
        guard store.did == did, let fields = Groups.challengeFields(asked.draft, trackers: store.trackers, myDid: did, viewer: viewer),
              let challenge = store.createChallenge(fields.json, space: space) else { return }
        let name = cx.me()?.displayName
        switch asked.part(in: challenge, trackers: store.trackers) {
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
}
