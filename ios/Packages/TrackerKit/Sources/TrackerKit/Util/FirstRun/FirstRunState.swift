// First run, between its first question and Finish
// (docs/ios/port/11-screens-home-checkin.md §9, 25 §3.1;
// `src/screens/onboarding/FirstRun.jsx`, `ProfileStep.jsx`): the steps, what
// was picked and typed on each, and what a retry must not make twice. `FirstRun`,
// `FirstRunIdeas` and `FirstRunProfile` have the rules; the view model reads
// Bluesky, writes, and moves on.
//
// Everything asked lives here, so Back and Next never lose an answer.
//
// Finish writes, in this order: the profile (`profileWords`), a tracker for
// each of `toMake` (telling `made`), the areas (telling `madeArea`), the
// check-ins (`plan`, `uris`) and this device's times, then that onboarding is
// done. One that fails keeps what it made: the next press starts after it.

import Foundation

public struct FirstRunState: Sendable {
    public enum Step: String, Sendable, Hashable, CaseIterable {
        case ideas
        /// Only where Apple Health can fill a pick in.
        case health
        /// The profile, and a pending invite.
        case you
        case setup
    }

    /// The button that ends it.
    public enum Way: Sendable, Hashable {
        case checkin
        /// Not now, or Done.
        case home
        case skip
    }

    /// Where asking for the Bluesky profile has got to.
    public enum Lookup: Sendable, Hashable {
        case pending
        /// Asked again after it failed.
        case checking
        case answered(ProfileProbe)
    }

    /// The store and this device, as they are now.
    public struct Reading: Sendable {
        public var trackers: [TrackerRef]
        public var checkins: CheckinsValue?
        public var devices: CheckinDeviceLookup
        /// `TrackerStore.defaultVisibility`.
        public var defaultVisibility: TrackerVisibility
        /// The account has a profile of its own in this app.
        public var hasProfile: Bool
        /// Its Bluesky name and handle, as the session has them.
        public var sessionName: String
        public var sessionHandle: String
        public var referrer: PendingReferrer?
        public var hasHealth: Bool
        /// What the free limits leave (`TrackerStore.room`, D-43).
        public var room: LimitsRoom
        /// Private spaces work on this account (`SpaceStore.supported`).
        public var spaces: Bool

        public init(trackers: [TrackerRef] = [], checkins: CheckinsValue? = nil, devices: CheckinDeviceLookup = .map([:]),
                    defaultVisibility: TrackerVisibility = .public, hasProfile: Bool = false, sessionName: String = "",
                    sessionHandle: String = "", referrer: PendingReferrer? = nil, hasHealth: Bool = false,
                    room: LimitsRoom = LimitsRoom(), spaces: Bool = false) {
            self.trackers = trackers
            self.checkins = checkins
            self.devices = devices
            self.defaultVisibility = defaultVisibility
            self.hasProfile = hasProfile
            self.sessionName = sessionName
            self.sessionHandle = sessionHandle
            self.referrer = referrer
            self.hasHealth = hasHealth
            self.room = room
            self.spaces = spaces
        }
    }

    public static let skipTitle = "Skip setting up?"
    public static let skipDetail = "Your picks won’t be saved. You can set up later from Settings."
    public static let failedWords = "Couldn’t finish setting up. Your picks are still here, so try again."
    /// `PRIVATE_SPACE_OFFLINE`: a pick is kept in a private space, which isn't
    /// made yet, and there is no connection to make it over.
    public static let privateSpaceOffline = "You're offline. A private space is made the first time you use one, "
        + "so try again when you're back."

    /// Where what the account's other apps suggest sits among the ideas.
    public enum SuggestionPlace: Sendable, Hashable {
        case top
        /// Under the chips: it came once picking had begun, so nothing moves
        /// under a finger.
        case below
    }

    public private(set) var step = Step.ideas
    /// The page it ends on: the link a new account arrived at, else Home.
    public let landing: String

    /// Ideas picked, by id, in order.
    public private(set) var picked: [String] = []
    /// The ones typed, which join the page's chips.
    public private(set) var custom: [FirstRunIdea] = []
    /// What the account's other apps suggest (D-45), kept as first offered,
    /// so a pick never drops out from under Finish when its tracker lands.
    private var offered: [FirstRunIdea] = []
    public private(set) var suggestionsAt = SuggestionPlace.top
    /// "Show 2 more" was pressed.
    private var showsAllSuggestions = false
    /// What is still in "Something else?".
    public private(set) var typed = ""
    /// "You already track Water."
    public private(set) var notice = ""
    /// The picks Apple Health fills in.
    private var filledIds: Set<String> = []

