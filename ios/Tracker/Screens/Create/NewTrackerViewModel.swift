// New tracker over the store (docs/ios/port/12-screens-trackers.md §11; the
// web's `useCreateTracker` and `NewTracker.jsx`): `CreateTrackerState` holds the
// draft and the step it is on; this reads the account for it, and makes the
// tracker, its areas and its check-ins when Create is pressed.

import Observation
import SwiftUI
import TrackerKit

@MainActor @Observable final class NewTrackerViewModel {
    /// Next or Create that something stopped: each press is another one, so the
    /// same reason is said again.
    struct Stop: Equatable {
        var count = 0
        var missing: CreateTrackerState.Missing?
    }

    private(set) var state: CreateTrackerState
    private(set) var stop = Stop()
    /// What the ideas are searched for.
    var query = ""
    /// The figures of a connection's preview, for "How it will look".
    var facts: PreviewFacts?
    /// The flow was left: nothing is made after that.
    @ObservationIgnored private var isLeft = false
    @ObservationIgnored let tools: TrackerSettingsTools

    private var store: TrackerStore { tools.store }
    private var cal: JSCalendar { tools.clock.cal }
    private var viewer: UnitsViewer { store.unitsViewer }

    /// - Parameters:
    ///   - kind: From another app, Books or Films, already chosen.
    ///   - startIn: `.personal` starts who can see it on your private space.
    init(step: NewTrackerStep = .kind, kind: KindID? = nil, startIn: TrackerDestination? = nil, tools: TrackerSettingsTools) {
        self.tools = tools
        state = CreateTrackerState(kind: kind?.rawValue, inPersonal: startIn == .personal, viewer: tools.store.unitsViewer)
        state.open(step, cal: tools.clock.cal)
    }

    // MARK: What it reads

    var standing: CreateTrackerStanding {
        let spaces = tools.spaces
        return CreateTrackerStanding(
            defaultVisibility: store.preferences?.preferences.defaultVisibility == .public ? .public : .unlisted,
            defaultEngagement: store.defaultEngagement, online: tools.sync.online, spacesSupported: spaces.supported,
            personalSpace: spaces.personal,
            groups: spaces.groups.map { SelectOption($0.uri, (spaces.labelsBySpace[$0.uri] ?? nil) ?? "") },
            myDid: store.did, partSpace: store.privatePartSpace)
    }

    /// The areas it can be in, headed where it is.
    func areas(_ at: CreateTrackerStanding) -> [FolderRef] {
        let space: DraftSpace = switch state.spaceKind(at) {
        case nil: .none
        case .personal?: .personal
        case .group?: .group
        }
        return TrackerForm.folderChoices(store.folders, inSpace: space, partSpace: state.partSpace(at))
    }

    /// The form's fields read and write this.
    func form(_ at: CreateTrackerStanding) -> DraftForm {
        DraftForm(
            draft: Binding { self.draft } set: { self.draft = $0 }, visibility: state.visibility(at), isInSpace: state.inSpace(at),
            privateOffered: at.spacesSupported, tries: state.tried ? stop.count : 0, onPreview: { [weak self] in self?.facts = $0 })
    }

    var draft: TrackerDraft {
        get { state.draft }
        set {
            state.draft = newValue
            // The one page asks for the goal beside the kind.
            if state.isOnePage { state.seedGoal() }
        }
    }

    var checkins: PickedIDs {
        get { state.checkins }
        set { state.checkins = newValue }
    }

    var pickedAreas: PickedIDs {
        get { state.areas }
        set { state.areas = newValue }
    }

    var newArea: String {
        get { state.newArea }
        set { state.newArea = newValue }
    }

    /// Why the last press was stopped; `""` before one was, and once nothing
    /// stops the next.
    var reason: String { state.tried ? state.blocker(cal: cal) : "" }

    /// The connection's own row and tile, once its preview is read.
    var autoTile: AutoPreviewTile? {
        guard TrackerForm.kindOf(draft) == .auto else { return nil }
        return TrackerForm.autoPreviewTile(
            facts, connection: draft.connection, unit: draft.config.unit ?? "", importPast: draft.connectionBackfill, locale: tools.clock.locale)
    }

    func rows(_ at: CreateTrackerStanding) -> [CreateTrackerState.StepRow] {
        state.rows(at, viewer: viewer, now: tools.clock.now(), cal: cal, locale: tools.clock.locale)
    }

    // MARK: Its answers

