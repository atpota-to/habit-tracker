// New tracker's whole state (docs/ios/port/12-screens-trackers.md §11, §13;
// `src/hooks/useCreateTracker.js`, `useTrackerDraft.js` and
// `src/screens/create/NewTracker.jsx`): the draft, the step it is on, what
// stops it, which check-ins ask for it, who can see it and which areas hold
// it. Create comes back as a plan: what to make ready, the record to write,
// and what follows once it is written.

import Foundation

/// What New tracker reads of the account and the device.
public struct CreateTrackerStanding: Sendable, Hashable {
    /// What an ordinary tracker starts as (`TrackerStore.defaultVisibility`),
    /// and `preferences.defaultEngagement`.
    public var defaultVisibility: TrackerVisibility
    public var defaultEngagement: String
    public var online: Bool
    /// Spaces work here.
    public var spacesSupported: Bool
    /// Your private space, once it is made.
    public var personalSpace: String?
    /// The groups you can put a tracker in, by their space.
    public var groups: [SelectOption]
    public var myDid: String?
    /// `privatePartSpace()`: where an area's private part can be written.
    public var partSpace: String?

    public init(defaultVisibility: TrackerVisibility, defaultEngagement: String, online: Bool, spacesSupported: Bool, personalSpace: String?,
                groups: [SelectOption], myDid: String?, partSpace: String?) {
        self.defaultVisibility = defaultVisibility
        self.defaultEngagement = defaultEngagement
        self.online = online
        self.spacesSupported = spacesSupported
        self.personalSpace = personalSpace
        self.groups = groups
        self.myDid = myDid
        self.partSpace = partSpace
    }
}

public struct CreateTrackerState: Sendable, Hashable {
    /// Who can see it, as chosen: a space is a destination, never stored as a
    /// visibility.
    public enum Audience: String, Sendable, Hashable, CaseIterable { case `public`, unlisted, space }

    public var draft: TrackerDraft
    public private(set) var step: NewTrackerStep
    /// Next or Create was pressed and something stopped it: it says why.
    public private(set) var tried = false
    /// Untouched, the account's default is written (D-6); a health tracker
    /// has none, and waits (D-35).
    public private(set) var chosen: Audience?
    /// Which space; `""` for just you.
    public var spaceURI = ""
    public var checkins = PickedIDs()
    public var areas = PickedIDs()
    /// An area made with it, with it inside.
    public var newArea = ""
    public private(set) var isCreating = false
    private var isMade = false
    private var goalSeeded = false

    /// `kind`: a link's `?kind=` (auto, books, films, and health, which is only
    /// asked for where there is Apple Health); `inPersonal`: its `?in=personal`,
    /// which starts on your private space.
    public init(kind: String? = nil, inPersonal: Bool = false, step: NewTrackerStep = .kind, viewer: UnitsViewer) {
        let id = kind.flatMap(KindID.init(rawValue:)).flatMap { [.auto, .books, .films, .health].contains($0) ? $0 : nil }
        draft = id.map { TrackerForm.pickKind(.empty, $0, viewer: viewer) } ?? .empty
        chosen = inPersonal ? .space : nil
        self.step = step
    }

    // MARK: - The steps

    public var isOnePage: Bool { step == .all }
    /// Its place among the four; nil on the one page.
    public var index: Int? { step.formStep.flatMap { FormStep.allCases.firstIndex(of: $0) } }
    public var isLast: Bool { step == .who || isOnePage }

    /// A step's page: one a draft isn't ready for sends back to the first it
    /// needs. The one page, always.
    public mutating func open(_ next: NewTrackerStep, _ at: CreateTrackerStanding, cal: JSCalendar) {
        if next != step { tried = false }
        let asks = privacy(at)
        move(next.formStep.map { NewTrackerStep(rawValue: TrackerForm.reachableStep($0, draft, privacy: asks, cal: cal).rawValue) ?? .kind } ?? next)
    }

    /// What stops Next, or Create; `""` when nothing.
    public func blocker(_ at: CreateTrackerStanding, cal: JSCalendar) -> String {
        if isOnePage, !hasDraft { return "Pick what it tracks to continue" }
        return isLast ? createBlocker(at, cal: cal)
            : step.formStep.map { TrackerForm.stepBlocker($0, draft, privacy: privacy(at), cal: cal) } ?? ""
    }

