// Start something together as a state machine
// (docs/ios/port/13-screens-social-you.md §8, §20;
// `src/screens/groups/NewChallenge.jsx`): what it counts, the rules, who it is
// for, then making it. The draft's own rules are `Groups`' (GroupsDraft); this
// holds the step, whether a problem is marked, what a press does, and the
// words around the form. Making it is the screen's, by the plan `submit` and
// `space(_:)` give it.
//
// A STEP STARTS UNMARKED. Its problems are marked once you press the button,
// and Create, which checks every step, goes back to the first one with a
// problem and marks it there.
//
// WHAT A CHOICE CLEARS. How it is won belongs to what it counts, and a target
// to its unit: a new source, tracker or kind clears both, a new measure the
// target.

import Foundation

public struct NewChallengeState: Sendable, Hashable {
    public private(set) var draft: ChallengeDraft
    /// The people picked, with the names the picker shows; the draft holds them
    /// as mentions.
    public private(set) var people: [PickedPerson]
    public private(set) var step: DraftStep = .what
    /// The button was pressed on this step: its problem shows.
    public private(set) var tried = false
    public private(set) var busy = false
    /// Made: the page is its end screen, and nothing here is asked again.
    public private(set) var made: ChallengeRef?

    /// `invitees`: the people a profile sent along. `group`: a group's page
    /// opened it, so it runs there.
    public init(invitees: [PersonRef] = [], group: String? = nil, myDid: String?, now: Date, cal: JSCalendar) {
        draft = Groups.emptyDraft(now: now, cal: cal)
        people = Self.seedInvitees(invitees, myDid: myDid)
        draft.invitees = Self.mentions(people)
        if let group, !group.isEmpty {
            draft.where = .group
            draft.group = group
        }
    }

    static func mentions(_ people: [PickedPerson]) -> [Mention] { people.map { Mention(did: $0.did, handle: $0.handle) } }

    /// `seedInvitees`: real DIDs with a name to show, not you, once each.
    public static func seedInvitees(_ people: [PersonRef], myDid: String?) -> [PickedPerson] {
        var seen = Set<String>()
        return people.compactMap { p in
            guard let did = p.did, isDid(did), did != myDid, !seen.contains(did) else { return nil }
            let handle = p.handle ?? "", name = p.name ?? ""
            guard !handle.isEmpty || !name.isEmpty else { return nil }
            seen.insert(did)
            return PickedPerson(did: did, handle: handle, displayName: name)
        }
    }

    /// `/^did:[a-z]+:[A-Za-z0-9._:%-]+$/`
    private static func isDid(_ s: String) -> Bool {
        let parts = s.utf8.split(separator: UInt8(ascii: ":"), maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].elementsEqual("did".utf8), !parts[1].isEmpty, !parts[2].isEmpty else { return false }
        return parts[1].allSatisfy { (0x61 ... 0x7A).contains($0) } && parts[2].allSatisfy { c in
            (0x61 ... 0x7A).contains(c) || (0x41 ... 0x5A).contains(c) || (0x30 ... 0x39).contains(c) || "._:%-".utf8.contains(c)
        }
    }

    // MARK: Editing

    public enum Edit: Sendable, Hashable {
        case source(DraftSource)
        case tracker(String)
        case kind(String)
        /// What an amount measures; `""` or nil for a unit typed freely.
        case measure(String?)
        case unit(String), scale(Double)
        case win(String), target(String)
        case name(String), start(String), end(String)
        case `where`(DraftWhere)
        /// A group of yours; `""` or nil for a new one.
        case group(String?)
        case groupName(String)
        case invitees([PickedPerson])
        case takePart(Bool)
    }

    public mutating func edit(_ edit: Edit) {
        switch edit {
        case .source(let source):
            draft.source = source
            startAgain()
        case .tracker(let uri):
            draft.trackerUri = uri
            startAgain()
        case .kind(let kind):
            draft.kind = kind
            startAgain()
        case .measure(let dimension):
            draft.dimension = dimension.flatMap { $0.isEmpty ? nil : $0 }
            draft.target = ""
        case .unit(let unit): draft.unit = unit
        case .scale(let scale): draft.scale = scale
        case .win(let win): draft.win = win
        case .target(let target): draft.target = target
        case .name(let name): draft.name = name
        case .start(let start): draft.start = start
        case .end(let end): draft.end = end
        case .where(let place): draft.where = place
        case .group(let uri): draft.group = uri.flatMap { $0.isEmpty ? nil : $0 }
        case .groupName(let name): draft.groupName = name
        case .invitees(let picked):
            people = picked
            draft.invitees = Self.mentions(picked)
        case .takePart(let take): draft.takePart = take
        }
    }

