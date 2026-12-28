// New tracker's From Apple Health (docs/ios/port/25-health-opt-in.md §2.5,
// §3.2): what each thing it can read makes of the draft, and the four steps
// over it.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct HealthDraftTests {
    typealias F = FormsFixture
    typealias C = CreateTrackerStateTests

    static func pick(_ preset: String, from draft: TrackerDraft = F.pick(.health), _ viewer: UnitsViewer = F.metric) -> TrackerDraft {
        TrackerForm.pickHealth(draft, preset, viewer: viewer)
    }

    /// The tracker a draft makes, as Create names it.
    static func made(_ d: TrackerDraft) throws -> TrackerRef {
        var d = d
        if d.name.isEmpty { d.name = "One" }
        return F.tracker(try #require(d.substrate), "new", F.built(d))
    }

    // MARK: What it reads

    /// What is made is a tracker its own type fits, as its settings would offer.
    @Test(arguments: HealthPresets.all.map(\.id)) func fitsWhatItReads(_ id: String) throws {
        let d = Self.pick(id), preset = try #require(HealthPresets.preset(id)), mapping = try #require(preset.mapping)
        let tracker = try Self.made(d)
        #expect(tracker.substrate == mapping.substrate && tracker.value["health"] == nil)
        #expect(HealthPresets.candidates(for: tracker).contains { $0.id == id }, "\(tracker.value)")
        #expect(TrackerForm.pickedKind(d) == .health && TrackerForm.stepBlocker(.kind, d, cal: F.cal).isEmpty)
        #expect(d.name == (preset.isSensitive ? "" : d.config.sport == nil ? HealthWords.title(preset) : d.name) && (d.name.isEmpty == preset.isSensitive))
        #expect(d.goal == nil && d.connection == nil && d.health?.destination == .device && d.health?.save == false)
        // The link is made with the tracker, never by the form.
        #expect(F.built(d)["health"] == nil)
    }

    @Test func aMeasuredOne() throws {
        let metric = try Self.made(Self.pick("weight")).value, imperial = Self.pick("weight", F.imperial)
        #expect(metric["dimension"] == "mass" && metric["unitOverride"] == nil)
        // Only how it reads differs: what is stored is the base unit either way.
        let built = F.built(imperial, .imperial)
        #expect(built["dimension"] == "mass" && built["unit"] == metric["unit"] && built["scale"] == metric["scale"])
        #expect(TrackerForm.healthLocks(imperial) == HealthFormLocks(howLogged: true, unit: true, dimension: true))
        let steps = try Self.made(Self.pick("steps")).value
        #expect(steps["unit"] == "steps" && steps["dimension"] == nil && steps["name"] == "Steps" && steps["color"] == "brick")
    }

    @Test func aWorkout() throws {
        let run = Self.pick("workout-run"), web = F.built(TrackerForm.pickSport(F.pick(.workout), "run", system: .metric))
        var built = F.built(run), same = web
        // Its columns' ids aside, it is the web's own template.
        for key in ["fields", "metrics"] {
            #expect(built[key]?.arrayValue?.count == web[key]?.arrayValue?.count)
            built[key] = nil
            same[key] = nil
        }
        #expect(built == same)
        #expect(TrackerForm.healthLocks(run) == HealthFormLocks(sport: true) && !run.config.fields!.isEmpty)
    }

    @Test func keepsWhatWasTyped() {
        var d = Self.pick("steps")
        #expect(d.name == "Steps")
        // Another one takes back what the first filled in.
        d = Self.pick("sleep", from: d)
        #expect(d.name == "Sleep" && d.color == "slate" && d.config.unit != "steps")
        d.name = "Bedtime"
        d.color = "plum"
        d.visibility = .public
        d.health?.save = true
        d.health?.destination = .tracker
        d = Self.pick("water", from: d)
        #expect(d.name == "Bedtime" && d.color == "plum" && d.visibility == .public)
        #expect(d.health?.save == true && d.health?.destination == .tracker)
        // One that is only read, and one that stays here.
        d = Self.pick("steps", from: d)
        #expect(d.health?.save == false && d.health?.destination == .tracker)
        d = Self.pick("restingHeartRate", from: d)
        #expect(d.name == "Bedtime" && d.health?.destination == .device)
        #expect(Self.pick("nothing", from: d) == d && Self.pick("steps", from: .empty) == .empty)

        // Its own name, and its kind, go with it.
        let sensitive = Self.pick("restingHeartRate", from: Self.pick("steps"))
        #expect(sensitive.name.isEmpty && TrackerForm.createBlocker(sensitive, cal: F.cal) == "Name it to continue")
    }

    @Test func toAndFromAnotherKind() {
        var count = F.pick(.count)
        count.name = "Water"
        count.prompt = "How many?"
        var d = F.pick(.health, from: count)
        #expect(d.substrate == nil && d.name == "Water" && d.prompt == "How many?" && d.health == DraftHealth())
        #expect(F.pick(.health, from: d) == d)
        d = Self.pick("water", from: d)
        #expect(d.name == "Water" && d.substrate == .number)
        let amount = F.pick(.amount, from: d)
        #expect(amount.health == nil && amount.name == "Water" && TrackerForm.pickedKind(amount) == .amount)
        #expect(amount.config == F.pick(.amount).config && TrackerForm.healthLocks(amount) == HealthFormLocks())
    }

    // MARK: The steps

    @Test func stepByStep() {
        var s = C.fresh("health")
        #expect(s.hasDraft && !s.isReady && s.asksToLeave && s.blocker(C.at(), cal: F.cal).isEmpty)
        #expect(s.press(C.at(), cal: F.cal) == .moved(.details))
        #expect(s.blocker(C.at(), cal: F.cal) == "Pick what it reads to continue" && s.press(C.at(), cal: F.cal) == .stopped(.preset))
        s.draft = Self.pick("stateOfMind", from: s.draft)
        #expect(s.isReady && s.press(C.at(), cal: F.cal) == .stopped(.name))
        s.draft.name = "How I am"
        // A type that is no workout brings no emoji: it is asked for (D-37).
        #expect(s.draft.icon == "" && s.press(C.at(), cal: F.cal) == .stopped(.emoji))
        s.draft.icon = "🌤️"
        #expect(s.press(C.at(), cal: F.cal) == .moved(.goal) && s.press(C.at(), cal: F.cal) == .moved(.who))
        let rows = s.rows(C.at(), viewer: F.metric, now: F.nowM, cal: F.cal, locale: F.locale)
        #expect(rows.first?.value == "From Apple Health")

        var page = C.fresh("health", step: .all)
        #expect(page.blocker(C.at(), cal: F.cal) == "Pick what it reads to continue" && page.press(C.at(), cal: F.cal) == .stopped(.preset))
        page.draft = .empty
        #expect(page.press(C.at(), cal: F.cal) == .stopped(.kind))
    }

    @Test func whoSeesIt() {
        var s = C.fresh("health")
        s.draft = Self.pick("steps", from: s.draft)
        // Nothing from Apple Health has a default, whatever the account's
        // (D-35): even steps, an ordinary tracker logged by hand.
        #expect(s.isHealth && s.audience(C.at()) == nil && s.checkinsBlocked(C.at()) == HealthWords.checkinBlocked)
        s.draft = Self.pick("restingHeartRate", from: s.draft)
        #expect(s.audience(C.at()) == nil && s.audience(C.at(visibility: .unlisted)) == nil)
        s.choose(.public)
        #expect(s.audience(C.at()) == .public && s.healthRepo(C.at()) == .publicRepo)
        s.choose(.space)
        #expect(s.healthRepo(C.at()) == .personalSpace && s.checkinsBlocked(C.at()) == SettingsWords.checkinsInSpace)
        s.spaceURI = StoreVectors.group
        #expect(s.healthRepo(C.at()) == .groupSpace)
        // A workout is logged by hand too.
        s.choose(.public)
        s.draft = Self.pick("workout-run", from: s.draft)
        #expect(s.checkinsBlocked(C.at()) == nil)
    }

    @Test func create() throws {
        var s = C.fresh("health", step: .all)
        s.checkins.set("evening", true)
        s.draft = Self.pick("restingHeartRate", from: s.draft)
        s.draft.name = "Pulse"
        #expect(C.create(&s) == .blocked(TrackerForm.emojiBlocker, isError: false))
        s.draft.icon = "🫀"
        #expect(C.create(&s) == .blocked(HealthData.pickWho, isError: false))
        s.choose(.unlisted)
        var plan = try #require(C.plan(&s))
        #expect(plan.health == HealthChoice(preset: "restingHeartRate", read: true, save: false, destination: .device, copyPast: false))
        #expect(plan.checkins.isEmpty && plan.written(personal: nil).visibility == .unlisted && !plan.isAutomatic)

        s = C.fresh("health", step: .all)
        s.checkins.set("evening", true)
        s.draft = Self.pick("workout-run", from: s.draft)
        #expect(C.create(&s) == .blocked("Pick who can see average heart rate to continue", isError: false))
        s.choose(.public)
        s.draft.config.fields = s.draft.config.fields?.map { $0.key == "hr" ? TrackerForm.withColumnVisibility($0, .unlisted) : $0 }
        plan = try #require(C.plan(&s))
        #expect(plan.checkins == ["evening"] && plan.written(personal: nil).visibility == .public)
        let linked = HealthOutcome.linked(save: .notApplicable, limitedFrom: nil)
        #expect(plan.made("Running", settled: plan.health, outcome: linked, .iPhone)
            == "Running is ready. It fills in from Apple Health on this iPhone.")
        var copies = try #require(plan.health)
        copies.destination = .tracker
        #expect(plan.made("Running", settled: copies, outcome: linked, .iPhone) == "Running is ready. Each run from Apple Health is copied in.")
        #expect(plan.made("Running", settled: nil, outcome: .restricted, .iPad)
            == "Running is ready to log by hand. Apple Health is restricted on this iPad.")
    }

    /// The cards of What it reads: a heading each, and one reader to a sport.
    @Test func itsCards() {
        let groups = HealthPresetGroup.allCases.map { TrackerForm.healthCards($0) { $0 == .run ? "Long runs" : nil } }
        #expect(groups.flatMap { $0.map(\.id) } == HealthPresets.all.map(\.id))
        #expect(groups.flatMap { $0 }.filter(\.isTaken).map(\.id) == ["workout-run"])
        #expect(groups[3].first { $0.isTaken }?.description == "Long runs already fills in from these.")
        #expect(groups[0].first == TrackerForm.HealthCard(id: "steps", title: "Steps", description: "Each day’s steps", emoji: groups[0][0].emoji, isTaken: false))
        // Each wears what its tracker will (D-37): a workout its sport's emoji,
        // the others the one their name stands in as (GLYPH_EMOJI).
        let emoji = Dictionary(uniqueKeysWithValues: groups.flatMap { $0 }.map { ($0.id, $0.emoji) })
        #expect(emoji["workout-run"] == "\u{1F3C3}" && emoji["water"] == "\u{1F4A7}" && emoji["sleep"] == "\u{1F634}")
        #expect(emoji["weight"] == "\u{2696}\u{FE0F}")
        #expect(emoji.values.allSatisfy { !$0.isEmpty })
    }

    @Test func whatTheFieldsSay() {
        let pulse = Self.pick("restingHeartRate")
        #expect(SettingsWords.nameExample(pulse) == "Resting heart rate" && SettingsWords.questionExample(pulse, viewer: F.metric) == nil)
        #expect(SettingsWords.questionExample(Self.pick("workout-run"), viewer: F.metric) != nil)
    }

    @Test func beforeItIsMade() throws {
        #expect(TrackerForm.healthPreviewTile(F.pick(.health)) == nil && TrackerForm.healthPreviewTile(F.pick(.amount)) == nil)
        let tile = try #require(TrackerForm.healthPreviewTile(Self.pick("steps")))
        #expect(tile.note == "Fills in from Apple Health once it’s made" && tile.subtitle == tile.note && tile.values.isEmpty)
    }
}
