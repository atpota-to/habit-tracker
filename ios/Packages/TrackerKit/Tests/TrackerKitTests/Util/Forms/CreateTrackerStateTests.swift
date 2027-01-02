// CreateTrackerState against `src/screens/create/NewTracker.jsx`,
// `src/hooks/useCreateTracker.js` and `useTrackerDraft.js`: the vectors of
// scripts/check-tracker-models.mjs' "hooks · useTrackerDraft" and
// docs/ios/port/12-screens-trackers.md §11.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CreateTrackerStateTests {
    typealias F = FormsFixture

    static func at(visibility: TrackerVisibility = .public, engagement: String = "everyone", online: Bool = true, spaces: Bool = true,
                   personal: String? = StoreVectors.personal, groups: [SelectOption] = [SelectOption(StoreVectors.group, "Crew km")],
                   part: String? = StoreVectors.personal) -> CreateTrackerStanding {
        CreateTrackerStanding(defaultVisibility: visibility, defaultEngagement: engagement, online: online, spacesSupported: spaces,
                              personalSpace: personal, groups: groups, myDid: StoreVectors.me, partSpace: part)
    }

    static func fresh(_ kind: String? = nil, inPersonal: Bool = false, step: NewTrackerStep = .kind) -> CreateTrackerState {
        CreateTrackerState(kind: kind, inPersonal: inPersonal, step: step, viewer: F.metric)
    }

    /// Named, with an emoji (D-37), on the last step.
    static func ready(_ kind: KindID = .amount, name: String = "Run") -> CreateTrackerState {
        var s = fresh()
        s.draft = F.pick(kind)
        s.draft.name = name
        if TrackerGlyph.emoji(of: s.draft.icon).isEmpty { s.draft.icon = "🎯" }
        for _ in 0 ..< 3 { _ = s.press(at(), cal: F.cal) }
        return s
    }

    static func create(_ s: inout CreateTrackerState, _ at: CreateTrackerStanding = at()) -> CreateTrackerState.Create {
        s.create(at, areas: [TrackerSettingsDraftTests.area, TrackerSettingsDraftTests.home], system: .metric, cal: F.cal)
    }

    static func plan(_ s: inout CreateTrackerState, _ at: CreateTrackerStanding = at()) -> CreateTrackerState.Plan? {
        if case .make(let plan) = create(&s, at) { plan } else { nil }
    }

    // MARK: - The steps

    @Test func stepByStep() {
        var s = Self.fresh()
        #expect(s.title == "What do you want to track?" && s.primary == "Next" && s.progress == "1 of 4" && !s.isLast)
        #expect(s.blocker(Self.at(), cal: F.cal) == "Pick a kind to continue")
        #expect(s.press(Self.at(), cal: F.cal) == .stopped(.kind) && s.tried)
        s.draft = F.pick(.amount)
        #expect(s.press(Self.at(), cal: F.cal) == .moved(.details) && !s.tried)
        #expect(s.title == "The details" && s.primary == "Next: goal" && s.progress == "2 of 4")
        #expect(s.press(Self.at(), cal: F.cal) == .stopped(.name))
        s.draft.name = " Water "
        // Named, with no emoji yet (D-37): the button says what is next, and
        // a press opens the picker.
        #expect(s.needsEmoji(Self.at(), cal: F.cal) && s.primary(Self.at(), cal: F.cal) == "Pick an emoji" && s.primary == "Next: goal")
        #expect(s.blocker(Self.at(), cal: F.cal) == "Pick an emoji to continue")
        #expect(s.press(Self.at(), cal: F.cal) == .stopped(.emoji) && s.tried)
        s.draft.icon = "PenLine"
        #expect(s.press(Self.at(), cal: F.cal) == .stopped(.emoji), "a legacy icon name is no emoji")
        s.draft.icon = "💧"
        #expect(!s.needsEmoji(Self.at(), cal: F.cal) && s.primary(Self.at(), cal: F.cal) == "Next: goal")
        #expect(s.press(Self.at(), cal: F.cal) == .moved(.goal))
        #expect(s.title == "Want a goal?" && s.primary == "Next: when and who")
        #expect(s.press(Self.at(), cal: F.cal) == .moved(.who))
        #expect(s.title == "When, and who sees it" && s.primary == "Create Water" && s.isLast && s.progress == "4 of 4")
        #expect(s.press(Self.at(), cal: F.cal) == .create && s.step == .who)
        for step in [NewTrackerStep.goal, .details, .kind, .kind] {
            s.back()
            #expect(s.step == step)
        }
    }

    @Test func aWorkoutsSport() {
        var s = Self.fresh()
        s.draft = F.pick(.workout)
        #expect(s.needsSport && !s.isReady && s.blocker(Self.at(), cal: F.cal) == "Pick a sport to continue")
        #expect(s.press(Self.at(), cal: F.cal) == .stopped(.sport))
        s.draft = TrackerForm.pickSport(s.draft, "run", system: .metric)
        #expect(!s.needsSport && s.isReady && s.draft.name == "Running")
        #expect(s.press(Self.at(), cal: F.cal) == .moved(.details))
    }

    @Test func anotherAppsSource() {
        var s = Self.fresh("auto", step: .details)
        #expect(TrackerForm.kindOf(s.draft) == .auto)
        #expect(s.press(Self.at(), cal: F.cal) == .stopped(.source))
        s.draft.connection = ConnectionConfig(raw: ["collection": "app.bsky.feed.post", "metric": "sum"])
        #expect(s.press(Self.at(), cal: F.cal) == .stopped(.connection))
        s.draft.connection = ConnectionConfig(raw: ["collection": "app.bsky.feed.post", "metric": "count"])
        #expect(s.press(Self.at(), cal: F.cal) == .stopped(.name))
        // check-connection: then its emoji, and then it can go on.
        s.draft.name = "Posts"
        #expect(s.press(Self.at(), cal: F.cal) == .stopped(.emoji))
        s.draft.icon = "🎧"
        #expect(s.press(Self.at(), cal: F.cal) == .moved(.goal))
    }

    /// A step a draft isn't ready for sends back to the first it needs.
    @Test func aStepOpenedCold() {
        var s = Self.fresh()
        s.open(.who, Self.at(), cal: F.cal)
        #expect(s.step == .kind)
        s.draft = F.pick(.amount)
        s.open(.who, Self.at(), cal: F.cal)
        #expect(s.step == .details)
        s.draft.name = "Books"
        // One with no emoji goes back for it (check-tracker-form).
        s.open(.who, Self.at(), cal: F.cal)
        #expect(s.step == .details)
        s.draft.icon = "📚"
        s.draft.goal = Goal(raw: StoreVectors.object(#"{"type":"reach","aggregation":"sum","direction":"increase","targetValue":24,"checkpoints":[{"value":30}]}"#))
        s.open(.who, Self.at(), cal: F.cal)
        #expect(s.step == .goal && s.blocker(Self.at(), cal: F.cal) == "Fix the marked checkpoint to continue")
        #expect(s.press(Self.at(), cal: F.cal) == .stopped(nil) && s.tried)
        s.open(.all, Self.at(), cal: F.cal)
        #expect(s.isOnePage && s.index == nil && s.progress == nil && !s.tried)
    }

    @Test func theOnePage() {
        var s = Self.fresh(step: .all)
        #expect(s.title == "Everything on one page" && s.primary == "Create it" && s.onePageSwitch == "Go step by step")
        #expect(s.blocker(Self.at(), cal: F.cal) == "Pick what it tracks to continue" && s.press(Self.at(), cal: F.cal) == .stopped(.kind))
        s.draft = F.pick(.count)
        #expect(s.press(Self.at(), cal: F.cal) == .stopped(.name))
        s.draft.name = "Coffee"
        #expect(s.primary(Self.at(), cal: F.cal) == "Pick an emoji" && s.press(Self.at(), cal: F.cal) == .stopped(.emoji))
        s.draft.icon = "☕"
        #expect(s.primary(Self.at(), cal: F.cal) == "Create Coffee" && s.press(Self.at(), cal: F.cal) == .create)
        #expect(Self.fresh().onePageSwitch == "Set everything on one page")
    }

    @Test func whereALinkStarts() {
        #expect(TrackerForm.kindOf(Self.fresh("books").draft) == .books && Self.fresh("films").draft.name == "Films")
        // Only those three.
        #expect(!Self.fresh("amount").hasDraft && !Self.fresh("odd").hasDraft)
        #expect(Self.fresh(inPersonal: true).inSpace(Self.at()))
        #expect(!Self.fresh(inPersonal: true).inSpace(Self.at(spaces: false)))
    }

    // MARK: - The goal

    /// A yes or no starts on its habit goal, once; No goal afterwards sticks.
    @Test func aHabitsGoal() {
        var s = Self.fresh()
        s.draft = F.pick(.yesno)
        s.draft.name = "Floss"
        s.draft.icon = "🦷"
        _ = s.press(Self.at(), cal: F.cal)
        _ = s.press(Self.at(), cal: F.cal)
        #expect(s.step == .goal && s.draft.goal?.raw == ["type": "streak", "cadence": ["frequency": "daily"]])
        s.draft.goal = nil
        s.back()
        _ = s.press(Self.at(), cal: F.cal)
        #expect(s.step == .goal && s.draft.goal == nil)
        // To stop: a limit of 0.
        var stop = Self.fresh(step: .all)
        stop.draft = F.pick(.yesno)
        stop.draft.config.polarity = .bad
        stop.seedGoal()
        #expect(stop.draft.goal?.raw["type"] == "limit" && stop.draft.goal?.raw["targetValue"] == 0)
        // An amount is asked.
        var amount = Self.fresh(step: .all)
        amount.draft = F.pick(.amount)
        amount.seedGoal()
        #expect(amount.draft.goal == nil)
    }

    // MARK: - Who sees it

    @Test func theAccountsDefault() {
        var s = Self.ready()
        #expect(s.audience(Self.at()) == .public && s.audience(Self.at(visibility: .unlisted)) == .unlisted)
        #expect(s.visibility(Self.at(visibility: .unlisted)) == .unlisted)
        s.choose(.space)
        #expect(s.inSpace(Self.at()) && s.visibility(Self.at()) == .unlisted)
        #expect(s.checkinsBlocked(Self.at()) == SettingsWords.checkinsInSpace)
        // Where spaces don't work the choice reads the default.
        #expect(s.audience(Self.at(spaces: false)) == .public && s.spaces(Self.at(spaces: false)) == nil)
        #expect(s.spaces(Self.at())?.map(\.label) == ["Just you", "Crew km"])
        #expect(s.spaces(Self.at(groups: [SelectOption("g", "")]))?.last?.label == "A circle")
    }

    /// A library's records are their app's, public (D-31).
    @Test func booksAndFilms() {
        var s = Self.fresh("books")
        s.choose(.space)
        #expect(s.spaces(Self.at()) == nil && !s.inSpace(Self.at()))
        #expect(s.checkinsBlocked(Self.at()) == SettingsWords.checkinsAutomatic)
        #expect(Self.ready().checkinsBlocked(Self.at()) == nil)
    }

    @Test func whereItsAreasGo() {
        var s = Self.ready()
        #expect(s.spaceKind(Self.at()) == nil && !s.partWritable(Self.at()))
        s.choose(.space)
        #expect(s.spaceKind(Self.at()) == .personal && s.partSpace(Self.at()) == StoreVectors.personal && s.partWritable(Self.at()))
        // The one Create will make.
        let none = Self.at(personal: nil, part: nil)
        #expect(s.partSpace(none) == StoreVectors.personal)
        #expect(s.partSpace(Self.at(online: false, personal: nil, part: nil)) == nil)
        #expect(!s.partWritable(Self.at(part: nil)))
        s.spaceURI = StoreVectors.group
        #expect(s.spaceKind(Self.at()) == .group && !s.partWritable(Self.at()))
    }

    /// With your default off your profile the columns were drawn so; made
    /// public, they go with it.
    @Test func theColumnsThatFollow() {
        #expect(Self.ready().columnsFollow(Self.at(visibility: .unlisted)) == nil)
        var s = Self.fresh()
        s.draft = F.pick(.form)
        s.draft.config.fields = ["Weight", "Reps"].map { FieldDraftRow(js: ["id": .string($0), "key": .string($0), "label": .string($0)]) }
        #expect(s.columnsFollow(Self.at()) == nil)
        #expect(s.columnsFollow(Self.at(visibility: .unlisted)) == "")
        s.choose(.public)
        #expect(s.columnsFollow(Self.at(visibility: .unlisted)) == "Weight and Reps will be public too.")
        s.choose(.space)
        #expect(s.columnsFollow(Self.at(visibility: .unlisted)) == "")
    }

    // MARK: - Health trackers (D-35)

    /// One about health has no default: Create waits for a choice, whatever
    /// the account's.
    @Test(arguments: [TrackerVisibility.public, .unlisted]) func aHealthOneIsAsked(_ usual: TrackerVisibility) throws {
        let at = Self.at(visibility: usual)
        var s = Self.ready(name: "Sleep")
        #expect(s.isHealth && s.step == .who && s.audience(at) == nil && !s.inSpace(at))
        #expect(s.blocker(at, cal: F.cal) == HealthData.pickWho && s.press(at, cal: F.cal) == .stopped(.audience) && s.tried)
        #expect(Self.create(&s, at) == .blocked(HealthData.pickWho, isError: false) && !s.isCreating)
        // Named something else, it is an ordinary one again.
        s.draft.name = "Books"
        #expect(!s.isHealth && s.audience(at) == (usual == .public ? .public : .unlisted) && s.blocker(at, cal: F.cal).isEmpty)
        s.draft.name = "Sleep"
        s.choose(.public)
        #expect(s.audience(at) == .public && s.press(at, cal: F.cal) == .create)
        #expect(try #require(Self.plan(&s, at)).written(personal: nil).visibility == .public)
        s.finished(made: false)
        s.choose(.space)
        #expect(Self.plan(&s, at)?.destination == .space(StoreVectors.personal))
        s.finished(made: false)
        // A space that can't be had is no answer.
        #expect(s.audience(Self.at(visibility: usual, spaces: false)) == nil)
        #expect(Self.create(&s, Self.at(visibility: usual, spaces: false)) == .blocked(HealthData.pickWho, isError: false))
    }

    /// A workout's heart rate is asked about where its columns are, before who
    /// can see the workout is.
    @Test func aWorkoutsHeartRate() throws {
        var s = Self.fresh()
        s.draft = TrackerForm.pickSport(F.pick(.workout), "run", system: .metric)
        for at in [Self.at(), Self.at(visibility: .unlisted)] {
            var asked = s
            #expect(asked.press(at, cal: F.cal) == .moved(.details))
            #expect(asked.blocker(at, cal: F.cal) == "Pick who can see average heart rate to continue")
            #expect(asked.press(at, cal: F.cal) == .stopped(.heart("hr")))
            asked.open(.who, at, cal: F.cal)
            #expect(asked.step == .details)
        }
        _ = s.press(Self.at(), cal: F.cal)
        s.draft.config.fields = s.draft.config.fields?.map { $0.key == "hr" ? TrackerForm.withColumnVisibility($0, .unlisted) : $0 }
        #expect(s.press(Self.at(), cal: F.cal) == .moved(.goal) && s.press(Self.at(), cal: F.cal) == .moved(.who))
        let made = try #require(Self.plan(&s)), fields = try #require(F.built(made.written(personal: nil))["fields"]?.arrayValue)
        #expect(fields.compactMap { $0.objectValue?["visibility"] } == ["unlisted"])
    }

    /// On the one page, off your profile picked first leaves nothing to ask.
    @Test func aWorkoutOffYourProfile() throws {
        var s = Self.fresh(step: .all)
        s.draft = TrackerForm.pickSport(F.pick(.workout), "run", system: .metric)
        let at = Self.at(spaces: false)
        #expect(s.press(at, cal: F.cal) == .stopped(.heart("hr")))
        s.choose(.unlisted)
        #expect(s.press(at, cal: F.cal) == .create)
        let made = try #require(Self.plan(&s, at)), fields = try #require(F.built(made.written(personal: nil))["fields"]?.arrayValue)
        #expect(fields.compactMap { $0.objectValue?["visibility"] } == ["unlisted"])
        // Cycle to work is asked about itself first, its heart rate as if Public.
        s = Self.fresh(step: .all)
        s.draft = TrackerForm.pickSport(F.pick(.workout), "ride", system: .metric)
        s.draft.name = "Cycle to work"
        #expect(s.isHealth && s.press(at, cal: F.cal) == .stopped(.heart("hr")))
    }

    // MARK: - Create

    @Test func aPublicOne() throws {
        var s = Self.ready(name: " Run ")
        s.draft.config.unit = "km"
        s.draft.config.scale = 1
        s.checkins.set("morning", true)
        s.areas.set(TrackerSettingsDraftTests.home.uri, true)
        s.areas.set("at://gone", true)
        s.newArea = " Races "
        let p = try #require(Self.plan(&s))
        #expect(p.destination == .repo && !p.readyPrivateSpace && !p.deferredImport && !p.isAutomatic && !p.importsPast)
        #expect(p.checkins == ["morning"] && p.areas == [TrackerSettingsDraftTests.home.uri] && p.newArea == "Races")
        let made = p.written(personal: StoreVectors.personal)
        #expect(made.space == nil && made.visibility == nil)
        #expect(F.built(made)["name"] == "Run" && F.built(made)["unit"] == "km" && F.built(made)["scale"] == 1)
        #expect(p.made("Run") == "Run is ready." && p.made(nil) == "Your tracker is ready.")
        // One at a time, and never twice.
        #expect(s.isCreating && Self.create(&s) == .busy && s.asksToLeave)
        s.finished(made: false)
        #expect(!s.isCreating && s.draft.name == " Run " && s.asksToLeave)
        #expect(Self.plan(&s) != nil)
        s.finished(made: true)
        #expect(!s.asksToLeave && Self.create(&s) == .busy)
    }

    /// A choice is written; the default isn't (D-6).
    @Test func itsVisibility() throws {
        var s = Self.ready()
        s.choose(.unlisted)
        #expect(try #require(Self.plan(&s)).written(personal: nil).visibility == .unlisted)
    }

    @Test func aBlockedDraft() {
        var s = Self.fresh(step: .all)
        #expect(Self.create(&s) == .blocked("Name it to continue", isError: false) || Self.create(&s) == .blocked("Pick a kind to continue", isError: false))
        #expect(!s.isCreating)
        s.draft = F.pick(.amount)
        #expect(Self.create(&s) == .blocked("Name it to continue", isError: false))
    }

    @Test func inASpace() throws {
        var s = Self.ready()
        s.checkins.set("morning", true)
        s.choose(.space)
        let mine = try #require(Self.plan(&s))
        // No check-in asks about it.
        #expect(mine.destination == .space(StoreVectors.personal) && mine.checkins.isEmpty && mine.written(personal: nil).space == StoreVectors.personal)
        s.finished(made: false)
        #expect(Self.plan(&s, Self.at(personal: nil))?.destination == .newPersonalSpace)
        s.finished(made: false)
        #expect(Self.create(&s, Self.at(online: false, personal: nil)) == .blocked(PrivateSpaceReady.offline, isError: true))
        s.spaceURI = StoreVectors.group
        #expect(Self.plan(&s, Self.at(online: false, personal: nil))?.destination == .space(StoreVectors.group))
    }

    /// A column kept in your private space needs it ready first; in a space of
    /// its own it keeps no visibility.
    @Test func aPrivateColumn() throws {
        var s = Self.ready(.form, name: "Lift")
        s.draft.config.fields = [FieldDraftRow(js: ["id": "a", "key": "kg", "label": "Weight", "type": "number", "visibility": "private"])]
        #expect(try #require(Self.plan(&s)).readyPrivateSpace == false)
        s.finished(made: false)
        #expect(Self.plan(&s, Self.at(personal: nil))?.readyPrivateSpace == true)
        s.finished(made: false)
        #expect(Self.create(&s, Self.at(online: false, personal: nil)) == .blocked(PrivateSpaceReady.offline, isError: true))
        #expect(Self.create(&s, Self.at(spaces: false, personal: nil)) == .blocked(PrivateSpaceReady.unavailable, isError: true))
        s.choose(.space)
        let p = try #require(Self.plan(&s, Self.at(personal: nil)))
        #expect(p.destination == .newPersonalSpace && !p.readyPrivateSpace)
        let written = F.built(p.written(personal: StoreVectors.personal))
        #expect(written["fields"]?.arrayValue?.first?.objectValue?["visibility"] == nil)
    }

    @Test func countedFromAnotherApp() throws {
        var s = Self.fresh("auto", step: .details)
        s.draft.name = "Posts"
        s.draft.icon = "💬"
        s.draft.connection = ConnectionConfig(raw: ["collection": "app.bsky.feed.post", "metric": "count", "dateField": "createdAt"])
        s.checkins.set("morning", true)
        let forward = try #require(Self.plan(&s))
        #expect(forward.isAutomatic && !forward.importsPast && forward.checkins.isEmpty)
        s.finished(made: false)
        s.draft.connectionBackfill = true
        #expect(try #require(Self.plan(&s)).importsPast)
        #expect(CreateTrackerState.Plan.importing == "Bringing in past history…")
        // Offline the import waits for its settings.
        s.finished(made: false)
        let later = try #require(Self.plan(&s, Self.at(online: false)))
        #expect(later.deferredImport && !later.importsPast && !later.written(personal: nil).connectionBackfill)
        #expect(later.made("Posts") == "Posts is ready. Bring in past history from its settings once you’re back online.")
        // Books and Films by the control their settings have.
        for (kind, control) in [("books", "Count the books you’ve already finished"), ("films", "Count the films already in your diary")] {
            var library = Self.fresh(kind)
            let made = try #require(Self.plan(&library, Self.at(online: false))).made("Mine")
            #expect(made == "Mine is ready. \(control) from its settings once you’re back online.")
        }
    }

    // MARK: - Words

    @Test func leavingIt() {
        var s = Self.fresh()
        #expect(!s.asksToLeave)
        s.draft = F.pick(.count)
        #expect(s.asksToLeave && s.leaving.title == "Leave without making it?")
        s.draft.name = " Coffee "
        #expect(s.leaving.title == "Leave without making Coffee?" && s.leaving.detail == "What you've set up so far isn't kept.")
        #expect(s.leaving.keep == "Keep going" && s.leaving.go == "Leave")
    }

    @Test func theStepsBesideIt() {
        var s = Self.fresh()
        s.draft = TrackerForm.pickSport(F.pick(.workout), "run", system: .metric)
        _ = s.press(Self.at(), cal: F.cal)
        let rows = s.rows(Self.at(), viewer: F.metric, now: F.nowM, cal: F.cal, locale: F.locale)
        #expect(rows.map(\.state) == [.done, .current, .todo, .todo])
        #expect(rows.map(\.title) == ["What kind", "Details", FormStep.goal.title, FormStep.who.title])
        #expect(rows[0].value == "A workout · Run" && rows[1].value == nil && rows[2].value == FormStep.goal.hint)
    }

    /// `s2.mjs`'s ideas: from two characters, the workout templates left out.
    @Test func ideas() {
        let runs = IdeaSearch("run", presets: OnboardingPresets.searchPresets)
        #expect(runs.isShown && runs.heading == "Ideas" && runs.said == "4 ideas")
        #expect(runs.ideas.map(\.name) == ["Running", "Distance run", "Work log", "Garden log"])
        let one = IdeaSearch("r", presets: OnboardingPresets.searchPresets)
        #expect(!one.isShown && one.said.isEmpty)
        let none = IdeaSearch("xylophone", presets: OnboardingPresets.searchPresets)
        #expect(none.isShown && none.heading == "No ideas match. Pick a kind below." && none.said == "No ideas match")
        var s = Self.fresh()
        s.pick(TrackerForm.draftFromIdea(runs.ideas[0], now: F.nowM, viewer: F.metric, cal: F.cal) ?? .empty)
        #expect(s.step == .details && s.draft.name == "Running")
    }
}