    /// What stops Create: the draft, then a health one nobody has picked for.
    private func createBlocker(_ at: CreateTrackerStanding, cal: JSCalendar) -> String {
        let why = TrackerForm.createBlocker(draft, privacy: privacy(at), cal: cal)
        return why.isEmpty && audience(at) == nil ? HealthData.pickWho : why
    }

    /// A named tracker with no emoji yet (D-37): the button reads "Pick an
    /// emoji", and a press opens the picker rather than only saying why not.
    public func needsEmoji(_ at: CreateTrackerStanding, cal: JSCalendar) -> Bool {
        blocker(at, cal: cal) == TrackerForm.emojiBlocker
    }

    public static let pickEmojiWords = "Pick an emoji"

    /// The primary button's words where it stands: "Pick an emoji" while that
    /// is what stops it, else `primary`.
    public func primary(_ at: CreateTrackerStanding, cal: JSCalendar) -> String {
        needsEmoji(at, cal: cal) ? Self.pickEmojiWords : primary
    }

    /// A workout with no sport yet.
    public var needsSport: Bool { TrackerForm.kindOf(draft) == .workout && JSText.trim(draft.config.sport ?? "").isEmpty }

    /// Where focus goes when Next or Create is stopped.
    public enum Missing: Sendable, Hashable {
        case kind, sport, name
        /// Its emoji (D-37): the picker opens.
        case emoji
        /// From another app: where it counts from, or the field with an error.
        case source, connection
        /// From Apple Health: what it reads.
        case preset
        /// Who can see a workout's heart rate, by the column's key, or a health
        /// tracker (D-35).
        case heart(String), audience
    }

    public enum Press: Sendable, Hashable {
        /// It says why (`tried`).
        case stopped(Missing?)
        case moved(NewTrackerStep)
        /// `create(_:)`.
        case create
    }

    /// Next, or Create on the last step.
    public mutating func press(_ at: CreateTrackerStanding, cal: JSCalendar) -> Press {
        let why = blocker(at, cal: cal)
        guard why.isEmpty else {
            tried = true
            return .stopped(missing(at, why))
        }
        guard !isLast, let i = index else { return .create }
        let next = Self.order[i + 1]
        // A yes or no starts on its habit goal.
        if next == .goal { seedGoal() }
        move(next)
        return .moved(next)
    }

    private static let order: [NewTrackerStep] = [.kind, .details, .goal, .who]

    private mutating func move(_ next: NewTrackerStep) {
        if next != step { tried = false }
        step = next
    }

    private func missing(_ at: CreateTrackerStanding, _ why: String) -> Missing? {
        if !hasDraft { return .kind }
        if why == HealthData.pickWho { return .audience }
        if needsSport, step == .kind || isOnePage { return .sport }
        guard step == .details || isOnePage else { return nil }
        if !TrackerForm.healthBlocker(draft).isEmpty { return .preset }
        if TrackerForm.kindOf(draft) == .auto, !ConnectionForm.connectionBlocker(draft.connection).isEmpty {
            return JSText.trim(Analytics.truthyString(draft.connection?.raw["collection"]) ?? "").isEmpty ? .source : .connection
        }
        if JSText.trim(draft.name).isEmpty { return .name }
        if why == TrackerForm.emojiBlocker { return .emoji }
        guard let heart = TrackerForm.heartToPick(draft, privacy(at)), why == HealthData.pickHeartWords(heart.label) else { return nil }
        return .heart(heart.key)
    }

    public mutating func back() {
        guard let i = index, i > 0 else { return }
        move(Self.order[i - 1])
    }

    /// An idea chosen on the first step: its draft, on to the details.
    public mutating func pick(_ idea: TrackerDraft) {
        draft = idea
        move(.details)
    }

    /// A yes or no's habit goal (a daily streak, or a limit of 0 to stop),
    /// once: choosing No goal afterwards sticks. The one page seeds it as soon
    /// as it is ready.
    public mutating func seedGoal() {
        guard !goalSeeded, TrackerForm.kindOf(draft) == .yesno else { return }
        goalSeeded = true
        draft = Drafts.withDefaultGoal(draft)
    }

    public var hasDraft: Bool { draft.substrate != nil || draft.health != nil }
    /// Something would be lost by leaving; moving between the steps never asks,
    /// and neither does making it.
    public var asksToLeave: Bool { hasDraft && !isMade }
    /// The one page's other parts are there: a kind, and a workout's sport or
    /// what is read from Apple Health.
    public var isReady: Bool { draft.substrate != nil && !needsSport }