    /// How the profile starts, once Bluesky has one.
    public private(set) var start = ProfileStart.sync
    /// The editor's name and bio.
    public private(set) var profile = ProfileWords()
    /// A picture was chosen; the view model holds it.
    public private(set) var hasPicture = false
    /// What was typed there, rather than filled in: starting fresh writes only
    /// that.
    private var typedProfile = ProfileTyped()
    /// Typed or filled in, so the session's name no longer replaces it.
    private var nameSet = false
    public private(set) var lookup = Lookup.pending
    private var lookupRun = 0
    /// The invite stays on its page once it is answered.
    public private(set) var referrer: PendingReferrer?
    private var sawYou = false

    /// The two boxes: the account's check-ins, until one is touched.
    public private(set) var times: StartTimes
    private var timesTouched = false
    private var chosenVisibility: [String: IdeaVisibility] = [:]

    public private(set) var busy: Way?
    /// "Skip setting up?" is up.
    public private(set) var asksToSkip = false
    /// Next was pressed with nothing picked, or more than there is room for.
    private var tried = false
    /// How often a way to finish was stopped for want of an answer
    /// (`stillToPick`), so the page can go to the first each time.
    public private(set) var stops = 0

    private var madeUris: [String: String] = [:]
    /// The areas a Finish has made or extended: the template's id, the
    /// folder's URI.
    public private(set) var madeAreas: [String: String] = [:]

    private var reading: Reading
    private var index = FirstRunIdeas.ideaIndex()

    /// - Parameter path: the address it opened on, with its query. A replay
    ///   ends on Home whatever that is.
    public init(_ r: Reading, path: String?, store: OnboardingFacts) {
        landing = Onboarding.looksFirstRun(store) ? AuthWords.returnPathFor(path) : Paths.homePath
        reading = r
        times = FirstRun.startTimes(r.checkins, deviceFor: r.devices)
        update(r)
    }

    /// The store or the device moved on.
    public mutating func update(_ r: Reading) {
        reading = r
        if !timesTouched { times = FirstRun.startTimes(r.checkins, deviceFor: r.devices) }
        if !nameSet { profile.displayName = r.sessionName }
        referrer = referrer ?? r.referrer.flatMap { $0.did.isEmpty ? nil : $0 }
    }

    // MARK: - The steps

    /// The ones it has now. A step stays while it is up; the profile's stays
    /// for good once seen, as Finish itself writes a profile.
    public var steps: [Step] {
        Step.allCases.filter { s in
            switch s {
            case .ideas, .setup: true
            case .health: step == .health || !healthIdeas.isEmpty
            case .you: asksProfile || referrer != nil || sawYou
            }
        }
    }

    private var place: Int { steps.firstIndex(of: step) ?? 0 }
    /// "1 of 3".
    public var count: String { "\(place + 1) of \(steps.count)" }
    public var canGoBack: Bool { place > 0 }

    /// Next was pressed: false when the page stays, with nothing picked.
    public mutating func next() -> Bool {
        if step == .ideas {
            // Words still in the field count as a pick.
            if !JSText.trim(typed).isEmpty { add() }
            if ideas.isEmpty || over != nil {
                tried = true
                return false
            }
        }
        go(by: 1)
        return true
    }

    public mutating func back() { go(by: -1) }

    private mutating func go(by n: Int) {
        let steps = steps
        guard busy == nil, steps.indices.contains(place + n) else { return }
        step = steps[place + n]
        if step == .you { sawYou = true }
    }

    // MARK: - What to keep track of

    /// What is picked, in the order it was.
    public var ideas: [FirstRunIdea] { picked.compactMap { index[$0] } }

    public func isPicked(_ i: FirstRunIdea) -> Bool { picked.contains { JSText.utf8Equal($0, i.id) } }

    /// A replay's chip for something the account has: "tracking", and held.
    public func isTracked(_ i: FirstRunIdea) -> Bool { uri(tracking: i) != nil }
    private func uri(tracking i: FirstRunIdea) -> String? { FirstRun.alreadyTracking(i, reading.trackers)?.uri }

    public mutating func pick(_ i: FirstRunIdea, _ on: Bool) {
        // More than there is room for stays said until enough are put back.
        defer { if over == nil { tried = false } }
        guard on != isPicked(i) else { return }
        if on {
            picked.append(i.id)
        } else {
            picked.removeAll { JSText.utf8Equal($0, i.id) }
            filledIds.remove(i.id)
        }
    }