    private mutating func startAgain() {
        draft.win = nil
        draft.target = ""
    }

    // MARK: Moving

    /// What a press of the foot's button did.
    public enum Press: Sendable, Hashable {
        /// Nothing: it is being made, or it is made.
        case ignored
        /// Stays, marked: focus goes to this field.
        case fix(DraftField)
        /// Back on an earlier step with its problem marked.
        case back(to: DraftStep, DraftField)
        case next(DraftStep)
        /// Everything holds: make it (`busy` is on until `finished` or `stopped`).
        case create
    }

    /// The first problem on this step; on the last one, on any step.
    public func problem(trackers: [TrackerRef], now: Date, cal: JSCalendar, viewer: UnitsViewer, locale: Locale) -> DraftProblem? {
        Groups.draftProblem(draft, trackers: trackers, now: now, step: step == .who ? nil : step, cal: cal, viewer: viewer, locale: locale)
    }

    public mutating func submit(trackers: [TrackerRef], now: Date, cal: JSCalendar, viewer: UnitsViewer, locale: Locale) -> Press {
        guard !busy, made == nil else { return .ignored }
        if let problem = problem(trackers: trackers, now: now, cal: cal, viewer: viewer, locale: locale) {
            tried = true
            guard problem.step != step else { return .fix(problem.field) }
            step = problem.step
            return .back(to: problem.step, problem.field)
        }
        guard let next = Self.after(step) else {
            busy = true
            return .create
        }
        go(to: next)
        return .next(next)
    }

    /// Back, or an earlier step picked from the list.
    public mutating func back(to earlier: DraftStep? = nil) {
        guard made == nil, let target = earlier ?? Self.before(step), Self.index(target) < Self.index(step) else { return }
        go(to: target)
    }

    private mutating func go(to next: DraftStep) {
        step = next
        tried = false
    }

    static func index(_ step: DraftStep) -> Int { DraftStep.allCases.firstIndex(of: step) ?? 0 }
    static func after(_ step: DraftStep) -> DraftStep? { DraftStep.allCases.dropFirst(index(step) + 1).first }
    static func before(_ step: DraftStep) -> DraftStep? { DraftStep.allCases.prefix(index(step)).last }

    /// Where you are, "2 of 3".
    public var position: Int { Self.index(step) + 1 }

    /// Leaving loses something: it asks first.
    public var hasDraft: Bool { draft.source != nil && made == nil }

    // MARK: Making it

    /// Where it goes, before it is made.
    public enum Space: Sendable, Hashable {
        /// Your public repo.
        case yours
        /// A group of yours, these people added to it first.
        case group(String, adding: [String])
        case newGroup(name: String, members: [String])
        /// A space needs a connection: `offlineToast`, and nothing is made.
        case offline
    }

    /// `isNew`: it was to go into a new circle.
    public static func offlineToast(isNew: Bool) -> String { "\(isNew ? "Making a circle" : "Starting a challenge there") needs a connection." }

    public func space(online: Bool) -> Space {
        guard draft.where == .group else { return .yours }
        guard online else { return .offline }
        let people = draft.invitees.map(\.did)
        return draft.group.map { .group($0, adding: people) } ?? .newGroup(name: JSText.trim(draft.groupName), members: people)
    }

    /// How you take part in it once made.
    public enum Part: Sendable, Hashable {
        /// Your tracker counts it as it is.
        case bind(tracker: String)
        /// A tracker set up for it, in the challenge's colour (nil: none to give).
        case copy(color: String?)
    }

    /// Taking part in your own challenge needs a tracker: why it can't, when it
    /// would be a new one and the free limits leave no room for it (D-43).
    private func noRoom(_ t: TrackerRef?, _ room: LimitsRoom) -> String? {
        room.isFull && !Groups.bindsAsIs(t, draft, spaceOf: \.spaceURI) ? LimitsWords.trackersFull(room) : nil
    }

