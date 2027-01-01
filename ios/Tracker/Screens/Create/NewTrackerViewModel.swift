// New tracker over the store (docs/ios/port/12-screens-trackers.md §11; the
// web's `useCreateTracker` and `NewTracker.jsx`): `CreateTrackerState` holds the
// draft and the step it is on; this reads the account for it, and makes the
// tracker, its areas and its check-ins when Create is pressed.

import Observation
import SwiftUI
import TrackerIntelligence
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
    var query = "" {
        didSet { shaper?.typed(query) }
    }
    /// Shape it, where there is a model to ask.
    @ObservationIgnored let shaper: ShapeItModel?
    /// The draft came of it: said once, over the first step it filled in.
    private(set) var isShaped = false
    /// The figures of a connection's preview, for "How it will look".
    var facts: PreviewFacts?
    /// What Apple Health has to ask before the tracker is made.
    var linking: HealthLinkModel?
    /// The flow was left: nothing is made after that.
    @ObservationIgnored private var isLeft = false
    @ObservationIgnored let tools: TrackerSettingsTools
    @ObservationIgnored private let engine: HealthEngine?

    private var store: TrackerStore { tools.store }
    private var cal: JSCalendar { tools.clock.cal }
    private var viewer: UnitsViewer { store.unitsViewer }

    /// - Parameters:
    ///   - kind: From another app, From Apple Health, Books or Films, already
    ///     chosen.
    ///   - startIn: `.personal` starts who can see it on your private space.
    ///   - intelligence: The on-device model; nil shapes nothing.
    init(step: NewTrackerStep = .kind, kind: KindID? = nil, startIn: TrackerDestination? = nil, tools: TrackerSettingsTools,
         engine: HealthEngine? = nil, intelligence: IntelligenceService? = nil) {
        shaper = intelligence.map { ShapeItModel($0, device: DeviceTraits.word) }
        self.tools = tools
        self.engine = engine
        // One From Apple Health is any other where there is none.
        let kind = kind == .health && !tools.store.healthIsAvailable ? nil : kind
        state = CreateTrackerState(kind: kind?.rawValue, inPersonal: startIn == .personal, viewer: tools.store.unitsViewer)
        state.open(step, standing, cal: tools.clock.cal)
    }

    // MARK: What it reads

    var standing: CreateTrackerStanding {
        let spaces = tools.spaces
        return CreateTrackerStanding(
            defaultVisibility: store.defaultVisibility, defaultEngagement: store.defaultEngagement,
            online: tools.sync.online, spacesSupported: spaces.supported,
            personalSpace: spaces.personal,
            groups: spaces.groups.map { SelectOption($0.uri, spaces.groupName($0.uri, tools.groups)) },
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
        let privacy = state.privacy(at)
        return DraftForm(
            draft: Binding { self.draft } set: { self.draft = $0 }, visibility: privacy.visibility, isInSpace: privacy.inSpace,
            privateOffered: privacy.privateOffered, isOpen: privacy.isOpen, askedColumn: askedColumn, askedEmoji: askedForEmoji,
            healthLocks: TrackerForm.healthLocks(draft), tries: state.tried ? stop.count : 0,
            onPreview: { [weak self] in self?.facts = $0 })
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
    var reason: String { state.tried ? state.blocker(standing, cal: cal) : "" }

    /// The workout's column the last press stopped at.
    private var askedColumn: DraftForm.AskedColumn? {
        guard case .heart(let key)? = stop.missing else { return nil }
        return .init(key: key, press: stop.count)
    }

    /// The presses stopped for want of what it reads.
    var askedForPreset: Int { stop.missing == .preset ? stop.count : 0 }

    /// The presses stopped for want of an emoji: each opens the picker.
    private var askedForEmoji: Int { stop.missing == .emoji ? stop.count : 0 }

    /// Next's words where it stands: "Pick an emoji" while that is what stops it.
    var primaryWords: String { state.primary(standing, cal: cal) }

    /// The connection's own row and tile, once its preview is read, or those of
    /// one Apple Health will fill in.
    var autoTile: AutoPreviewTile? {
        if draft.health != nil { return TrackerForm.healthPreviewTile(draft) }
        guard TrackerForm.kindOf(draft) == .auto else { return nil }
        return TrackerForm.autoPreviewTile(
            facts, connection: draft.connection, unit: draft.config.unit ?? "", importPast: draft.connectionBackfill, locale: tools.clock.locale)
    }

    func rows(_ at: CreateTrackerStanding) -> [CreateTrackerState.StepRow] {
        state.rows(at, viewer: viewer, now: tools.clock.now(), cal: cal, locale: tools.clock.locale)
    }

    // MARK: Its answers

    func pickKind(_ kind: KindID) {
        // Their own answer: one being shaped doesn't take its place.
        shaper?.stop()
        isShaped = false
        draft = TrackerForm.pickKind(draft, kind, viewer: viewer)
    }

    func pickSport(_ sport: String) { draft = TrackerForm.pickSport(draft, sport, system: viewer.system) }
    func choose(_ audience: CreateTrackerState.Audience) { state.choose(audience) }
    func choose(space: String) { state.spaceURI = space }

    var search: IdeaSearch { IdeaSearch(query, presets: OnboardingPresets.searchPresets) }

    /// An idea's row and what it starts (D-60). Its words are its kind and the
    /// goal it starts with ("A count · 8 times a day"); under a heading that
    /// names the kind (`underKind`), the goal alone, or with none what the idea
    /// is for.
    func idea(_ preset: OnboardingPreset, underKind: Bool = false) -> (words: String, draft: TrackerDraft)? {
        let now = tools.clock.now()
        return TrackerForm.draftFromIdea(preset, now: now, viewer: viewer, cal: cal).map { draft in
            let line = TrackerForm.ideaLine(preset, now: now, kind: !underKind, viewer: viewer, cal: cal, locale: tools.clock.locale)
            return (line.isEmpty ? preset.blurb ?? "" : line, draft)
        }
    }

    /// The ideas of the kind picked, for the list under the kinds: none for a
    /// workout, Books or Films, which ask their own question.
    var kindIdeas: (kind: KindID, title: String, ideas: [OnboardingPreset])? {
        guard let kind = TrackerForm.pickedKind(draft) else { return nil }
        let ideas = TrackerForm.ideasForKind(kind, OnboardingPresets.searchPresets)
        return ideas.isEmpty ? nil : (kind, TrackerForm.kindIdeasTitle(kind), ideas)
    }

    /// Shape it: what is typed, as a tracker of its own.
    func shape(_ go: @escaping @MainActor (Move) -> Void) {
        shaper?.shape(query, viewer: viewer, cal: cal) { [weak self] draft in
            if let self, !isLeft, state.step == .kind { go(.shaped(draft)) }
        }
    }

    // MARK: Moving

    enum Move { case next, back, open(NewTrackerStep), idea(TrackerDraft), shaped(TrackerDraft) }

    /// Whether Next moves on; if not, `press` says why, or makes it.
    var canMoveOn: Bool { !state.isLast && state.blocker(standing, cal: cal).isEmpty }

    /// Whether a move is to a step before this one.
    func goesBack(_ move: Move) -> Bool {
        switch move {
        case .next, .idea, .shaped: false
        case .back: true
        // In order, the one page after the four.
        case .open(let step): NewTrackerStep.allCases.firstIndex(of: step) ?? 0 < NewTrackerStep.allCases.firstIndex(of: state.step) ?? 0
        }
    }

    func make(_ move: Move) {
        shaper?.stop()
        switch move {
        case .next: _ = state.press(standing, cal: cal)
        case .back: state.back()
        case .open(let step):
            state.open(step, standing, cal: cal)
            if state.isOnePage { state.seedGoal() }
        case .idea(let draft):
            start(draft, shaped: false)
        case .shaped(let draft):
            start(draft, shaped: true)
        }
    }

    private func start(_ draft: TrackerDraft, shaped: Bool) {
        query = ""
        isShaped = shaped
        state.pick(draft)
    }

    /// Next while something stops it, or Create.
    func press() {
        switch state.press(standing, cal: cal) {
        case .stopped(let missing): stop = Stop(count: stop.count + 1, missing: missing)
        case .moved: break
        case .create: Task { await create() }
        }
    }

    /// Left without making it.
    func leave() {
        isLeft = true
        shaper?.stop()
    }

    // MARK: Create

    func create() async {
        let at = standing
        switch state.create(at, areas: areas(at), system: viewer.system, cal: cal) {
        case .busy: break
        case .blocked(let why, let isError): tools.toasts.push(why, isError ? .error : .info)
        case .make(let plan): if let health = plan.health { await ask(health, plan, at) } else { await finish(plan, at) }
        }
    }

    /// What Apple Health came to, before the tracker was made: `change` is its
    /// link, none when it can't be used here.
    private struct Asked {
        var change: HealthApply?
        var outcome: HealthOutcome
    }

    /// The copy is agreed to and Apple Health asked first, so nothing is made
    /// when that is put away.
    private func ask(_ choice: HealthChoice, _ plan: CreateTrackerState.Plan, _ at: CreateTrackerStanding) async {
        let draft = plan.written(personal: at.personalSpace)
        guard let substrate = draft.substrate else { return state.finished(made: false) }
        let tracker = store.healthDraft(substrate, fields: fields(draft), in: plan.destination)
        let flow = HealthLinkFlow(origin: .newTracker, original: nil, choice: choice, device: store.healthDeviceWord)
        let health = HealthTools(store: store, spaces: tools.spaces, groups: tools.groups, toasts: tools.toasts, clock: tools.clock, engine: engine)
        let sheet = HealthLinkModel(flow, .draft(tracker, finish: { [weak self] change, outcome in
            guard let self, !isLeft else { return }
            guard let outcome else { return state.finished(made: false) }
            Task { await self.finish(plan, at, Asked(change: change, outcome: outcome)) }
        }), tools: health)
        await sheet.askFirst()
        // Nothing to ask: it is made already.
        if !sheet.isClosed, !isLeft { linking = sheet }
    }

    private func finish(_ plan: CreateTrackerState.Plan, _ at: CreateTrackerStanding, _ asked: Asked? = nil) async {
        let tracker = await make(plan, at, health: asked?.change)
        state.finished(made: tracker != nil)
        guard let tracker else { return }
        let name = tracker.tracker.name
        // If the server refuses it, its page says it wasn't saved, and takes
        // this down.
        let toast = tools.toasts.push(asked.map {
            plan.made(name, settled: $0.change?.choice, outcome: $0.outcome, store.healthDeviceWord)
        } ?? plan.made(name))
        Haptics.fire(.success)
        tools.router.openTracker(tracker.uri, replace: true, madeToast: toast)
    }

    private func fields(_ draft: TrackerDraft) -> JSONObject {
        Drafts.buildFields(draft, now: tools.clock.now(), system: viewer.system, cal: cal)
    }

    private func make(_ plan: CreateTrackerState.Plan, _ at: CreateTrackerStanding, health: HealthApply?) async -> RepoRecord? {
        let did = store.did
        var personal = at.personalSpace
        if plan.destination == .newPersonalSpace || plan.readyPrivateSpace {
            personal = await tools.spaces.ensurePersonalSpace()
            guard personal != nil, store.did == did, !isLeft else { return nil }
        }
        let draft = plan.written(personal: personal), store = store
        guard let substrate = draft.substrate, let tracker = store.createTracker(substrate, fields: fields(draft), space: draft.space)
        else { return nil }
        if let health { store.applyHealth(health, to: tracker.uri) }
        if plan.isAutomatic {
            if plan.importsPast { tools.toasts.push(CreateTrackerState.Plan.importing) }
            Task {
                // An import derives every day, so it stands for the refresh.
                if plan.importsPast { await store.backfillWithFeedback(tracker) } else { await store.refreshConnection(tracker) }
            }
        }
        // The store keeps a private one in the area's part.
        if Areas.canJoinArea(tracker, partSpace: store.privatePartSpace) {
            for area in areas(at) where plan.areas.contains(area.uri) { store.toggleFolderMember(area, memberUri: tracker.uri) }
            if !plan.newArea.isEmpty { store.createFolder(["name": .string(plan.newArea), "members": .array([.string(tracker.uri)])]) }
        }
        if !plan.checkins.isEmpty {
            Task {
                // Every account's evening check-in has the same id.
                for id in plan.checkins where store.did == did { await store.toggleCheckinTracker(id, trackerUri: tracker.uri) }
            }
        }
        return tracker
    }
}