    // MARK: - Who sees it

    public mutating func choose(_ audience: Audience) { chosen = audience }

    /// The spaces offered; nil where spaces don't work, and for Books and
    /// Films, whose records are their app's, public (D-31).
    public func spaces(_ at: CreateTrackerStanding) -> [SelectOption]? {
        guard at.spacesSupported, !TrackerForm.isLibrary(draft) else { return nil }
        return [SelectOption("", "Just you")] + at.groups.map { $0.label.isEmpty ? SelectOption($0.value, GroupKind.namelessCircle) : $0 }
    }

    /// A health tracker as named now: who can see it has no default (D-35).
    public var isHealth: Bool { HealthData.isHealth(draft) }

    /// What was picked, where it can still be had.
    private func picked(_ at: CreateTrackerStanding) -> Audience? { chosen == .space && spaces(at) == nil ? nil : chosen }

    /// What was picked, else the account's default; nil for a health tracker
    /// nobody has picked for yet, which stops Create.
    public func audience(_ at: CreateTrackerStanding) -> Audience? {
        picked(at) ?? (isHealth ? nil : at.defaultVisibility == .public ? .public : .unlisted)
    }

    public func inSpace(_ at: CreateTrackerStanding) -> Bool { audience(at) == .space }

    /// What its columns' choices were drawn against before it was picked.
    private func drawnAs(_ at: CreateTrackerStanding) -> TrackerVisibility { isHealth ? .public : at.defaultVisibility }

    /// The visibility its columns' choices read.
    public func visibility(_ at: CreateTrackerStanding) -> TrackerVisibility {
        switch audience(at) {
        case .public?: .public
        case .unlisted?, .space?: .unlisted
        case nil: drawnAs(at)
        }
    }

    /// The whole of what they read.
    public func privacy(_ at: CreateTrackerStanding) -> ColumnPrivacy {
        ColumnPrivacy(visibility: visibility(at), inSpace: inSpace(at), privateOffered: at.spacesSupported, isOpen: picked(at) == nil)
    }

    /// A form's columns that follow who can see the tracker, under that choice
    /// on the last step: with your default off your profile, the step before
    /// drew them so. nil where none does.
    public func columnsFollow(_ at: CreateTrackerStanding) -> String? {
        guard let kind = TrackerForm.kindOf(draft), [.form, .workout].contains(kind) else { return nil }
        let names = TrackerForm.columnsFollowingTracker(draft.config.fields ?? [], visibility: drawnAs(at), inSpace: false,
                                                        privateOffered: at.spacesSupported)
        return names.isEmpty ? nil : TrackerForm.columnsFollowWords(names, visibility: audience(at) == .public ? .public : nil)
    }

    /// Why no check-in can ask about it; nil when one can.
    public func checkinsBlocked(_ at: CreateTrackerStanding) -> String? {
        if inSpace(at) { return SettingsWords.checkinsInSpace }
        // A workout is logged by hand too, so one is still asked about.
        if let preset = TrackerForm.healthPreset(draft), preset.sport == nil { return HealthWords.checkinBlocked }
        return TrackerForm.logsItself(kind: TrackerForm.kindOf(draft)) ? SettingsWords.checkinsAutomatic : nil
    }

    /// The repo its figures would be copied into.
    public func healthRepo(_ at: CreateTrackerStanding) -> HealthRepo {
        switch spaceKind(at) {
        case nil: .publicRepo
        case .personal?: .personalSpace
        case .group?: .groupSpace
        }
    }

    // MARK: - Its areas

    /// Where it is headed, for its areas; nil for the public repo.
    public func spaceKind(_ at: CreateTrackerStanding) -> AreaSpaceKind? {
        inSpace(at) ? spaceURI.isEmpty ? .personal : .group : nil
    }

    /// Where its areas' private parts go: your private space, or the one
    /// Create will make (where spaces work, online).
    public func partSpace(_ at: CreateTrackerStanding) -> String? {
        if let space = Drafts.nonBlank(at.partSpace) { return space }
        guard spaceKind(at) == .personal, at.spacesSupported, Drafts.nonBlank(at.personalSpace) == nil, at.online,
              let did = Drafts.nonBlank(at.myDid) else { return nil }
        return SpaceURI.build(authority: did, type: SpaceType.personal.nsid, skey: personalSkey)
    }

    public func partWritable(_ at: CreateTrackerStanding) -> Bool { spaceKind(at) == .personal && partSpace(at) != nil }