    /// nil when you don't, or can't. `challenge` as it was made.
    public func part(in challenge: ChallengeRef, trackers: [TrackerRef], room: LimitsRoom = LimitsRoom()) -> Part? {
        guard draft.takePart, noRoom(tracker(in: trackers), room) == nil else { return nil }
        if let t = tracker(in: trackers), Groups.bindsAsIs(t, draft, spaceOf: \.spaceURI), SpaceURI.sameRepo(t.spaceURI, challenge.spaceURI) {
            return .bind(tracker: t.uri)
        }
        let color = Groups.challengeColor(challenge, tracker: Groups.colorTrackerFor(challenge, tracker: nil, trackers: trackers))
        return .copy(color: color == TrackerLabel.grey.rawValue ? nil : color)
    }

    public mutating func finished(_ challenge: ChallengeRef) {
        busy = false
        made = challenge
    }

    /// It wasn't made: the draft stays to try again.
    public mutating func stopped() { busy = false }

    // MARK: Words

    public static let title = "Start something together"
    public static let cancelLabel = "Cancel starting something together"

    public static func stepTitle(_ step: DraftStep) -> String {
        switch step {
        case .what: "What it counts"
        case .rules: "The rules"
        case .who: "Who it’s for"
        }
    }

    /// The page's heading.
    public var heading: String {
        if let made { return "\(Analytics.truthyString(made.value["name"]) ?? "It") is ready" }
        return switch step {
        case .what: "What will it count?"
        case .rules: "How does it work?"
        case .who: "Who’s it for?"
        }
    }

    var trimmedName: String { JSText.trim(draft.name) }

    public var buttonLabel: String {
        switch step {
        case .what: "Next: the rules"
        case .rules: "Next: who it’s for"
        case .who: trimmedName.isEmpty ? "Create it" : "Create \(trimmedName)"
        }
    }

    public static let busyLabel = "Creating"

    /// The line over the button once it was pressed with something missing.
    public func footLine(trackers: [TrackerRef], now: Date, cal: JSCalendar, viewer: UnitsViewer, locale: Locale) -> String {
        tried ? problem(trackers: trackers, now: now, cal: cal, viewer: viewer, locale: locale)?.message ?? "" : ""
    }

    /// The sheet leaving opens while `hasDraft`.
    public var leaveTitle: String { Self.leaveTitle(trimmedName) }
    static func leaveTitle(_ name: String) -> String { name.isEmpty ? "Leave without making it?" : "Leave without making \(name)?" }
    public static let leaveLine = "What you’ve set up so far isn’t kept."
    public static let leaveKeep = "Keep going"
    public static let leaveGo = "Leave"
    public static let leaveClose = "Keep setting it up"

    // MARK: The steps

    public struct StepRow: Sendable, Hashable, Identifiable {
        public enum State: String, Sendable { case done, current, todo }

        public var id: DraftStep
        public var title: String
        public var state: State
        /// What was picked on a step behind you: "Run", or the rule.
        public var value: String?
        /// A tap goes back to it.
        public var opens: Bool

        public init(id: DraftStep, title: String, state: State, value: String?, opens: Bool) {
            self.id = id
            self.title = title
            self.state = state
            self.value = value
            self.opens = opens
        }
    }

    public func steps(trackers: [TrackerRef], words: DateWords, cal: JSCalendar, viewer: UnitsViewer) -> [StepRow] {
        let at = Self.index(step)
        return DraftStep.allCases.map { id in
            let i = Self.index(id)
            var value: String?
            if i < at {
                switch id {
                case .what:
                    value = Analytics.truthyString(tracker(in: trackers)?.value["name"]) ?? scratchKind?.title
                case .rules:
                    let rule = Groups.draftRule(draft, trackers: trackers, words: words, cal: cal, viewer: viewer)
                    value = rule.isEmpty ? nil : rule
                case .who: break
                }
            }
            return StepRow(id: id, title: Self.stepTitle(id), state: made != nil || i < at ? .done : i == at ? .current : .todo,
                           value: value, opens: made == nil && i < at)
        }
    }

    // MARK: What it counts

    /// The tracker it counts with, when it is built from one.
    public func tracker(in trackers: [TrackerRef]) -> TrackerRef? {
        guard draft.source == .tracker, let uri = draft.trackerUri else { return nil }
        return trackers.first { $0.uri == uri }
    }