    public mutating func type(_ text: String) {
        typed = text
        notice = ""
    }

    /// Add, and the keyboard's Done: the words press the chip they name, else
    /// make a yes or no of their own.
    public mutating func add() {
        guard let idea = FirstRunIdeas.findIdea(typed, index) ?? FirstRunIdeas.customIdea(typed) else { return }
        if isTracked(idea) {
            notice = "You already track \(idea.label)."
            return
        }
        if index[idea.id] == nil {
            custom.append(idea)
            reindex()
        }
        pick(idea, true)
        type("")
    }

    /// A typed one takes the shape its words suggest in place of a yes or no
    /// (22 §11.2); its place and its pick stay.
    public mutating func shape(_ idea: FirstRunIdea) {
        guard let i = custom.firstIndex(where: { JSText.utf8Equal($0.id, idea.id) }) else { return }
        custom[i] = idea
        reindex()
    }

    private mutating func reindex() { index = FirstRunIdeas.ideaIndex(custom, lead: offered) }

    // MARK: - From your other apps (D-45)

    /// What was found, placed once, when it arrives: over the ideas, or under
    /// them when picking has begun.
    public mutating func suggest(_ ideas: [FirstRunIdea]) {
        guard offered.isEmpty, !ideas.isEmpty else { return }
        let begun = step == .ideas && (!picked.isEmpty || !JSText.trim(typed).isEmpty)
        suggestionsAt = begun ? .below : .top
        offered = ideas
        reindex()
    }

    /// The ones to offer: less what a tracker already counts.
    public var suggestions: [FirstRunIdea] { offered.filter { !isTracked($0) } }
    /// Three, and any picked one past them, until the rest are asked for.
    public var shownSuggestions: (shown: [FirstRunIdea], hidden: Int) {
        AppSuggestions.shown(suggestions, all: showsAllSuggestions, picked: picked)
    }

    public mutating func showAllSuggestions() { showsAllSuggestions = true }

    /// The chips the step opens on, less what a suggestion offers under the
    /// same name: "Books" is offered once, by the app that has the books.
    public var topIdeas: [FirstRunIdea] {
        let suggestions = suggestions
        guard !suggestions.isEmpty else { return FirstRunIdeas.ideas }
        return FirstRunIdeas.ideas.filter { idea in !suggestions.contains { AppSuggestions.sameLabel($0, idea) } }
    }

    /// More ideas, less what a suggestion offers under the same name: "Songs
    /// played" is offered once, by the app that has the plays.
    public func moreIdeas(_ groups: [IdeaGroup]) -> [IdeaGroup] {
        let suggestions = suggestions
        guard !suggestions.isEmpty else { return groups }
        return groups.compactMap { group in
            let ideas = group.ideas.filter { idea in !suggestions.contains { AppSuggestions.sameLabel($0, idea) } }
            return ideas.isEmpty ? nil : IdeaGroup(id: group.id, label: group.label, emoji: group.emoji, ideas: ideas)
        }
    }

    /// How far back the picked ones start; empty with none.
    public var pastLine: String { AppSuggestions.pastLine(ideas.filter { !isTracked($0) }) }

    /// The status line under them, empty until Next found nothing, or more than
    /// there is room for (D-43).
    public var pickNote: String {
        guard tried else { return "" }
        return ideas.isEmpty ? "Pick one or more to go on, or skip for now." : over ?? ""
    }
    /// More new ones than the free limits leave room for.
    private var over: String? { LimitsWords.over(ideas.count { !isTracked($0) }, reading.room) }
    /// "4 picked".
    public var pickedWords: String { FirstRun.pickedWords(ideas.count) }

    // MARK: - Apple Health (25 §3.1)

    /// The picks Apple Health could fill in, each with what it reads. None
    /// ticked to start.
    public var healthIdeas: [(idea: FirstRunIdea, preset: HealthPreset)] {
        guard reading.hasHealth else { return [] }
        return ideas.compactMap { i in
            // One that Finish has made is still what it was picked as.
            guard i.id.hasPrefix("idea:"), let preset = HealthPresets.firstRun(ideaKey: String(i.id.dropFirst(5))),
                  !isTracked(i) || madeUris[i.id] != nil else { return nil }
            return (i, preset)
        }
    }

    public func isFilled(_ i: FirstRunIdea) -> Bool { filledIds.contains(i.id) }

    public mutating func fill(_ i: FirstRunIdea, _ on: Bool) {
        if on { filledIds.insert(i.id) } else { filledIds.remove(i.id) }
    }

