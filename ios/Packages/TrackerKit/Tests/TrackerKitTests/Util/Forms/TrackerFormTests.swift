// docs/ios/port/05-utils-trackers.md §5.3 (`utils/trackerForm.js`): the kinds,
// what stops a step, the words, the ideas and the preview, and §3.3a's Apple
// Health locks. `scripts/check-tracker-form.mjs` and `check-goal-pace.mjs`'s
// groups on them, computed by Node 22, `TZ=Europe/London`, en-US. Its
// settings, measures, metrics, column and workout groups have files of their
// own beside this one.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerFormTests {
    typealias X = FormsFixture
    typealias F = TrackerForm

    private static let cal = FormsFixture.cal
    private static let locale = FormsFixture.locale
    private static let metric = FormsFixture.metric
    /// `NOW_P`: Thursday 17 December 2026.
    private static let now = FormsFixture.at("2026-12-17T12:00:00Z")
    private static let personal = "at:space/did:plc:x/app.ethogram.personal/self"

    private func stop(_ step: FormStep, _ d: TrackerDraft) -> String { F.stepBlocker(step, d, cal: Self.cal) }
    private func reach(_ step: FormStep, _ d: TrackerDraft) -> FormStep { F.reachableStep(step, d, cal: Self.cal) }
    private func create(_ d: TrackerDraft) -> String { F.createBlocker(d, cal: Self.cal) }
    private func save(_ d: TrackerDraft, _ storedKeys: Set<String> = []) -> String {
        F.settingsBlocker(d, storedKeys: storedKeys, cal: Self.cal)
    }
    private func preview(_ d: TrackerDraft) -> PreviewModel { F.previewModel(d, viewer: Self.metric, locale: Self.locale) }
    private func value(_ step: FormStep, _ d: TrackerDraft, _ visibility: TrackerVisibility? = nil, space: String? = nil) -> String {
        F.stepValue(step, d, visibility: visibility, space: space, viewer: Self.metric, now: Self.now, cal: Self.cal,
                    locale: Self.locale)
    }

    // MARK: - The kinds

    @Test func theKinds() throws {
        #expect(F.kinds.count == 12)
        #expect(F.kinds.map(\.id) == [.yesno, .count, .amount, .rating, .time, .notes, .form, .workout, .project, .game, .books, .films])
        let form = try #require(F.kind(byId: "form")), workout = try #require(F.kind(byId: "workout"))
        #expect(!form.sub.lowercased().contains("workout"))
        #expect(workout.title == "A workout" && workout.sub == "Runs, rides, swims" && workout.icon == "run")
        let code = ["substrate", "number", "dataset", "list", "toggle", "counter", "scorecard", "composer", "inputmethod"]
        for kind in F.kinds + [F.autoKind] {
            let words = "\(kind.title) \(kind.sub)"
            #expect(!words.contains("\u{2014}"))
            #expect(Set(words.lowercased().split { !$0.isLetter }.map(String.init)).isDisjoint(with: code))
            #expect(GlyphName(rawValue: kind.icon) != nil)
        }
        #expect(F.autoKind == KindDef(id: .auto, title: "From another app", sub: "Logs itself from Bluesky posts or teal.fm plays", icon: "plug"))
        #expect(F.kind(byId: "auto") == F.autoKind)
        // 25's card is the grid's own, not one of the web's kinds.
        #expect(F.kind(byId: "health") == F.healthKind && !F.kinds.contains(F.healthKind) && F.kind(byId: "habit") == nil)
    }

    @Test func eachKindIsOneTrackerAndInput() {
        let want: [(KindID, Substrate, InputMethod?)] = [
            (.yesno, .number, .toggle), (.count, .number, .counter), (.amount, .number, .value), (.rating, .number, .rating),
            (.time, .time, .clock), (.notes, .list, .note), (.form, .dataset, .form), (.workout, .dataset, .form),
            (.project, .project, nil), (.game, .game, .scorecard), (.books, .number, .value), (.films, .number, .value),
            (.auto, .number, .value),
        ]
        #expect(Set(want.map(\.0)) == Set(F.kinds.map(\.id) + [.auto]))
        for (id, substrate, input) in want {
            let d = X.pick(id)
            #expect(d.substrate == substrate && d.inputMethod == input, "\(id)")
            #expect(F.kindOf(d) == id)
        }
        #expect(X.pick(.workout).config.entryMode == "workout")
        #expect(X.pick(.auto).connection != nil)
        #expect(X.pick(.auto, from: X.pick(.yesno)).inputMethod == .value)
        #expect(F.kindOf(.empty) == nil)
        // From Apple Health: no kind of tracker until step 2 says what it reads.
        let health = X.pick(.health, from: X.pick(.amount).with(#"{"name":"Run"}"#))
        #expect(health.substrate == nil && F.kindOf(health) == nil && F.pickedKind(health) == .health && health.name == "Run")
    }

    @Test func pickingKeepsWhatWasTyped() {
        let d = X.pick(.amount).with(#"{"name":"Run","color":"brick","prompt":"How far did you run?","config":{"unit":"km","scale":1},"goal":{"type":"reach","targetValue":200}}"#)
        #expect(X.pick(.amount, from: d) == d)
        let other = X.pick(.count, from: d)
        #expect(other.name == "Run" && other.color == "brick" && other.prompt == "How far did you run?")
        #expect(other.goal == nil && (other.config.unit ?? "").isEmpty)
        let form = X.pick(.form)
        #expect(form.config.fields?.count == 1 && form.config.fields?.first?.id.isEmpty == false)
        #expect(X.pick(.game).config.roundFields?.allSatisfy { !$0.id.isEmpty } == true)
        #expect(X.pick(.project).config.milestones?.count == 1)
    }

    @Test func notes() {
        let d = X.pick(.notes)
        let word = F.setNoteStyle(d, .choice)
        #expect(word.inputMethod == .choice && word.config.vocabulary == [])
        #expect(F.setNoteStyle(d, .composer).inputMethod == .composer)
        #expect(F.setNoteStyle(d, .clock) == d)
        #expect(F.kindOf(word) == .notes)
        #expect(F.inputWords(F.setNoteStyle(d, .composer)) == "A page")
    }

    // MARK: - Books and Films (D-31)

    private static let bookhive = """
    {"collection":"buzz.bookhive.book","metric":"count","dateField":"finishedAt",
     "filters":[{"path":"status","op":"eq","equals":"buzz.bookhive.defs#finished"}]}
    """
    private static let popfeed = """
    {"collection":"social.popfeed.feed.log","metric":"count","dateField":"experiencedOn",
     "filters":[{"path":"creativeWorkType","op":"eq","equals":"movie"}]}
    """

    @Test func booksAndFilms() {
        let books = X.pick(.books), films = X.pick(.films)
        #expect(books == TrackerDraft("""
            {"substrate":"number","inputMethod":"value","presetId":"measurement","name":"Books","icon":"📚",
             "config":{"scale":0,"unit":"books"},"connection":\(Self.bookhive),"connectionBackfill":true}
            """))
        #expect(films == TrackerDraft("""
            {"substrate":"number","inputMethod":"value","presetId":"measurement","name":"Films","icon":"🎬",
             "config":{"scale":0,"unit":"films"},"connection":\(Self.popfeed),"connectionBackfill":true}
            """))
        #expect(X.pick(.films, from: books) == films)
        #expect(X.pick(.books, from: books) == books)
        // The name it filled in follows; a typed one stays.
        #expect(X.pick(.films, from: books.with(#"{"name":"Reading 2027"}"#)).name == "Reading 2027")
        #expect(X.pick(.books, from: TrackerDraft(#"{"name":"  Films  "}"#)).name == "Books")
        #expect(X.pick(.books, from: TrackerDraft(#"{"name":"films"}"#)).name == "films")

        let auto = X.pick(.auto, from: books)
        #expect(F.kindOf(auto) == .auto)
        #expect(auto.connection?.raw == ["metric": "count", "dateField": "createdAt"] && !auto.connectionBackfill)
        #expect(auto.name == "Books" && auto.config.unit == "books" && auto.config.scale == 0 && auto.goal == nil)
        let amount = X.pick(.amount, from: books)
        #expect(F.kindOf(amount) == .amount && amount.connection == nil && amount.name == "Books")
        // check-tracker-form: Books and Films start on theirs, which goes
        // with them; so Books can be made as it starts (D-37).
        #expect(books.icon == "📚" && films.icon == "🎬" && amount.icon == "" && auto.icon == "")
        #expect(create(books) == "")

        #expect(F.logsItself(kind: .books) && F.logsItself(kind: .films) && F.logsItself(kind: .auto))
        #expect(!F.logsItself(kind: .amount) && !F.logsItself(kind: nil))
        #expect(F.inputWords(books) == "Kept in Bookhive" && F.inputWords(films) == "Kept in Popfeed")
        #expect(F.kind(byId: "books")?.icon == "book" && F.kind(byId: "films")?.icon == "film")
        #expect(value(.kind, books) == "Books" && value(.kind, films) == "Films" && value(.goal, books) == "No goal")
        // Another client's Popfeed count: films only when it counts films.
        let shows = X.pick(.auto).with(#"{"connection":\#(Self.popfeed.replacingOccurrences(of: "movie", with: "tv_show"))}"#)
        #expect(F.kindOf(shows) == .auto)
        // One set up by hand stays in From another app's form; stored, it is Films.
        var hand = X.pick(.auto, from: books)
        hand.connection = films.connection
        #expect(F.kindOf(hand) == .auto && hand.connectionByHand && F.kindOf(X.pick(.films, from: hand)) == .films)
        #expect(F.kindOf(X.draft(X.tracker(.number, "hand", X.built(hand, now: Self.now)))) == .films)
        #expect(create(hand.with(#"{"space":"\#(Self.personal)"}"#)) == "Books and films can’t go in a private space")
    }

    @Test func pickingBooksOverAnotherKind() {
        let pages = X.pick(.amount).with("""
            {"name":"Pages","color":"moss","prompt":"How many pages?","goal":{"type":"reach","targetValue":300},
             "config":{"unit":"pages","scale":0,"presets":[{"id":"a","value":"5","op":"add"},{"id":"b","value":"10","op":"add"}]}}
            """)
        let kept = X.pick(.books, from: pages)
        #expect(kept.name == "Pages" && kept.color == "moss" && kept.prompt == "How many pages?")
        #expect(kept.goal == nil && kept.presetId == "measurement")
        // Nothing logs one by hand, so the quick picks don't come along.
        #expect(kept.config == TrackerDraft(#"{"config":{"scale":0,"unit":"books"}}"#).config)
        #expect(X.built(kept, now: Self.now) == X.object("""
            {"name":"Pages","prompt":"How many pages?","icon":"📚","color":"moss","inputMethod":"value","unit":"books","scale":0,
             "connection":{"collection":"buzz.bookhive.book","metric":"count","dateField":"finishedAt",
              "filters":[{"path":"status","op":"eq","equals":"buzz.bookhive.defs#finished"}],"connectedAt":"2026-12-17T12:00:00.000Z"}}
            """))

        let plain = TrackerDraft(#"{"config":{"scale":0,"unit":"books"}}"#).config
        let measured = X.pick(.books, from: X.pick(.amount).with(#"{"config":{"dimension":"distance","unitPick":"km"},"goal":{"type":"reach","targetValue":3}}"#))
        #expect(measured.config == plain && measured.goal == nil)
        let films = X.pick(.films, from: X.pick(.yesno))
        #expect(films.name == "Films" && films.config == TrackerDraft(#"{"config":{"scale":0,"unit":"films"}}"#).config)
        let running = X.pick(.books, from: F.pickSport(X.pick(.workout), "run", system: .metric))
        #expect(running.substrate == .number && running.name == "Running" && running.config == plain && running.metrics == nil)
        // The sport's emoji gives way to Books'.
        #expect(running.icon == "📚" && films.icon == "🎬")

        #expect(X.built(X.pick(.books), now: Self.now) == X.object("""
            {"name":"Books","icon":"📚","inputMethod":"value","unit":"books","scale":0,
             "connection":{"collection":"buzz.bookhive.book","metric":"count","dateField":"finishedAt",
              "filters":[{"path":"status","op":"eq","equals":"buzz.bookhive.defs#finished"}],"connectedAt":"2026-12-17T12:00:00.000Z"}}
            """))
    }

    @Test func booksNeverGoInASpace() {
        let books = X.pick(.books), inSpace = books.with(#"{"space":"\#(Self.personal)"}"#)
        let words = "Books and films can’t go in a private space"
        #expect(create(books) == "")
        #expect(create(inSpace) == words && save(inSpace) == words && stop(.details, inSpace) == words)
        #expect(reach(.who, inSpace) == .details)
    }

    @Test func storedBooksReadBack() {
        let stored = X.tracker(.number, "books", X.built(X.pick(.books), now: Self.now))
        let d = X.draft(stored)
        #expect(F.kindOf(d) == .books && F.inputWords(d) == "Kept in Bookhive")
        #expect(F.locks(for: stored, count: 3) == Locks(count: 3, inputMethod: true, scale: true, dimension: true))
    }

    @Test func booksAndFilmsPreview() {
        #expect(preview(X.pick(.books)) == PreviewModel(
            name: "Books", color: "grey", question: "How many books today?", card: .init(kind: .auto, source: "Bookhive books"),
            row: .init(subtitle: "No goal yet", action: "Add"),
            tile: .init(value: "", unit: "", note: "Fills in once it’s made", chart: .none)))
        #expect(preview(X.pick(.films)) == PreviewModel(
            name: "Films", color: "grey", question: "How many films today?", card: .init(kind: .auto, source: "Popfeed diary"),
            row: .init(subtitle: "No goal yet", action: "Log"),
            tile: .init(value: "", unit: "", note: "Fills in once it’s made", chart: .none)))
        func glyph(_ d: TrackerDraft) -> GlyphName { TrackerGlyph.name(for: TrackerGlyph.draftAsTracker(d)) }
        #expect(glyph(X.pick(.books)) == .book && glyph(X.pick(.films)) == .film)
        let renamed = #"{"name":"What I watched"}"#
        #expect(glyph(X.pick(.books).with(renamed)) == .book && glyph(X.pick(.films).with(renamed)) == .film)
    }

    // MARK: - Steps

    @Test func whatStopsNext() {
        let amount = X.pick(.amount)
        #expect(stop(.kind, .empty) == "Pick a kind to continue")
        #expect(stop(.kind, amount) == "")
        #expect(stop(.details, amount) == "Name it to continue")
        // Every new tracker has an emoji of its own (D-37), asked after its name.
        let named = amount.with(#"{"name":"Run"}"#)
        #expect(stop(.details, named) == F.emojiBlocker && F.emojiBlocker == "Pick an emoji to continue")
        #expect(stop(.details, named.with(#"{"icon":"PenLine"}"#)) == F.emojiBlocker, "a legacy icon name is no emoji")
        #expect(stop(.details, named.with(#"{"icon":"🏃"}"#)) == "")
        // A tracker made before it saves without one.
        #expect(F.createBlocker(named, emoji: false, cal: Self.cal) == "" && save(named) == "")
        #expect(stop(.goal, amount) == "" && stop(.who, amount) == "")
        #expect(stop(.details, X.pick(.form).with(#"{"name":"Strength"}"#)) == "Name your column to continue")
        #expect(stop(.details, X.pick(.rating).with(#"{"name":"Mood","icon":"🙂","config":{"rating":{"min":5,"max":1}}}"#)).hasPrefix("Make the top"))
        let auto = X.pick(.auto).with(#"{"name":"Posts","icon":"💬"}"#)
        #expect(stop(.details, auto) == "Pick where it counts from to continue")
        func counting(_ collection: String) -> TrackerDraft {
            var d = auto
            d.connection?.raw["collection"] = .string(collection)
            return d
        }
        #expect(stop(.details, counting("posts")).hasPrefix("Name the records"))
        #expect(stop(.details, counting("app.bsky.feed.post")) == "")
        #expect(reach(.goal, .empty) == .kind && reach(.goal, amount) == .details)
        #expect(reach(.who, named.with(#"{"icon":"🏃"}"#)) == .who)
        #expect(reach(.who, named) == .details, "one with no emoji goes back for it")
    }

    @Test func pathsAndSteps() {
        let paths = [("", "kind"), ("details", "details"), ("/who/", "who"), ("all", "all")]
        for (path, step) in paths { #expect(F.step(forPath: path) == step) }
        #expect(F.step(forPath: "nope") == nil)
        #expect(F.path(for: "kind") == "" && F.path(for: "goal") == "goal" && F.path(for: "all") == "all")
    }

    @Test func theStepListSaysWhatWasChosen() {
        let d = X.pick(.amount).with(#"{"name":"Run","config":{"unit":"km","scale":1}}"#)
        #expect(value(.kind, d) == "An amount" && value(.details, d) == "Run" && value(.goal, d) == "No goal")
        #expect(value(.goal, d.with(#"{"goal":{"type":"reach","aggregation":"sum","targetValue":200,"period":"week","scope":"current"}}"#))
            == "20 km a week, in total")
        #expect(value(.who, d, .unlisted) == "Off your profile" && value(.who, d, .public) == "Public")
        #expect(value(.who, d, space: "at://x") == "A private space")
    }

    // MARK: - Checkpoints

    private static let books = """
    "type":"reach","aggregation":"sum","direction":"increase","targetValue":24,
    "deadline":"2026-12-31T00:00:00.000Z","startDate":"2026-01-01T00:00:00.000Z"
    """
    private static let booksGoal = """
    {\(books),"checkpoints":[{"value":10,"date":"2026-06-30T00:00:00.000Z"},{"value":20,"name":"Almost there"}]}
    """

    @Test func aMarkedCheckpointStopsSaving() {
        func goal(_ checkpoints: String) -> Goal {
            Goal(raw: X.object(#"{"type":"reach","aggregation":"sum","targetValue":24,"checkpoints":\#(checkpoints)}"#))
        }
        #expect(F.checkpointBlockerText == "Fix the marked checkpoint to continue")
        #expect(F.checkpointBlocker(goal(#"[{"value":30}]"#), cal: Self.cal) == F.checkpointBlockerText)
        #expect(F.checkpointBlocker(goal(#"[{"value":30},{"value":40}]"#), cal: Self.cal) == "Fix the 2 marked checkpoints to continue")
        #expect(F.checkpointBlocker(goal(#"[{"value":3}]"#), cal: Self.cal) == "" && F.checkpointBlocker(nil, cal: Self.cal) == "")
        var d = TrackerDraft.empty
        d.goal = goal(#"[{"value":30},{"value":40}]"#)
        #expect(stop(.goal, d) == "Fix the 2 marked checkpoints to continue")

        let draft = TrackerDraft("""
            {"name":"Books","icon":"📚","substrate":"number","inputMethod":"value","config":{"unit":"books","scale":0},
             "goal":{\(Self.books),"checkpoints":[{"value":30}]}}
            """)
        #expect(create(draft) == F.checkpointBlockerText)
        #expect(F.createBlocker(draft, goal: false, cal: Self.cal) == "")
        #expect(save(draft) == "Fix the marked checkpoint to save")
        #expect(stop(.details, draft) == "" && stop(.goal, draft) == F.checkpointBlockerText && stop(.who, draft) == "")
        // Past the target, and after its date.
        let late = draft.with(#"{"goal":{\#(Self.books),"checkpoints":[{"value":30},{"value":5,"date":"2027-01-03T00:00:00.000Z"}]}}"#)
        #expect(save(late) == "Fix the 2 marked checkpoints to save")
        let nameless = draft.with(#"{"name":""}"#)
        #expect(save(nameless) == "Name it to save" && create(nameless) == "Name it to continue")
        #expect(FormStep.allCases.map { reach($0, draft) } == [.kind, .details, .goal, .goal])
        #expect(reach(.who, draft.with(#"{"goal":\#(Self.booksGoal)}"#)) == .who)
        #expect(reach(.who, nameless) == .details)
    }

    // MARK: - Goal lines

    private func line(_ goal: String?, _ shape: DraftShape) -> String {
        F.goalLine(for: goal.map { Goal(raw: X.object($0)) }, shape: shape, viewer: Self.metric, now: Self.now, cal: Self.cal,
                   locale: Self.locale)
    }

    @Test func goalLines() {
        func amount(_ unit: String, _ scale: Int = 1) -> DraftShape {
            DraftShape(substrate: .number, inputMethod: .value, unit: unit, scale: scale)
        }
        let run = amount("km"), list = DraftShape(substrate: .list), game = DraftShape(substrate: .game)
        let choice = DraftShape(substrate: .list, inputMethod: .choice)
        let form = DraftShape(substrate: .dataset, fields: [FieldDef(raw: ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 1])])
        let rows: [(String?, DraftShape, String)] = [
            (#"{"type":"streak","cadence":{"frequency":"daily"}}"#, run, "Every day"),
            (#"{"type":"streak","cadence":{"frequency":"weekly","timesPerPeriod":3}}"#, run, "3 times a week"),
            (#"{"type":"reach","aggregation":"mean","targetValue":80}"#, amount("hrs"), "8 hrs a day on average"),
            (#"{"type":"reach","aggregation":"latest","targetValue":715}"#, amount("kg"), "71.5 kg, the latest one"),
            (#"{"type":"reach","aggregation":"sum","targetValue":1000}"#, run, "100 km in all"),
            (#"{"type":"reach","aggregation":"latest","targetValue":8}"#, DraftShape(substrate: .number, inputMethod: .counter, unit: "glasses"), "8 glasses a day"),
            (#"{"type":"reach","aggregation":"latest","targetValue":8,"cadence":{"frequency":"daily"}}"#, amount("glasses", 0), "8 glasses a day"),
            (#"{"type":"range","min":70,"max":90}"#, amount("hrs"), "7 to 9 hrs"),
            (#"{"type":"limit","targetValue":20,"cadence":{"frequency":"daily"}}"#, amount("coffees"), "Under 2 coffees a day"),
            (#"{"type":"reach","basis":"count","targetValue":10}"#, list, "10 notes in all"),
            (#"{"type":"reach","basis":"count","targetValue":10}"#, choice, "10 picks in all"),
            (#"{"type":"reach","basis":"count","targetValue":1}"#, game, "1 match in all"),
            (#"{"type":"limit","targetValue":0,"cadence":{"frequency":"daily"}}"#, DraftShape(substrate: .number, inputMethod: .toggle), "Not once a day"),
            (#"{"type":"reach","aggregation":"sum","targetValue":18000,"period":"week"}"#, DraftShape(substrate: .time), "5h a week, in total"),
            (#"{"type":"reach","basis":"field","key":"weight","aggregation":"latest","targetValue":1000}"#, form, "100 kg, the latest one"),
            (nil, run, ""),
        ]
        for (goal, shape, words) in rows { #expect(line(goal, shape) == words) }
    }

    /// One of what a source counts reads singular, a unit typed by hand as typed.
    @Test func goalLinesOfOne() {
        var posts = DraftShape(substrate: .number, inputMethod: .value, unit: "posts")
        let cap = #"{"type":"limit","targetValue":1,"cadence":{"frequency":"daily"}}"#
        #expect(line(cap, posts) == "Under 1 posts a day")
        posts.connection = ConnectionConfig(json: ["collection": "app.bsky.feed.post", "metric": "count"])
        #expect(line(cap, posts) == "Under 1 post a day")
        #expect(line(#"{"type":"reach","aggregation":"sum","period":"week","targetValue":1}"#, posts) == "1 post a week, in total")
        #expect(line(#"{"type":"limit","targetValue":2}"#, posts) == "Under 2 posts a day")
    }

    /// A goal's date ends the line; from the start, it names both days.
    @Test func goalLinesWithADate() {
        let books = DraftShape(substrate: .number, inputMethod: .value, unit: "books")
        let kg = DraftShape(substrate: .number, inputMethod: .value, unit: "kg", scale: 1)
        let notes = DraftShape(substrate: .list, inputMethod: .note)
        let form = DraftShape(substrate: .dataset), runs = DraftShape(substrate: .dataset, entryMode: "workout", sport: "run")
        let by = #""deadline":"2026-12-31T00:00:00.000Z""#
        let body = #""type":"reach","aggregation":"sum","direction":"increase","targetValue":24"#
        let rows: [(String, DraftShape, String)] = [
            (Self.booksGoal, books, "24 books in all by Dec 31"),
            (#"{"type":"reach","basis":"count","targetValue":30,\#(by)}"#, notes, "30 notes in all by Dec 31"),
            (#"{\#(Self.books),"countFrom":"start"}"#, books, "24 books from Jan 1 to Dec 31"),
            (#"{\#(body),"startDate":"2026-01-01T00:00:00.000Z","countFrom":"start","checkpoints":[{"value":10}]}"#, books, "24 books since Jan 1"),
            (#"{"type":"reach","basis":"count","targetValue":30,"countFrom":"start","startDate":"2026-11-01T00:00:00.000Z",\#(by)}"#, notes, "30 notes from Nov 1 to Dec 31"),
            (#"{"type":"reach","aggregation":"latest","direction":"decrease","targetValue":750,\#(by)}"#, kg, "75 kg by Dec 31"),
            (#"{"type":"reach","aggregation":"latest","direction":"decrease","targetValue":750}"#, kg, "75 kg, the latest one"),
            (#"{"type":"reach","basis":"count","targetValue":20,\#(by)}"#, DraftShape(substrate: .game), "20 matches in all by Dec 31"),
            (#"{"type":"reach","basis":"count","targetValue":20,\#(by)}"#, form, "20 rows in all by Dec 31"),
            (#"{"type":"reach","basis":"count","targetValue":20,\#(by)}"#, runs, "20 runs in all by Dec 31"),
            (#"{"type":"reach","basis":"count","targetValue":1}"#, DraftShape(substrate: .list, inputMethod: .choice), "1 pick in all"),
            (#"{"type":"reach","basis":"count","targetValue":2}"#, DraftShape(substrate: .list, inputMethod: .composer), "2 entries in all"),
            // No start day to count from: the tracker's page has one, a shape hasn't.
            (#"{\#(body),\#(by),"countFrom":"start"}"#, books, "24 books in all by Dec 31"),
        ]
        for (goal, shape, words) in rows { #expect(line(goal, shape) == words) }
    }

    @Test func aFirstGoal() throws {
        func start(_ type: GoalType, _ shape: DraftShape) -> Goal? { F.defaultGoal(type, shape: shape, viewer: Self.metric) }
        let run = DraftShape(substrate: .number, inputMethod: .value, scale: 1)
        let reach = try #require(start(.reach, run))
        #expect(reach.targetValue == 100 && reach.period == .week && reach.aggregation == .sum)
        #expect(start(.reach, DraftShape(substrate: .list))?.basis == .count)
        // Its top: the goal form's.
        #expect(start(.reach, DraftShape(substrate: .number, inputMethod: .rating)) == nil)
        #expect(start(.limit, DraftShape(substrate: .time))?.targetValue == 3600)
        #expect(start(.streak, DraftShape(substrate: .number))?.cadence?.frequency == .daily)
    }

    // MARK: - Ideas

    private static let catalogue = OnboardingPresets.order.compactMap(OnboardingPresets.preset)
    private func idea(_ id: String, _ viewer: UnitsViewer = FormsFixture.metric) throws -> TrackerDraft {
        try #require(F.draftFromIdea(OnboardingPresets.preset(id), now: Self.now, viewer: viewer, cal: Self.cal))
    }

    @Test func searchingIdeas() throws {
        func found(_ q: String, _ list: [OnboardingPreset] = Self.catalogue, _ limit: Int = 6) -> [OnboardingPreset] {
            F.searchIdeas(q, list, limit: limit)
        }
        #expect(found("water").first?.name == "Water")
        #expect(found("sleep").contains { $0.name == "Sleep" })
        #expect(found("w").isEmpty)
        let names = found("read", Self.catalogue, 20).map { $0.name.lowercased() }
        #expect(!names.isEmpty && Set(names).count == names.count)

        // New tracker searches no workout and no bike maintenance.
        let search = OnboardingPresets.searchPresets
        #expect(!search.contains { $0.id.hasPrefix("workout-") || $0.id == "cycling-maintenance" })
        #expect(search.count == Self.catalogue.count - 7)
        let typed = [
            "li": "Morning livestock check, Plant 50 seedlings, Strength log, Workout timer, Read 20 minutes, Spring planting",
            "fo": "Focus hours, Focus timer, Water, Games played, Practice timer, Race training plan",
            "ev": "Write every day, Bookshelf, Writing log, Films watched, Read 20 minutes, Run 100 km this month",
            "pa": "Pages per day, Term paper, Plan a birthday party, Writing log, Words per day, Fill a sketchbook",
        ]
        for (q, list) in typed { #expect(found(q, search).map(\.name).joined(separator: ", ") == list) }
        func ids(_ q: String, _ list: [OnboardingPreset]) -> [String] { found(q, list).map(\.id) }
        #expect(ids("run", search) == ["athlete-run", "engineer-log", "gardener-log"])
        #expect(ids("bike", search) == [])
        #expect(ids("li", search) == ["farmer-chores", "gardener-seedlings", "athlete-strength", "athlete-timer", "reader-daily", "farmer-planting"])
        #expect(ids("run", Self.catalogue) == ["workout-run", "athlete-run", "engineer-log", "gardener-log"])
        #expect(ids("bike", Self.catalogue) == ["cycling-maintenance", "workout-ride"])
        #expect(ids("li", Self.catalogue) == ["farmer-chores", "workout-ride", "gardener-seedlings", "workout-hike", "workout-row", "athlete-strength"])
    }

    @Test func anIdeaBecomesADraft() throws {
        let water = try idea("gen-water")
        #expect(water.name == "Water" && F.kindOf(water) == .count && water.config.unit == "glasses")
        // The account's default decides who sees it.
        #expect(water.visibility == nil)
        func words(_ id: String, _ viewer: UnitsViewer = FormsFixture.metric) throws -> String {
            F.ideaWords(try #require(OnboardingPresets.preset(id)), viewer: viewer)
        }
        #expect(try words("gen-water") == "A count · glasses")
        #expect(try words("workout-run") == "A workout" && words("cycling-maintenance") == "Notes")
        #expect(try words("athlete-strength") == "A form" && words("farmer-rain") == "An amount · mm")
        #expect(try words("farmer-rain", X.imperial) == "An amount · in")
    }

    // MARK: - The preview

    @Test func anAmountsPreview() {
        let text = """
            {"name":"Run","color":"brick","prompt":"How far did you run?","config":{"unit":"km","scale":1,
             "presets":[{"id":"a","value":"5","op":"set"},{"id":"b","value":"10","op":"set"}]}}
            """
        let d = X.pick(.amount).with(text), m = preview(d)
        #expect(m == PreviewModel(
            name: "Run", color: "brick", question: "How far did you run?",
            card: .init(kind: .amount, value: "0.0", unit: "km", picks: ["5 km", "10 km"]),
            row: .init(subtitle: "No goal yet", action: "Log"), tile: .init(value: "0.0", unit: "km this week", chart: .bars)))
        var named = d
        named.config.presets?[0].label = "Short loop"
        #expect(preview(named).card.picks == ["Short loop", "10 km"])
        #expect(preview(d.with(#"{"prompt":""}"#)).question == "How many km today?")
    }

    @Test func theOtherKindsPreviews() {
        #expect(preview(X.pick(.yesno).with(#"{"name":"Meditate"}"#)).question == "Meditate today?")
        #expect(preview(X.pick(.rating).with(#"{"name":"Mood"}"#)).card.words.count == 5)
        #expect(preview(X.pick(.count).with(#"{"name":"Water"}"#)).row.action == "+1")
        #expect(preview(X.pick(.notes).with(#"{"name":"Garden log"}"#)).color == "grey")
        // A count with no target draws its week, not a ring of 0 of 1.
        let water = X.pick(.count).with(#"{"name":"Water","config":{"unit":"glasses"}}"#)
        #expect(preview(water).tile.chart == .bars)
        let eight = preview(water.with(#"{"goal":{"type":"reach","aggregation":"latest","targetValue":8,"cadence":{"frequency":"daily"}}}"#)).tile
        #expect(eight.chart == .ring && eight.max == 8)
    }

    @Test func aProjectsPreview() {
        let d = TrackerDraft(#"{"substrate":"project","name":"Reno","config":{"milestones":[{"id":"a","title":"Demo","done":true},{"id":"b","title":"Paint"},{"id":"c","title":""}]}}"#)
        #expect(F.projectStepsWords(d) == "1 of 2 steps done")
        #expect(preview(d).card.rows == ["Paint"])
        #expect(preview(d).tile == .init(value: "1", unit: "of 2 steps", chart: .steps, steps: 2, done: 1))
        for steps in ["[]", #"[{"id":"a","title":"  "}]"#] {
            let empty = d.with(#"{"config":{"milestones":\#(steps)}}"#), m = preview(empty)
            #expect(F.projectStepsWords(empty) == "No steps yet")
            #expect(m.tile == .init(value: "", unit: "", note: "No steps yet", chart: .none))
            #expect(m.card == .init(kind: .project) && m.row.action == "Open" && m.question == "Any progress on reno?")
        }
    }

    @Test func oneThatWillLogItself() throws {
        let posts = ConnectionConfig(raw: ["collection": "app.bsky.feed.post", "metric": "count"])
        func facts(records: Int = 40, days: Int = 11, today: Double = 2, _ last7: [Double?] = [1, nil, 3, 2, 2, 1, 2]) -> PreviewFacts {
            PreviewFacts(records: records, days: days, total: 21, past: 9, today: today, last7: last7)
        }
        func tile(_ f: PreviewFacts?, _ connection: ConnectionConfig? = nil, unit: String = "", past: Bool = false) -> AutoPreviewTile? {
            F.autoPreviewTile(f, connection: connection, unit: unit, importPast: past, locale: Self.locale)
        }
        #expect(tile(facts(), posts, past: true) == AutoPreviewTile(
            value: "2", unit: "posts", note: "Today. 11 posts in the last 7 days", values: [1, nil, 3, 2, 2, 1, 2],
            subtitle: "2 posts today · automatic", summary: "2 posts today, 11 posts in the last 7 days"))
        // Without an import it counts from today.
        let fromToday = try #require(tile(facts(today: 1, [1, nil, 3, 2, 2, 1, 1]), posts))
        #expect(fromToday.unit == "post" && fromToday.note == "Today, its first day")
        #expect(fromToday.values == [nil, nil, nil, nil, nil, nil, 1])
        let plays = ConnectionConfig(raw: ["collection": "fm.teal.alpha.feed.play", "metric": "distinct", "field": "artists.artistName"])
        let artists = try #require(tile(facts(today: 3), plays, unit: "artists", past: true))
        #expect(artists.unit == "artists" && artists.note.hasPrefix("Today. 11 artists"))
        #expect(tile(nil) == nil && tile(facts(records: 0)) == nil && tile(facts(days: 0)) == nil)
    }

    // MARK: - Glyphs (§5.7; check-glyphs.mjs, "drafts")

    private func glyph(_ d: TrackerDraft, _ kind: String? = nil) -> GlyphName {
        TrackerGlyph.name(for: TrackerGlyph.draftAsTracker(d), kind: kind)
    }

    @Test func thePreviewWearsTheSavedTrackersGlyph() {
        let rows: [(KindID, String, GlyphName)] = [
            (.amount, #"{"name":"Run"}"#, .run), (.amount, #"{"name":""}"#, .amount), (.amount, #"{"name":"Thing","icon":"🏃"}"#, .run),
            (.yesno, #"{"name":"Meditate"}"#, .meditate), (.yesno, #"{"name":"Vitamins"}"#, .yesNo), (.time, #"{"name":"Reading"}"#, .book),
            (.notes, #"{"name":"Garden log"}"#, .garden), (.form, #"{"name":"Meals"}"#, .form),
        ]
        for (kind, text, name) in rows {
            let d = X.pick(kind).with(text)
            #expect(glyph(d) == name && glyph(d, kind.rawValue) == name)
        }
        #expect(TrackerGlyph.draftAsTracker(TrackerDraft.empty) == nil && glyph(.empty) == .amount)
    }

    @Test(arguments: ["artboard", "metrics,private-fields", "workouts", "areas"])
    func aSettingsPreviewWearsItsTrackersGlyph(_ variant: String) throws {
        let trackers = try PreviewAccount(variant).trackers
        #expect(!trackers.isEmpty)
        for t in trackers {
            let d = X.draft(t), saved = TrackerGlyph.name(for: t)
            #expect(TrackerGlyph.name(for: F.previewTracker(t, d, fields: [:])) == saved, "\(t.uri)")
            #expect(glyph(d) == saved, "\(t.uri)")
        }
    }

    @Test func aChangedNameOrEmojiShowsBeforeSave() {
        let run = X.tracker(.number, "run", #"{"name":"Run","icon":"🏃","inputMethod":"value","unit":"km","scale":1}"#)
        func after(_ patch: RecordPatch) -> GlyphName {
            TrackerGlyph.name(for: F.previewTracker(run, X.draft(run), fields: patch))
        }
        #expect(after(["icon": .set("📖")]) == .book)
        #expect(after(["name": .set("Evening walk"), "icon": .remove]) == .run)
        #expect(after(["name": .set("Evening distance"), "icon": .remove]) == .amount)
    }

    @Test(arguments: [UnitSystem.metric, .imperial]) func everyIdeaWearsTheGlyphItsTrackerWill(_ system: UnitSystem) throws {
        let viewer = system == .metric ? X.metric : X.imperial
        for preset in Self.catalogue {
            let d = try idea(preset.id, viewer)
            let substrate = try #require(d.substrate)
            let made = TrackerGlyph.name(for: X.tracker(substrate, "made", X.built(d, system, now: Self.now)))
            #expect(glyph(d) == made, "\(preset.id)")
        }
    }

    // MARK: - Who can see it, polarity and copies

    @Test func whoCanSeeIt() {
        #expect(F.visibility["public"]?.title == "Public" && F.visibility["unlisted"]?.title == "Off your profile")
        #expect(F.visibility["space"]?.title == "A private space")
        for words in F.visibility.values {
            #expect(!words.description.contains("\u{2014}") && !words.description.lowercased().contains("encrypt"))
            // The bench's `/private[^ ]/i`: only ever "private" and a space after it.
            #expect(words.description.range(of: "private[^ ]", options: [.regularExpression, .caseInsensitive]) == nil)
        }
    }

    @Test func polarity() {
        let smoking = TrackerDraft(#"{"substrate":"number","inputMethod":"toggle","name":"Smoking"}"#)
        let stop = F.setPolarity(smoking, .bad)
        #expect(stop.goal?.type == .limit && stop.goal?.targetValue == 0)
        #expect(F.setPolarity(stop, .good).goal?.type == .streak)
        let own = smoking.with(#"{"goal":{"type":"streak","cadence":{"frequency":"weekly","timesPerPeriod":3}}}"#)
        #expect(F.setPolarity(own, .bad).goal == own.goal)
    }

    @Test func aCopysName() {
        #expect(F.copyName("Run") == "Run copy")
        let long = F.copyName(String(repeating: "x", count: 100))
        #expect(long.count == 100 && long.hasSuffix(" copy"))
    }

    @Test func theAreasATrackerCanBeIn() {
        let personal = "at:space/did:plc:me/app.ethogram.personal/self", group = "at:space/did:plc:me/app.ethogram.group/x"
        func record(_ uri: String, _ name: String, _ collection: TrackerCollection, _ space: String? = nil) -> RepoRecord {
            RepoRecord(uri: uri, rkey: SpaceURI.rkeyOf(uri) ?? "", collection: collection.nsid, space: space,
                       value: ["name": .string(name)])
        }
        let body = record("at://me/app.ethogram.folder/a", "Body", .folder)
        let folders = [body, record("\(group)/did:plc:me/app.ethogram.folder/d", "Crew", .folder, group)]
        let run = record("at://me/app.ethogram.number/r", "Run", .number)
        let pulse = record("\(personal)/did:plc:me/app.ethogram.number/p", "Resting pulse", .number, personal)
        let crew = record("\(group)/did:plc:me/app.ethogram.number/k", "Crew km", .number, group)
        #expect(F.folderChoices(folders) == [body])
        for space in [nil, personal, group] {
            #expect(F.folderChoices(folders, tracker: run, partSpace: space) == [body])
            #expect(F.folderChoices(folders, tracker: crew, partSpace: space).isEmpty)
            #expect(F.folderChoices(folders, partSpace: space) == [body])
            #expect(F.folderChoices(folders, inSpace: .group, partSpace: space).isEmpty)
            #expect(F.folderChoices(folders, inSpace: .unknown, partSpace: space).isEmpty)
        }
        #expect(F.folderChoices(folders, tracker: pulse, partSpace: personal) == [body])
        #expect(F.folderChoices(folders, inSpace: .personal, partSpace: personal) == [body])
        for space in [nil, group, "at:space/did:plc:you/app.ethogram.personal/self"] {
            #expect(F.folderChoices(folders, tracker: pulse, partSpace: space).isEmpty)
        }
        for space in [nil, group] { #expect(F.folderChoices(folders, inSpace: .personal, partSpace: space).isEmpty) }
        // A tracker's own space decides, whatever the draft's.
        #expect(F.folderChoices(folders, tracker: run, inSpace: .group) == [body])
        #expect(F.folderChoices([], tracker: run).isEmpty)
    }

    @Test func theSpaceATrackerIsIn() {
        #expect(F.areaSpaceKind(nil) == nil && F.areaSpaceKind(StoreVectors.personal) == .personal)
        #expect(F.areaSpaceKind(StoreVectors.group) == .group)
        #expect(F.areaChoiceNotes[.group] == "A tracker in a group’s space can’t be in an area.")
        #expect(F.areaChoiceNotes[.personal] == "Your private space isn’t available here, so this tracker can’t join an area.")
        for note in F.areaChoiceNotes.values { #expect(!note.lowercased().contains("folder") && !note.contains("\u{2014}")) }
    }

    // MARK: - Check-ins

    @Test func whichCheckinsAskForIt() {
        let list = [CheckinDef(raw: ["id": "morning", "name": "Morning", "trackers": ["a", "b"]]),
                    CheckinDef(raw: ["id": "evening", "name": "Evening", "trackers": ["b", "c"]])]
        #expect(F.checkinsWith(list, "b") == ["morning", "evening"] && F.checkinsWith(list, "x") == [])
        #expect(F.membershipToggles(before: ["morning"], after: ["evening"]) == ["evening", "morning"])
        #expect(F.membershipToggles(before: ["morning"], after: ["morning"]) == [])
        #expect(F.checkinTitle(list[1]) == "Evening check-in")
    }

    @Test func whenACheckinIs() {
        func when(_ text: String, _ device: CheckinDevice = .init()) -> String {
            F.checkinWhen(CheckinDef(raw: X.object(text)), device: device)
        }
        let times = #"{"schedule":{"kind":"times","count":1}}"#
        #expect(when(times, CheckinDevice(times: ["20:30"])) == "20:30")
        #expect(when(times) == "Times not set here")
        #expect(when(#"{"schedule":{"kind":"count","count":2,"period":"week"}}"#) == "Twice a week")
        #expect(when(#"{"schedule":{"kind":"random","count":3}}"#, CheckinDevice(window: CheckinWindow(from: "10:00", to: "20:00")))
            == "3 times between 10:00 and 20:00")
        #expect(when(#"{"schedule":{"kind":"anytime"}}"#) == "When you start it")
        #expect(when(#"{"paused":true,"schedule":{"kind":"times"}}"#, CheckinDevice(times: ["07:00"])) == "Paused")
    }
}