    /// `sourceWords(t)`: what one of your trackers is, under its name, in New
    /// tracker's words and the unit you read it in ("An amount · km"); a
    /// workout in its distance's; one that fills itself in says so ("From
    /// another app · plays"), Books and Films where they are kept (D-31).
    public static func sourceWords(_ t: TrackerRef, viewer: UnitsViewer) -> String? {
        var draft = TrackerDraft()
        draft.substrate = t.substrate
        draft.inputMethod = t.tracker.inputMethod
        draft.connection = t.tracker.connection
        draft.config.entryMode = t.value["entryMode"]?.stringValue
        let kind = TrackerForm.kindOf(draft).flatMap(TrackerForm.kind)
        if let kind, kind.library != nil { return kind.sub }
        let holder = FigureHolder(t), distance = FigureOpts(field: .column("distance"))
        let measured = Figures.isMeasured(holder)
        let unit = if measured || !Workout.isWorkout(t) {
            JSText.trim(Figures.figureUnit(holder, viewer: viewer))
        } else {
            Figures.isMeasured(holder, distance) ? Figures.figureUnit(holder, distance, viewer: viewer) : ""
        }
        let words = [kind?.title ?? "", unit, t.spaceURI != nil ? "A private space" : ""]
            .filter { !$0.isEmpty }
        return words.isEmpty ? nil : words.joined(separator: " · ")
    }

    public var scratchKind: ScratchKind? { draft.kind.flatMap { id in Groups.scratchKinds.first { $0.id == id } } }

    /// What Something new asks beside its kind.
    public struct Measure: Sendable, Hashable {
        /// Only an amount measures: the Measures select shows.
        public var measures: Bool
        /// What it measures; nil for a unit typed freely.
        public var dimension: MeasureDimension?
        /// The unit field shows (an amount or a count, not measured).
        public var unit: Bool
        public var placeholder: String
        /// How precise shows (an amount, not measured).
        public var precision: Bool
        /// The typed unit is one the app knows. Taking it is
        /// `edit(.measure(offer))`, with focus to Measures.
        public var offer: MeasureDimension?

        public init(measures: Bool, dimension: MeasureDimension?, unit: Bool, placeholder: String, precision: Bool, offer: MeasureDimension?) {
            self.measures = measures
            self.dimension = dimension
            self.unit = unit
            self.placeholder = placeholder
            self.precision = precision
            self.offer = offer
        }
    }

    public var measure: Measure {
        let amount = scratchKind?.inputMethod == .value
        let dimension = amount ? draft.dimension.flatMap(MeasureDimension.init(rawValue:)) : nil
        let unit = dimension == nil && (amount || scratchKind?.inputMethod == .counter)
        return Measure(measures: amount, dimension: dimension, unit: unit, placeholder: amount ? "km, pages, kg" : "glasses, push-ups",
                       precision: amount && dimension == nil, offer: amount && dimension == nil ? Units.recogniseUnit(draft.unit)?.dimension : nil)
    }

    // MARK: The rules

    /// The target's field: "Target, in hours", and the unit after it.
    public static func targetField(_ metric: DraftMetric?, viewer: UnitsViewer) -> (label: String, unit: String) {
        switch Groups.targetKind(metric) {
        case .hours: ("Target, in hours", "h")
        case .count:
            // A workout's count reads in its sport's nouns.
            ("Target", metric?.substrate == .dataset ? sport(metric)?.plural ?? "rows" : "entries")
        case .amount: ("Target", Groups.metricTarget(metric, viewer: viewer).unit)
        }
    }

    /// A workout's sport.
    private static func sport(_ metric: DraftMetric?) -> Workout.Sport? {
        var holder: JSONObject = [:]
        holder["entryMode"] = metric?.entryMode.map(JSONValue.string)
        holder["sport"] = metric?.sport.map(JSONValue.string)
        return Workout.sportOf(WorkoutSubject(jsObject: holder))
    }

    /// In place of How it's won, for a project.
    public static let onlyWay = "The most steps done wins."

    // MARK: Who it's for

    public struct Who: Sendable, Hashable {
        /// Who can see it, under the choice.
        public var privacy: String
        public var pickerLabel: String
        public var pickerVerb: String
        public var pickerHint: String
        /// In place of the picker, where nobody is added; nil: the picker shows.
        public var everyone: String?
        public var takePart: String
        /// Said while it is ticked.
        public var takePartLine: String
        /// Why it can't be ticked.
        public var takePartRefusal: String?