    /// The ticked ones: what `HealthLinkFlow.firstRun` asks for, and the
    /// trackers that start linked.
    public var filled: [(idea: FirstRunIdea, preset: HealthPreset)] { healthIdeas.filter { filledIds.contains($0.idea.id) } }

    // MARK: - How friends see you

    /// The profile is asked for; else the step is the invite alone.
    public var asksProfile: Bool { !reading.hasProfile }
    public var youTitle: String { asksProfile ? "How friends see you" : "An invite" }

    /// The Bluesky profile, once found.
    public var bluesky: JSONObject? {
        guard case .answered(let probe) = lookup, probe.status == .found else { return nil }
        return probe.record
    }

    /// Asks when there is something to ask: on appearing, once the store is
    /// ready, when the connection is back and on Try again. Hand the number
    /// back with the answer.
    public mutating func startLookup(ready: Bool, online: Bool) -> Int? {
        guard ready else { return nil }
        if case .answered(let probe) = lookup {
            guard probe.status == .failed, online else { return nil }
            lookup = .checking
        }
        lookupRun += 1
        return lookupRun
    }

    /// The answer, unless it was asked again since.
    public mutating func looked(_ run: Int, _ probe: ProfileProbe) {
        if run == lookupRun { lookup = .answered(probe) }
    }

    public var isLooking: Bool { lookup == .pending || lookup == .checking }

    /// Why Bluesky's profile isn't offered; nil while nothing went wrong.
    public func lookupFailure(online: Bool) -> String? {
        guard lookup == .answered(.failed) else { return nil }
        return (online ? "Couldn’t check for your Bluesky profile." : "You’re offline, so your Bluesky profile can’t be checked.")
            + " What you type here is saved, and anything you leave blank still comes from Bluesky."
    }

    /// The name, bio and picture can be typed: with no Bluesky profile to use,
    /// or not using it.
    public var isEditing: Bool { asksProfile && lookup != .pending && (bluesky == nil || start != .sync) }

    /// The name on the Bluesky card.
    public var blueskyName: String {
        [Connections.text(bluesky?["displayName"]), reading.sessionName].first { !$0.isEmpty } ?? reading.sessionHandle
    }

    /// Starting fresh, a blank name falls back to Bluesky's, so the field says
    /// which.
    public var namePlaceholder: String { bluesky != nil && start == .fresh ? blueskyName : "" }

    public mutating func choose(_ how: ProfileStart) {
        start = how
        hasPicture = false
        switch how {
        case .sync: break
        case .import:
            guard let bluesky else { return }
            let name = Connections.text(bluesky["displayName"])
            setProfile(ProfileWords(displayName: name.isEmpty ? reading.sessionName : name,
                                    description: Connections.text(bluesky["description"])))
        case .fresh:
            setProfile(ProfileWords())
            typedProfile = ProfileTyped()
        }
    }

    private mutating func setProfile(_ words: ProfileWords) {
        profile = words
        nameSet = true
    }

    public mutating func type(name: String) {
        profile.displayName = name
        typedProfile.name = true
        nameSet = true
    }

    public mutating func type(bio: String) {
        profile.description = bio
        typedProfile.bio = true
    }

    /// A picture was picked, or taken back.
    public mutating func setPicture(_ on: Bool) { hasPicture = on }

    /// The step's privacy sentence; nil when it has nothing to say. `invite`
    /// is whether a yes to it can still be given, or was.
    public func youPrivacy(invite: Bool) -> String? {
        guard asksProfile else { return invite ? Referrals.invitePublic : nil }
        return invite
            ? "Your profile is public, like a Bluesky profile, and a yes to the invite is a public record that names who invited you."
            : "Your profile is public, like a Bluesky profile."
    }

    /// Finish's first write: what is filled in, blanks left alone. nil writes
    /// no profile.
    public var profileWrite: (start: ProfileStart, words: ProfileWords)? {
        guard asksProfile else { return nil }
        let how = bluesky == nil ? .fresh : start
        return how == .sync ? nil : (how, FirstRunProfile.profileWrite(how, draft: profile, typed: typedProfile))
    }

    // MARK: - When, and who can see it

    public mutating func setTime(_ slot: IdeaSlot, _ to: StartTimes.Slot) {
        times[slot] = to
        timesTouched = true
    }

    /// Which check-in asks what.
    public var plan: CheckinPlan {
        FirstRun.planCheckins(ideas, times: times, healthFilled: Set(filled.map(\.idea.id)), inSpace: Set(ideas.filter(isApart).map(\.id)))
    }

