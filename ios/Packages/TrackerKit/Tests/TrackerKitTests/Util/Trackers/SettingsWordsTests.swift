// docs/ios/port/12-screens-trackers.md §10.4, §10.5.6, §10.10, §10.11, §11
// and §13 (C-204): the words of a tracker's settings and New tracker, over
// `TrackerSettings.jsx`, `MoreSection.jsx`, `DetailsFields.jsx`,
// `WorkoutEditor.jsx` and `create/Preview.jsx`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SettingsWordsTests {
    static let cal = StoreVectors.london
    static let locale = Locale(identifier: "en_US")
    static let metric = UnitsViewer(system: .metric, did: "did:plc:me")
    static let imperial = UnitsViewer(system: .imperial, did: "did:plc:me")
    static let now = cal.make(2026, 9, 18, 20, 20)
    static let read = PartsState(read: true, reachable: true)
    static let loading = PartsState(read: false, reachable: true)
    static let unreachable = PartsState(read: false, reachable: false)

    static func tracker(_ substrate: Substrate, _ value: String, space: String? = nil) -> TrackerRef {
        StoreVectors.row(substrate.rawValue, "t", space: space, StoreVectors.object(value))
    }

    static func entries(_ n: Int, _ value: String = "{}") -> [EntryRef] {
        (0 ..< n).map { StoreVectors.row("entry", "e\($0)", StoreVectors.object(value)) }
    }

    static func workout(_ sport: String, _ keys: [String], _ system: UnitSystem = .metric, _ d: (inout TrackerDraft) -> Void = { _ in }) -> TrackerDraft {
        var draft = TrackerDraft.empty
        draft.substrate = .dataset
        draft.inputMethod = .form
        let columns = Workout.workoutColumns(Workout.sportEntry(sport), keys: keys).map(FieldDef.init(raw:))
        draft.config = DraftConfig(fields: DatasetSchema.fieldsToRows(columns, makeId: { generateRkey() }, system: system), rollups: [],
                                   entryMode: "workout", sport: sport)
        d(&draft)
        return draft
    }

    // MARK: - The page

    @Test func thePagesOwnWords() {
        #expect((SettingsWords.nameMax, SettingsWords.promptMax, SettingsWords.descriptionMax) == (100, 120, 1000))
        #expect(SettingsWords.promptLabel == "What the check-in asks")
        #expect(SettingsWords.form("Run") == "Settings for Run")
        #expect(SettingsWords.stale == "These settings may be out of date.")
        let run = Self.tracker(.number, #"{"name":"Run"}"#), blank = Self.tracker(.number, #"{"name":""}"#)
        #expect(SettingsWords.back(run) == "Run" && SettingsWords.back(blank) == "Tracker" && SettingsWords.back(nil) == "Tracker")
        #expect(SettingsWords.linked(run) == "Run" && SettingsWords.linked(blank) == "a tracker" && SettingsWords.linked(nil) == "another tracker")
    }

    @Test func everySectionIsNamed() {
        let titles = TrackerSettingsSection.allCases.map { SettingsWords.title($0) }
        #expect(titles == ["Details", "How you log it", "Goal", "Metrics", "Check-ins", "Sharing", "From another app", "Apple Health", "More"])
        #expect(SettingsWords.title(.input, project: true) == "Steps")
        #expect(SettingsWords.title(.goal, project: true) == "Goal")
        #expect(TrackerSettingsSection.allCases.filter(SettingsWords.isOptional) == [.goal, .metrics])
    }

    @Test func whyNoCheckInAsks() {
        let plain = Self.tracker(.number, #"{"name":"Run","inputMethod":"value"}"#)
        #expect(SettingsWords.checkinsBlocked(plain, device: nil) == nil)
        let archived = Self.tracker(.number, #"{"name":"Run","archivedAt":"2026-10-01T00:00:00.000Z"}"#)
        #expect(SettingsWords.checkinsBlocked(archived, device: nil)
            == "It's archived, so no check-in asks about it. Unarchive it to be asked again.")
        // The first that is true is said: a space, then what logs itself.
        let posts = Self.tracker(.number, #"{"connection":{"collection":"app.bsky.feed.post","metric":"count"},"archivedAt":"2026-10-01T00:00:00.000Z"}"#)
        #expect(SettingsWords.checkinsBlocked(posts, device: nil) == "It logs itself from another app, so a check-in has nothing to ask.")
        let kept = Self.tracker(.number, #"{"connection":{"collection":"app.bsky.feed.post"}}"#, space: StoreVectors.personal)
        #expect(SettingsWords.checkinsBlocked(kept, device: nil)
            == "Check-ins are public records, so a tracker in a space can't be in one. Log it yourself from Trackers.")
    }

    @Test func aGoalOverItsLastPeriods() {
        func summary(_ met: Int, of: Int, _ period: BucketPeriod, _ word: String, current: Bool) -> GoalPeriodSummary {
            GoalPeriodSummary(bars: [], target: nil, unit: "", fmt: .rounded(places: 2), met: met, of: of, period: period, periodWord: word, current: current)
        }
        #expect(SettingsWords.periods(nil) == nil)
        #expect(SettingsWords.periods(summary(0, of: 0, .day, "days", current: false)) == nil)
        #expect(SettingsWords.periods(summary(3, of: 4, .day, "days", current: true)) == "Met 3 of the last 4 days.")
        #expect(SettingsWords.periods(summary(1, of: 1, .day, "days", current: true)) == "Met today.")
        #expect(SettingsWords.periods(summary(0, of: 1, .week, "weeks", current: false)) == "Not met last week.")
        #expect(SettingsWords.periods(summary(1, of: 1, .month, "months", current: false)) == "Met last month.")
        #expect(SettingsWords.periods(summary(1, of: 1, .year, "years", current: true)) == "Met this year.")
    }

    @Test func aGoalIsReadOnlyWithPeriodsAndAsStored() throws {
        func note(_ goal: String, _ entries: [EntryRef], changed: Bool = false) -> String? {
            let t = Self.tracker(.number, #"{"name":"Water","inputMethod":"counter","createdAt":"2026-10-01T08:00:00.000Z","goal":\#(goal)}"#)
            return SettingsWords.goalNote(t, entries: entries, goalChanged: changed, viewer: Self.metric, now: Self.now, cal: Self.cal, locale: Self.locale)
        }
        let logged = ["2026-10-18", "2026-10-17", "2026-10-15"].enumerated().map { i, day in
            StoreVectors.row("entry", "e\(i)", ["date": .string(day), "value": 8])
        }
        let daily = #"{"type":"reach","aggregation":"sum","targetValue":8,"period":"day"}"#
        #expect(note(daily, logged) == "Met 3 of the last 4 days.")
        #expect(note(daily, logged, changed: true) == nil)
        #expect(note(daily, []) == nil)
        // An all-time total has none.
        #expect(note(#"{"type":"reach","aggregation":"sum","targetValue":80}"#, logged) == nil)
        #expect(note(#"{"type":"reach","basis":"count","targetValue":80}"#, logged) == nil)
        #expect(note("null", logged) == nil)
    }

    @Test func aTimersSplit() {
        let reading = Self.tracker(.time, #"{"name":"Reading","categories":["Fiction","Non-fiction"]}"#)
        func session(_ seconds: Int, _ category: String?, _ day: String) -> EntryRef {
            var v: JSONObject = ["date": .string(day), "value": .int(seconds)]
            v["choice"] = category.map(JSONValue.string)
            return StoreVectors.row("entry", "\(day)-\(seconds)", v)
        }
        func note(_ t: TrackerRef, _ entries: [EntryRef]) -> String? {
            SettingsWords.categoryNote(t, entries: entries, now: Self.now, cal: Self.cal)
        }
        #expect(note(reading, [session(4800, "Fiction", "2026-10-18"), session(2400, "Non-fiction", "2026-10-14"), session(9000, "Fiction", "2026-10-01")])
            == "Last 7 days: Fiction 1h 20m · Non-fiction 40m.")
        #expect(note(reading, [session(9000, "Fiction", "2026-10-01")]) == "Nothing logged in the last 7 days.")
        #expect(note(reading, [session(900, nil, "2026-10-18")]) == "Nothing in a category in the last 7 days.")
        #expect(note(reading, []) == nil)
        #expect(note(Self.tracker(.time, #"{"categories":[]}"#), [session(900, nil, "2026-10-18")]) == nil)
    }

    // MARK: - Saving and leaving

    @Test func whatASaveRemoves() {
        let weight = RemovedParts(columns: ["Weight"], totals: ["Volume"], metrics: ["This week’s volume", "Heaviest"])
        #expect(SettingsWords.removal(weight) == "Weight and the Volume total")
        #expect(SettingsWords.stops(weight) == " This week’s volume and Heaviest stop counting.")
        let volume = RemovedParts(totals: ["Volume"], metrics: ["This week’s volume"])
        #expect(SettingsWords.removal(volume) == "the Volume total")
        #expect(SettingsWords.stops(volume) == " This week’s volume stops counting.")
        #expect(SettingsWords.stops(RemovedParts(columns: ["Moving time"], metrics: ["Speed", "Pace"])) == " Speed and Pace stop counting.")
        #expect(SettingsWords.removal(RemovedParts(columns: ["Sets", "Reps", "Weight"])) == "Sets, Reps and Weight")
        #expect(SettingsWords.removal(RemovedParts()) == "" && SettingsWords.stops(RemovedParts()) == "")

        let ask = SettingsWords.confirmRemoval(weight)
        #expect(ask.title == "Remove Weight and the Volume total?")
        #expect(ask.detail == "What was logged in them stays in your entries, but it won't show anywhere. This week’s volume and Heaviest stop counting.")
        #expect(ask.keep == "Keep them" && ask.go == "Remove and save")
    }

    @Test func leavingWithSomethingUnsaved() {
        func detail(_ blocker: String?, _ removed: RemovedParts = .init()) -> String {
            SettingsWords.leaving("Strength", blocker: blocker, removed: removed).detail
        }
        #expect(detail(nil) == "Your changes to Strength aren't saved yet.")
        #expect(detail(nil, RemovedParts(columns: ["Weight"], metrics: ["Heaviest"]))
            == "Your changes to Strength aren't saved yet. Saving removes Weight. Heaviest stops counting.")
        // Why it can't be saved comes before what a save would remove.
        #expect(detail("Name it to save", RemovedParts(columns: ["Weight"]))
            == "Your changes to Strength can't be saved as they are: name it to save.")
        let ask = SettingsWords.leaving("Strength", blocker: nil, removed: .init())
        #expect(ask.title == "Save your changes?" && ask.keep == "Keep editing" && ask.go == "Save")
        let connection = SettingsWords.leavingConnection("Social posts")
        #expect(connection.title == "Leave without saving the connection?" && connection.go == "Leave")
        #expect(connection.detail == "Your change to what Social posts counts isn't saved yet.")
    }

    // MARK: - More

    @Test func anExportWaitsForThePrivateParts() {
        let files = "A file of its 15 entries, saved to this device"
        func note(_ hold: PartsHold?, _ names: [String], lead: String = "Export") -> String? {
            SettingsWords.privateExportNote(hold, names: names, files: files, lead: lead)
        }
        #expect(note(.loading, ["Heart rate"]) == "Export waits for Heart rate: it’s kept in your private space, which hasn’t loaded yet.")
        #expect(note(.loading, ["Heart rate", "Calories"])
            == "Export waits for Heart rate and Calories: they’re kept in your private space, which hasn’t loaded yet.")
        #expect(note(.unavailable, ["Heart rate"])
            == "A file of its 15 entries, saved to this device, without Heart rate: it’s kept in your private space, which isn’t available here.")
        #expect(note(.loading, ["its routes"], lead: "Export JSON")
            == "Export JSON waits for its routes: they’re kept in your private space, which hasn’t loaded yet.")
        #expect(note(.loading, ["Heart rate", "its routes"])
            == "Export waits for Heart rate and its routes: they’re kept in your private space, which hasn’t loaded yet.")
        #expect(note(nil, ["Heart rate"]) == nil && note(.loading, []) == nil)
    }

    @Test func whatExportOffers() {
        func export(_ t: TrackerRef, _ entries: [EntryRef], _ parts: PartsState) -> SettingsWords.Export {
            SettingsWords.export(t, entries: entries, parts: parts, locale: Self.locale)
        }
        let run = Self.tracker(.number, #"{"name":"Run"}"#)
        #expect(export(run, Self.entries(1200), Self.loading)
            == .init(csv: true, json: true, note: "A file of its 1,200 entries, saved to this device."))
        #expect(export(run, Self.entries(1), Self.loading).note == "A file of its 1 entry, saved to this device.")
        #expect(export(run, [], Self.loading) == .init(csv: false, json: false, note: "Nothing logged yet, so nothing to export."))

        let shed = Self.tracker(.project, #"{"milestones":[{"id":"a","title":"Dig"}]}"#)
        #expect(export(shed, [], Self.read) == .init(csv: true, json: true, note: "A file of its 1 step, saved to this device."))
        #expect(export(Self.tracker(.project, "{}"), [], Self.read)
            == .init(csv: false, json: false, note: "No steps yet, so nothing to export."))

        let form = Self.tracker(.dataset, #"{"fields":[{"key":"km","label":"Distance","type":"number"},{"key":"hr","label":" Heart rate ","type":"number","visibility":"private"}]}"#)
        let rows = Self.entries(5, #"{"fields":[]}"#)
        let waits = export(form, rows, Self.loading)
        #expect(waits == .init(csv: false, json: false, note: "Export waits for Heart rate: it’s kept in your private space, which hasn’t loaded yet."))
        let without = export(form, rows, Self.unreachable)
        #expect(without == .init(csv: true, json: true,
                                 note: "A file of its 5 entries, saved to this device, without Heart rate: it’s kept in your private space, which isn’t available here."))
        #expect(export(form, rows, Self.read).note == "A file of its 5 entries, saved to this device.")

        // The CSV has no route in it, so only the JSON waits for one.
        let rides = Self.tracker(.dataset, #"{"entryMode":"workout","sport":"ride","routes":{"visibility":"private"},"fields":[{"key":"distance","type":"number"}]}"#)
        let imported = Self.entries(5, #"{"fields":[],"auto":true}"#)
        #expect(export(rides, imported, Self.loading)
            == .init(csv: true, json: false, note: "Export JSON waits for its routes: they’re kept in your private space, which hasn’t loaded yet."))
        #expect(export(rides, imported, Self.unreachable)
            == .init(csv: true, json: true, note: "A file of its 5 entries, saved to this device, without its routes: they’re kept in your private space, which isn’t available here."))
        // Only an import carries a route.
        #expect(export(rides, rows, Self.loading).note == "A file of its 5 entries, saved to this device.")
    }

    @Test func copyArchiveAndDelete() {
        #expect(SettingsWords.duplicated("Run copy") == "Made Run copy." && SettingsWords.duplicated(nil) == "Made a copy.")
        #expect(SettingsWords.archived("Run", true) == "Run is archived. Its history stays.")
        #expect(SettingsWords.archived("Run", false) == "Run is back in your trackers.")
        #expect(SettingsWords.deleted("Run") == "Deleted Run." && SettingsWords.notDeleted("Run") == "Couldn't delete Run. Try again.")
        let many = SettingsWords.confirmDelete("Run", entries: 1200, locale: Self.locale)
        #expect(many.title == "Delete Run?" && many.keep == "Keep it" && many.go == "Delete")
        #expect(many.detail == "This deletes Run and its 1,200 entries from your account. It can't be undone.")
        #expect(SettingsWords.confirmDelete("Run", entries: 1, locale: Self.locale).detail == "This deletes Run and its 1 entry from your account. It can't be undone.")
        #expect(SettingsWords.confirmDelete("this tracker", entries: 0, locale: Self.locale).detail == "This deletes this tracker from your account. It can't be undone.")
        #expect(SettingsWords.name(Self.tracker(.number, #"{"name":""}"#)) == "this tracker")
    }

    // MARK: - Details

    @Test func theNamesExample() {
        #expect(SettingsWords.nameExample(TrackerDraft(#"{"substrate":"number","inputMethod":"counter"}"#)) == "Water")
        #expect(SettingsWords.nameExample(Self.workout("swim", ["distance"])) == "Swimming")
        #expect(SettingsWords.nameExample(Self.workout("skate", ["distance"])) == "Running")
        #expect(SettingsWords.nameExample(TrackerDraft(#"{"substrate":"number","inputMethod":"value","connection":{"collection":"app.bsky.feed.post","metric":"count"}}"#))
            == "Bluesky posts")
    }

    @Test func theQuestionsExample() {
        #expect(SettingsWords.questionExample(TrackerDraft(#"{"substrate":"number","inputMethod":"counter","config":{"unit":"cups"}}"#), viewer: Self.metric)
            == "How many cups today?")
        #expect(SettingsWords.questionExample(Self.workout("ride", ["distance"]), viewer: Self.metric) == "Did you ride today?")
        // One that logs itself is never asked.
        #expect(SettingsWords.questionExample(TrackerDraft(#"{"substrate":"number","inputMethod":"value","connection":{"collection":"app.bsky.feed.post"}}"#),
                                              viewer: Self.metric) == nil)
    }

    @Test func theSportsOffered() {
        let six = ["run", "ride", "swim", "walk", "hike", "row"]
        #expect(SettingsWords.sportOptions("ride").map(\.value) == six)
        #expect(SettingsWords.sportOptions("ride").map(\.label) == ["Run", "Ride", "Swim", "Walk", "Hike", "Row"])
        let unsaid = SettingsWords.sportOptions(nil)
        #expect(unsaid.map(\.value) == [""] + six && unsaid[0].label == "Choose one" && unsaid[0].disabled)
        let theirs = SettingsWords.sportOptions(" skate ")
        #expect(theirs.map(\.value) == ["skate"] + six && theirs[0].label == "Skate" && !theirs[0].disabled)
    }

    // MARK: - A workout's columns

    @Test func eachColumnsUnit() {
        let keys = ["distance", "moving", "elevation", "hr", "cadence", "calories"]
        let run = SettingsWords.unitsByKey(Self.workout("run", keys), viewer: Self.metric)
        #expect(run == ["distance": "km", "elevation": "m", "hr": "bpm", "hrMax": "bpm", "cadence": "spm", "calories": "kcal"])
        let ride = SettingsWords.unitsByKey(Self.workout("ride", ["distance"], .imperial), viewer: Self.imperial)
        #expect(ride["distance"] == "mi" && ride["elevation"] == "ft" && ride["cadence"] == "rpm" && ride["moving"] == nil)
        #expect(SettingsWords.unitsByKey(Self.workout("swim", ["distance"], .imperial), viewer: Self.imperial)["distance"] == "yd")
    }

    @Test func aColumnsUnitPin() throws {
        let swim = Self.workout("swim", ["distance", "hr"])
        let rows = try #require(swim.config.fields)
        let sport = Workout.sportOf(TrackerForm.shapeOf(swim, system: .imperial).workout)
        let choice = try #require(SettingsWords.unitChoice(rows[0], sport: sport, current: "yd", system: .imperial))
        #expect(choice.value == "yd" && choice.options.map(\.value) == ["m", "yd"])
        // The unit the sport reads on their system is no pin: the system's own.
        #expect(choice.pick("yd") == "mi" && choice.pick("m") == "m")
        // A pin made elsewhere is shown, first.
        let pinned = try #require(SettingsWords.unitChoice(rows[0], sport: sport, current: "km", system: .metric))
        #expect(pinned.value == "km" && pinned.options.map(\.value) == ["km", "m", "yd"] && pinned.pick("m") == "km")
        #expect(SettingsWords.unitChoice(rows[1], sport: sport, current: "bpm", system: .metric) == nil)
        #expect(SettingsWords.unitChoice(nil, sport: sport, current: nil, system: .metric) == nil)
        #expect(SettingsWords.columnCardsName(units: true, who: true) == "Each column’s unit and who can see it")
        #expect(SettingsWords.columnCardsName(units: true, who: false) == "Each column’s unit")
        #expect(SettingsWords.columnCardsName(units: false, who: true) == "Who can see each column")
    }

    // MARK: - How it will look

    @Test func thePictureInWords() {
        let details = TrackerRowDetails(lines: [
            .init(id: "a", label: "This week’s distance", text: "57.50 km", target: "at least 60 km"),
            .init(id: "b", label: "Longest ride", text: "44.30 km"),
            .init(id: "c", label: "Speed", text: "22.5 km/h", target: "at least 25 km/h"),
        ], more: "and 1 more")
        #expect(SettingsWords.details(details)
            == "This week’s distance 57.50 km, at least 60 km; Longest ride 44.30 km; Speed 22.5 km/h, at least 25 km/h; and 1 more")

        var water = TrackerDraft(#"{"substrate":"number","inputMethod":"counter","name":"Water","config":{"unit":"glasses"}}"#)
        func model(_ d: TrackerDraft, _ subtitle: String) -> PreviewModel {
            TrackerForm.previewModel(d, subtitle: subtitle, viewer: Self.metric, locale: Self.locale)
        }
        func words(_ d: TrackerDraft) -> String {
            SettingsWords.goalWords(d, viewer: Self.metric, now: Self.now, cal: Self.cal, locale: Self.locale)
        }
        #expect(words(water) == "No goal yet")
        water.goal = Goal(raw: StoreVectors.object(#"{"type":"reach","aggregation":"sum","direction":"increase","targetValue":8,"period":"day"}"#))
        #expect(words(water) == "8 glasses a day, in total")
        let m = model(water, words(water))
        #expect(SettingsWords.preview(m, board: SettingsWords.board(m))
            == "Water. In the check-in it asks: How many glasses today? In your list: 8 glasses a day, in total. On your board: 0 glasses today.")
        #expect(SettingsWords.preview(m, board: SettingsWords.board(m, live: "Water, 5 glasses today"), details: TrackerRowDetails(lines: [.init(id: "a", label: "Most", text: "9")]), checkin: false)
            == "Water. In your list: 8 glasses a day, in total. Under it: Most 9. On your board: Water, 5 glasses today.")
        // A picture with no lines says none.
        #expect(!SettingsWords.preview(m, board: "", details: TrackerRowDetails(lines: [])).contains("Under it"))
        #expect(words(TrackerDraft(#"{"substrate":"project"}"#)) == "No steps yet")
        #expect(SettingsWords.emptyCard(.project) == "Your steps go here" && SettingsWords.emptyCard(.form) == "Your columns go here")
        #expect(SettingsWords.emptyCard(.game) == "Your scores go here" && SettingsWords.emptyCard(.choice) == "Your words go here")
        #expect(SettingsWords.emptyCard(.amount) == nil)
    }

    @Test func wheresTonightsCardOpens() throws {
        let flow = CheckinFlow(model: CheckinModel(cal: Self.cal), words: DateWords(locale: Self.locale, cal: Self.cal), locale: Self.locale, viewer: Self.imperial)
        func start(_ kind: KindID, _ t: TrackerRef, _ entries: [EntryRef]) -> String? {
            SettingsWords.cardStart(kind, t, entries: entries, flow: flow, now: Self.now, cal: Self.cal, viewer: Self.imperial)
        }
        let today = [StoreVectors.row("entry", "e", ["date": "2026-10-18", "value": 5000])]
        #expect(start(.count, Self.tracker(.number, #"{"inputMethod":"counter"}"#), []) == "0")
        #expect(start(.count, Self.tracker(.number, #"{"inputMethod":"counter"}"#), today) == "5000")
        // 5 km as its owner reads it.
        #expect(start(.amount, Self.tracker(.number, #"{"inputMethod":"value","dimension":"distance","unit":"m","scale":3}"#), [
            StoreVectors.row("entry", "e", ["date": "2026-10-18", "value": 5_000_000]),
        ]) == "3.11")
        #expect(start(.amount, Self.tracker(.number, #"{"inputMethod":"value","unit":"kg","scale":1}"#), today) == "500.0")
        #expect(start(.yesno, Self.tracker(.number, #"{"inputMethod":"toggle"}"#), today) == nil)
    }
}