        public init(privacy: String, pickerLabel: String, pickerVerb: String, pickerHint: String, everyone: String? = nil, takePart: String,
                    takePartLine: String, takePartRefusal: String? = nil) {
            self.privacy = privacy
            self.pickerLabel = pickerLabel
            self.pickerVerb = pickerVerb
            self.pickerHint = pickerHint
            self.everyone = everyone
            self.takePart = takePart
            self.takePartLine = takePartLine
            self.takePartRefusal = takePartRefusal
        }
    }

    /// In an Atmosphere Group, whose members are the group's to change: its
    /// page invites people.
    public static let everyone = "Everyone in the group can open it and join."

    /// `inAtGroup`: the group chosen is an Atmosphere Group. `room`: what the
    /// free limits leave.
    public func who(trackers: [TrackerRef], inAtGroup: Bool = false, room: LimitsRoom = LimitsRoom()) -> Who {
        let t = tracker(in: trackers), group = draft.where == .group
        let leaves = Groups.setupLeaves(t, draft, spaceOf: \.spaceURI)
        let setup = Analytics.truthyString(t?.value["name"]) ?? "your tracker"
        let take = Groups.takePartWords(t, draft, spaceOf: \.spaceURI)
        return Who(
            privacy: group
                ? leaves ? "Only members can open it, and they see how \(setup) is set up." : "Only members can open it."
                : leaves ? "The challenge, its board and who joined are public, and so is how \(setup) is set up."
                : "The challenge, its board and who joined are public.",
            pickerLabel: group ? "Add people" : "Invite people", pickerVerb: group ? "Add" : "Invite",
            pickerHint: group ? "They become members of the circle."
                : "Only the people you invite, and you, count on the board. Leave it empty to let anyone join.",
            everyone: group && inAtGroup ? Self.everyone : nil, takePart: take.label, takePartLine: draft.takePart ? take.description : "",
            takePartRefusal: noRoom(t, room))
    }

    // MARK: How it will look

    /// Its row as Groups and challenges will show it; nil until it has a name.
    public struct Preview: Sendable, Hashable {
        public var title: String
        public var rule: String
        public var color: String
        /// The fields as they would be written.
        public var value: ChallengeValue
        /// The tracker whose glyph a streak wears: the one that counts it as it is.
        public var counted: TrackerRef?

        public init(title: String, rule: String, color: String, value: ChallengeValue, counted: TrackerRef?) {
            self.title = title
            self.rule = rule
            self.color = color
            self.value = value
            self.counted = counted
        }
    }

    public static let previewEmpty = "Pick what it counts and give it a name to see it here."

    public func preview(trackers: [TrackerRef], words: DateWords, cal: JSCalendar, viewer: UnitsViewer) -> Preview? {
        guard !trimmedName.isEmpty,
              let fields = Groups.challengeFields(draft, trackers: trackers, viewer: viewer, locale: words.locale) else { return nil }
        let t = tracker(in: trackers)
        let shown = ChallengeRef(uri: "draft", rkey: "", collection: TrackerCollection.challenge.nsid, value: fields.json)
        return Preview(title: trimmedName, rule: Groups.draftRule(draft, trackers: trackers, words: words, cal: cal, viewer: viewer),
                       color: Groups.challengeColor(shown, tracker: t), value: fields.asValue,
                       counted: draft.takePart && Groups.bindsAsIs(t, draft, spaceOf: \.spaceURI) ? t : nil)
    }

    // MARK: Made

    /// The end screen: what to do next.
    public struct End: Sendable, Hashable {
        public var line: String
        /// The main button; in a group it opens the challenge, else it opens
        /// the post, which needs a connection.
        public var main: String
        public var shares: Bool

        public init(line: String, main: String, shares: Bool) {
            self.line = line
            self.main = main
            self.shares = shares
        }
    }

    public static let openLabel = "Open it"
    public static let shareOffline = "Sharing to Bluesky needs a connection."

    /// nil until it is made.
    public var end: End? {
        guard let made else { return nil }
        if made.spaceURI != nil { return End(line: "Its members can open it now.", main: "Open the challenge", shares: false) }
        return draft.invitees.isEmpty
            ? End(line: "Share it to Bluesky so people can find it.", main: "Share to Bluesky", shares: true)
            : End(line: "Post the invite so they hear about it. It mentions them on Bluesky.", main: "Write the invite post", shares: true)
    }
}