    // MARK: - Create

    public struct Plan: Sendable, Hashable {
        /// Where it is made: the public repo, a space there is, or your private
        /// space, made first (`PrivateSpaceReady`).
        public enum Destination: Sendable, Hashable { case repo, space(String), newPersonalSpace }
        public let destination: Destination
        /// Nothing in it is in a space, but a column's values go to your private
        /// space, which has to be ready first.
        public let readyPrivateSpace: Bool
        private let draft: TrackerDraft
        /// The import it asks for waits for its settings, being offline.
        public let deferredImport: Bool
        /// The areas that hold it, when `Areas.canJoinArea` says it can be in
        /// one, and a new one's name (`""` for none).
        public let areas: [String]
        public let newArea: String
        /// The check-ins that ask for it, written after it without waiting;
        /// never when `isAutomatic` (a check-in skips those).
        public let checkins: [String]
        /// It counts another app's records: brought in from the start
        /// (`importsPast`, said first), or from now on.
        public let isAutomatic: Bool
        public let importsPast: Bool
        /// What Apple Health is to be asked before it is made, and its link
        /// once it is.
        public let health: HealthChoice?

        public static let importing = "Bringing in past history…"

        fileprivate init(destination: Destination, readyPrivateSpace: Bool, draft: TrackerDraft, deferredImport: Bool, areas: [String], newArea: String,
                         checkins: [String], isAutomatic: Bool) {
            self.destination = destination
            self.readyPrivateSpace = readyPrivateSpace
            self.draft = draft
            self.deferredImport = deferredImport
            self.areas = areas
            self.newArea = newArea
            self.checkins = checkins
            self.isAutomatic = isAutomatic
            importsPast = isAutomatic && draft.connectionBackfill
            health = draft.health?.choice
        }

        /// The draft to write (`Drafts.buildFields`), its `space` where it goes.
        /// `personal`: your private space, once `newPersonalSpace` is made. A
        /// column in a space keeps no visibility of its own, so it is set first.
        public func written(personal: String?) -> TrackerDraft {
            var made = draft
            made.space = switch destination {
            case .repo: nil
            case .space(let uri): uri
            case .newPersonalSpace: personal
            }
            return made
        }

        /// The toast, over the page it opens (`madeWords`). A past that waits
        /// is brought in from the settings, by the name of the control there.
        public func made(_ name: String?) -> String {
            let name = name.flatMap { $0.isEmpty ? nil : $0 } ?? "Your tracker"
            guard deferredImport else { return "\(name) is ready." }
            let library = Library.libraryOf(substrate: draft.substrate?.rawValue, connection: draft.connection?.json)
            let control = library.map { Library.info($0).words.importLabel } ?? ConnectionWords.bringIn
            return "\(name) is ready. \(control) from its settings once you’re back online."
        }

        /// The same for one From Apple Health: `settled` is what was agreed,
        /// nil when it is made without a link, and `outcome` how that ended.
        public func made(_ name: String, settled: HealthChoice?, outcome: HealthOutcome, _ device: DeviceWord) -> String {
            guard let choice = settled ?? health, let preset = HealthPresets.preset(choice.preset) else { return made(name) }
            return HealthWords.ready(preset, tracker: name, choice: choice, outcome: outcome, device)
        }
    }

    public enum Create: Sendable, Hashable {
        /// One is being made.
        case busy
        /// The toast (an error one for a space offline), nothing written.
        case blocked(String, isError: Bool)
        case make(Plan)
    }