    /// Kept in a private space: one chosen for it here, or one a replay
    /// already keeps in one. No check-in asks about it.
    private func isApart(_ i: FirstRunIdea) -> Bool {
        uri(tracking: i).map(SpaceURI.isSpace) ?? (visibility(of: i) == .space)
    }
    /// "All four join the evening check-in. You can move any of them later."
    public var joinSentence: String { FirstRun.joinSentence(plan) }
    /// What others see of the check-ins it makes or adds to; empty with none.
    public var checkinsLine: String { FirstRun.checkinsLine(plan) }
    /// Why Books and Films have no private space among their choices.
    public var libraryLockLine: String { FirstRun.libraryLockLine(ideas, spaces: reading.spaces) }

    /// How many each check-in will ask, for "4 questions, about a minute": a
    /// replay's asks what it already did too.
    public var counts: [IdeaSlot: Int] {
        FirstRun.plannedCounts(plan, uris: trackedUris, config: reading.checkins)
    }

    /// Who can see it: what was picked, else what an ordinary one starts as;
    /// nil for a health one nobody has picked for (D-35). One Apple Health
    /// fills in is a health one whatever it is called.
    public func visibility(of i: FirstRunIdea) -> IdeaVisibility? {
        let chosen = chosenVisibility[i.id]
        if chosen == nil, filled.contains(where: { JSText.utf8Equal($0.idea.id, i.id) }) { return nil }
        return FirstRun.visibility(for: i, choice: chosen, accountDefault: reading.defaultVisibility, spaces: reading.spaces)
    }

    /// Its menu: a private space where spaces work, never for Books or Films.
    public func whoChoices(_ i: FirstRunIdea) -> [IdeaVisibility] { FirstRun.whoChoices(i, spaces: reading.spaces) }

    /// A private space is offered on one row or more: `FirstRun.spaceMeans`
    /// and `SpaceCopy.notEncrypted` go over the list.
    public var offersSpace: Bool { ideas.contains { whoChoices($0).contains(.space) } }

    /// Something Finish will make goes in the private space, which has to be
    /// there first.
    public var needsPrivateSpace: Bool { toMake.contains { visibility(of: $0) == .space } }

    /// `stillToPick`: the picks it can't finish without an answer for. One a
    /// replay tracks, or a Finish has made, isn't asked.
    public var stillToPick: [FirstRunIdea] { toMake.filter { visibility(of: $0) == nil } }

    /// The status line under them, empty until one of the ways to finish was
    /// stopped: "Pick who can see Sleep and Mood to go on."
    public var whoNote: String { stops > 0 ? HealthData.pickEachWords(stillToPick.map(\.label)) : "" }

    public mutating func setVisibility(_ i: FirstRunIdea, _ to: IdeaVisibility) { chosenVisibility[i.id] = to }

    // MARK: - Finishing

    /// A button that ends it was pressed; false while another is still at it,
    /// and to finish without an answer it needs (`whoNote`).
    public mutating func begin(_ way: Way) -> Bool {
        guard busy == nil else { return false }
        if way != .skip, !stillToPick.isEmpty {
            stops += 1
            return false
        }
        busy = way
        return true
    }

    /// It didn’t finish: `failedWords`, and everything stays.
    public mutating func failed() { busy = nil }

    /// It stopped before writing anything, and said why: everything stays, and
    /// a pick that lost its private space is asked for again.
    public mutating func stopped() {
        busy = nil
        if !stillToPick.isEmpty { stops += 1 }
    }

    /// Skip was pressed: true to skip at once (`begin(.skip)`). With something
    /// to lose it asks first.
    public mutating func skip() -> Bool {
        guard busy == nil else { return false }
        asksToSkip = !picked.isEmpty || !JSText.trim(typed).isEmpty || typedProfile.name || typedProfile.bio || hasPicture
        return !asksToSkip
    }

    /// Skip or Keep going, on the question.
    public mutating func answerSkip() { asksToSkip = false }

    /// The picks still without a tracker.
    public var toMake: [FirstRunIdea] {
        let have = uris
        return ideas.filter { have[$0.id] == nil }
    }

    /// Each pick's tracker: the one Finish made, else the one a replay had.
    public var uris: [String: String] { trackedUris.merging(madeUris) { $1 } }

    private var trackedUris: [String: String] {
        Dictionary(ideas.compactMap { i in uri(tracking: i).map { (i.id, $0) } }) { a, _ in a }
    }

    public mutating func made(_ i: FirstRunIdea, uri: String) { madeUris[i.id] = uri }
    public mutating func madeArea(_ template: String, uri: String) { madeAreas[template] = uri }
}