    func pickKind(_ kind: KindID) { draft = TrackerForm.pickKind(draft, kind, viewer: viewer) }
    func pickSport(_ sport: String) { draft = TrackerForm.pickSport(draft, sport, system: viewer.system) }
    func choose(_ audience: CreateTrackerState.Audience) { state.choose(audience) }
    func choose(space: String) { state.spaceURI = space }

    var search: IdeaSearch { IdeaSearch(query, presets: OnboardingPresets.searchPresets) }

    /// An idea's row and what it starts.
    func idea(_ preset: OnboardingPreset) -> (words: String, draft: TrackerDraft)? {
        TrackerForm.draftFromIdea(preset, now: tools.clock.now(), viewer: viewer, cal: cal).map {
            (TrackerForm.ideaWords(preset, viewer: viewer), $0)
        }
    }

    // MARK: Moving

    enum Move { case next, back, open(NewTrackerStep), idea(TrackerDraft) }

    /// Whether Next moves on; if not, `press` says why, or makes it.
    var canMoveOn: Bool { !state.isLast && state.blocker(cal: cal).isEmpty }

    /// Whether a move is to a step before this one.
    func goesBack(_ move: Move) -> Bool {
        switch move {
        case .next, .idea: false
        case .back: true
        case .open(let step): PageTransition.newTrackerSteps.firstIndex(of: step.pathName) ?? 0
            < PageTransition.newTrackerSteps.firstIndex(of: state.step.pathName) ?? 0
        }
    }

    func make(_ move: Move) {
        switch move {
        case .next: _ = state.press(cal: cal)
        case .back: state.back()
        case .open(let step):
            state.open(step, cal: cal)
            if state.isOnePage { state.seedGoal() }
        case .idea(let draft):
            query = ""
            state.pick(draft)
        }
    }

    /// Next while something stops it, or Create.
    func press() {
        switch state.press(cal: cal) {
        case .stopped(let missing): stop = Stop(count: stop.count + 1, missing: missing)
        case .moved: break
        case .create: Task { await create() }
        }
    }

    /// Left without making it.
    func leave() { isLeft = true }

    // MARK: Create

    func create() async {
        let at = standing
        switch state.create(at, areas: areas(at), system: viewer.system, cal: cal) {
        case .busy: break
        case .blocked(let why, let isError): tools.toasts.push(why, isError ? .error : .info)
        case .make(let plan):
            let tracker = await make(plan, at)
            state.finished(made: tracker != nil)
            guard let tracker else { return }
            // If the server refuses it, its page says it wasn't saved, and
            // takes this down.
            let toast = tools.toasts.push(plan.made(jsString(tracker.value["name"])))
            Haptics.fire(.success)
            tools.router.openTracker(tracker.uri, replace: true, madeToast: toast)
        }
    }

    private func make(_ plan: CreateTrackerState.Plan, _ at: CreateTrackerStanding) async -> RepoRecord? {
        let did = store.did
        var personal = at.personalSpace
        if plan.destination == .newPersonalSpace || plan.readyPrivateSpace {
            personal = await tools.spaces.ensurePersonalSpace()
            guard personal != nil, store.did == did, !isLeft else { return nil }
        }
        let draft = plan.written(personal: personal), store = store
        guard let substrate = draft.substrate,
              let tracker = store.createTracker(
                substrate, fields: Drafts.buildFields(draft, now: tools.clock.now(), system: viewer.system, cal: cal), space: draft.space)
        else { return nil }
        if plan.isAutomatic {
            if plan.importsPast { tools.toasts.push(CreateTrackerState.Plan.importing) }
            Task {
                // An import derives every day, so it stands for the refresh.
                if plan.importsPast { await store.backfillWithFeedback(tracker) } else { await store.refreshConnection(tracker) }
            }
        }
        // The store keeps a private one in the area's part.
        if Areas.canJoinArea(TrackerRef(tracker), partSpace: store.privatePartSpace) {
            for area in areas(at) where plan.areas.contains(area.uri) { store.toggleFolderMember(area, memberUri: tracker.uri) }
            if !plan.newArea.isEmpty { store.createFolder(["name": .string(plan.newArea), "members": .array([.string(tracker.uri)])]) }
        }
        if !plan.checkins.isEmpty {
            Task { for id in plan.checkins { await store.toggleCheckinTracker(id, trackerUri: tracker.uri) } }
        }
        return tracker
    }
}

private extension NewTrackerStep {
    /// Its part of the address, as `PageTransition` lists them.
    var pathName: String { self == .kind ? "" : rawValue }
}