    /// `areas`: the ones it can be in (`TrackerForm.folderChoices`).
    public mutating func create(_ at: CreateTrackerStanding, areas offered: [FolderRef], system: UnitSystem, cal: JSCalendar) -> Create {
        guard !isCreating, !isMade else { return .busy }
        let blocker = createBlocker(at, cal: cal)
        guard blocker.isEmpty else { return .blocked(blocker, isError: false) }

        var destination = Plan.Destination.repo, ready = false
        if inSpace(at) {
            if let space = Drafts.nonBlank(spaceURI) ?? Drafts.nonBlank(at.personalSpace) {
                destination = .space(space)
            } else if at.online {
                destination = .newPersonalSpace
            } else {
                return .blocked(PrivateSpaceReady.offline, isError: true)
            }
        } else if Drafts.nonBlank(at.personalSpace) == nil, !TrackerForm.privateColumns(draft, system: system).isEmpty {
            if case .refused(let why) = PrivateSpaceReady(hasPersonal: false, online: at.online, supported: at.spacesSupported) {
                return .blocked(why, isError: true)
            }
            ready = true
        }

        let deferred = draft.connectionBackfill && draft.connection != nil && !at.online
        var made = draft
        made.visibility = switch picked(at) {
        case .public?: .public
        case .unlisted?: .unlisted
        case .space?, nil: nil
        }
        if deferred { made.connectionBackfill = false }
        let automatic = jsTruthy(draft.connection?.raw["collection"])
        let isAsked = destination == .repo && checkinsBlocked(at) == nil && !automatic
        let known = Set(offered.map(\.uri))
        isCreating = true
        return .make(Plan(destination: destination, readyPrivateSpace: ready, draft: made, deferredImport: deferred,
                          areas: areas.ids.filter(known.contains), newArea: TrackerSettingsDraft.areaName(newArea),
                          checkins: isAsked ? checkins.ids : [], isAutomatic: automatic))
    }

    /// It is made (the flow ends), or it couldn't be: the draft stays.
    public mutating func finished(made: Bool) {
        isCreating = false
        isMade = made
    }

    // MARK: - Words

    public static let onePageTitle = "Everything on one page"

    public var title: String {
        switch step {
        case .kind: "What do you want to track?"
        case .details: "The details"
        case .goal: "Want a goal?"
        case .who: "When, and who sees it"
        case .all: Self.onePageTitle
        }
    }

    public static let goalLede = "Optional. You can change it any time."

    /// Next's words, "Create Water" on the last step.
    public var primary: String {
        switch step {
        case .kind: return "Next"
        case .details: return "Next: goal"
        case .goal: return "Next: when and who"
        case .who, .all:
            let name = JSText.trim(draft.name)
            return name.isEmpty ? "Create it" : "Create \(name)"
        }
    }

    public static let creating = "Creating"
    /// "2 of 4"; nil on the one page.
    public var progress: String? { index.map { "\($0 + 1) of \(Self.order.count)" } }
    public static let progressName = "New tracker progress"
    public var onePageSwitch: String { isOnePage ? "Go step by step" : "Set everything on one page" }
    public static let cancel = "Cancel the new tracker"

    public var leaving: SettingsWords.Question {
        let name = JSText.trim(draft.name)
        return SettingsWords.Question(title: name.isEmpty ? "Leave without making it?" : "Leave without making \(name)?",
                                      detail: "What you've set up so far isn't kept.", keep: "Keep going", go: "Leave")
    }

    /// A row of the steps beside the form: a done one reads what was chosen
    /// and opens it again, one to come its hint, the current one nothing.
    public struct StepRow: Sendable, Hashable, Identifiable {
        public enum State: Sendable, Hashable { case done, current, todo }
        public let id: FormStep
        public let title: String
        public let state: State
        public let value: String?
    }

    public func rows(_ at: CreateTrackerStanding, viewer: UnitsViewer, now: Date, cal: JSCalendar, locale: Locale) -> [StepRow] {
        FormStep.allCases.enumerated().map { i, step in
            let state: StepRow.State = index.map { i < $0 ? .done : i == $0 ? .current : .todo } ?? .todo
            let done = state == .done ? TrackerForm.stepValue(step, draft, visibility: visibility(at), space: inSpace(at) ? "space" : nil,
                                                              viewer: viewer, now: now, cal: cal, locale: locale) : ""
            return StepRow(id: step, title: step.title, state: state, value: state == .current ? nil : done.isEmpty ? step.hint : done)
        }
    }
}

/// The ideas a typed query finds on the first step, from two characters.
/// Return takes the first.
public struct IdeaSearch: Sendable, Hashable {
    public static let label = "Search tracker ideas"
    public static let example = "Or search ideas: water, sleep, guitar"

    public let ideas: [OnboardingPreset]
    public let isShown: Bool

    public init(_ query: String, presets: [OnboardingPreset]) {
        ideas = TrackerForm.searchIdeas(query, presets)
        isShown = JSText.trim(query).utf16.count >= 2
    }

    public var heading: String { ideas.isEmpty ? "No ideas match. Pick a kind below." : "Ideas" }
    /// What VoiceOver hears as it is typed; `""` before it searches.
    public var said: String {
        !isShown ? "" : ideas.isEmpty ? "No ideas match" : "\(ideas.count) \(ideas.count == 1 ? "idea" : "ideas")"
    }
}
