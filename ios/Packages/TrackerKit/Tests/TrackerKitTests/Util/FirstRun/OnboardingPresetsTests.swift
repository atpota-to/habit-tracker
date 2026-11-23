import Foundation
import Testing
@testable import TrackerKit

/// `OnboardingPresets` against constants/onboardingPresets.js: 05 §2.33's
/// tables and rules, the catalogue as the JS module exports it
/// (`js-catalogues-presets.json`), and `buildPresetFields` against the JS's
/// own and against what `presetFields` writes (`preset-fields.json`, the
/// bench of 05 §5.2).
@Suite struct OnboardingPresetsTests {
    // MARK: 05 §2.33.2: the catalogue

    /// 05 §2.33.2's table, the columns that name a preset:
    /// `id|substrate|input|name|icon|colour`, all 70 in the catalogue's
    /// order. No input is the substrate's own; no colour is grey.
    static let presetTable = """
    gen-water|number|counter|Water|💧|plum
    gen-sleep|number|value|Sleep|😴|kraft
    gen-mood|number|rating|Mood|🙂|plum
    gen-meditate|number|toggle|Meditate|🧘|moss
    gen-steps|number|value|Steps|👟|plum
    farmer-chores|number|toggle|Morning livestock check|🐄|brick
    farmer-harvest|number|value|Harvest 500 kg|🧺|slate
    farmer-rain|number|value|Rainfall|🌧️|mustard
    farmer-planting|project||Spring planting|🌱|moss
    gardener-log|list|composer|Garden log|🌱|brick
    gardener-water|number|toggle|Water the garden|🚿|slate
    gardener-seedlings|number|value|Plant 50 seedlings|🌿|mustard
    gardener-harvest|number|value|Daily harvest|🥕|moss
    gardener-beds|project||Build raised beds|🪵|plum
    writer-log|list|composer|Writing log|📓|slate
    writer-daily|number|toggle|Write every day|✍️|brick
    writer-words|number|value|Write 50,000 words|📝|moss
    writer-wpd|number|value|Words per day|📈|mustard
    writer-draft|project||Finish the first draft|📖|plum
    artist-sketch|number|toggle|Sketch daily|✏️|brick
    artist-sketchbook|number|value|Fill a sketchbook|📓|mustard
    artist-hours|number|value|Studio hours|🖌️|slate
    artist-series|project||Finish a series|🖼️|moss
    engineer-log|list|composer|Build log|🛠️|slate
    engineer-ship|number|toggle|Ship something|🚀|brick
    engineer-problems|number|value|Solve 100 problems|🧩|moss
    engineer-focus|number|value|Focus hours|🎯|
    engineer-side|project||Launch a side project|💡|plum
    parent-read|number|toggle|Read to my kid|📚|brick
    parent-dinner|number|toggle|Family dinner|🍽️|slate
    parent-outings|number|value|12 family outings|🎡|mustard
    parent-party|project||Plan a birthday party|🎉|plum
    athlete-workout|number|toggle|Workout|💪|brick
    athlete-run|number|value|Run 100 km this month|🏃|mustard
    athlete-strength|dataset||Strength log|🏋️|moss
    athlete-rhr|number|value|Resting heart rate|❤️|plum
    athlete-race|project||Race training plan|🏅|brick
    student-study|number|toggle|Study session|📖|brick
    student-books|number|value|Read 30 books this year|📚|mustard
    student-hours|number|value|Study hours per day|⏱️|slate
    student-paper|project||Term paper|🧾|moss
    musician-practice|number|toggle|Practice|🎸|brick
    musician-minutes|number|value|Practice minutes|⏲️|
    musician-songs|number|value|Learn 12 songs|🎵|mustard
    musician-ep|project||Record an EP|🎚️|moss
    cook-home|number|toggle|Cook at home|🍳|brick
    cook-recipes|number|value|Try 24 new recipes|🥘|slate
    cook-grocery|number|value|Weekly grocery spend|🧾|mustard
    cook-preserve|project||Preserve the harvest|🫙|moss
    reader-daily|number|toggle|Read 20 minutes|📖|brick
    reader-books|number|value|Read 24 books this year|📚|moss
    reader-pages|number|value|Pages per day|📄|kraft
    reader-shelf|dataset||Bookshelf|📚|slate
    reader-progress|dataset||Reading progress|🔖|mustard
    reader-timer|time||Reading time|⏳|plum
    film-log|dataset||Films watched|🎬|brick
    film-count|number|value|Watch 52 films this year|🍿|slate
    tv-log|dataset||TV shows|📺|mustard
    music-scrobbles|number|value|Songs played|🎵|brick
    music-artists|number|value|Discover 100 new artists|🎧|slate
    music-albums|dataset||Albums heard|💿|mustard
    wine-journal|dataset||Wine journal|🍷|brick
    coffee-cups|number|counter|Coffee|☕|slate
    coffee-log|dataset||Coffee log|☕|mustard
    games-backlog|dataset||Games played|🎮|brick
    games-score|game||Game night scores|🎲|slate
    games-playtime|time||Play time|🕹️|mustard
    athlete-timer|time||Workout timer|⏱️|slate
    musician-timer|time||Practice timer|⏱️|slate
    engineer-focus-timer|time||Focus timer|⏱️|mustard
    """

    /// 05 §2.33.3's table: `id|label|emoji|blurb|preset ids`, the fifteen
    /// personas in order, then ESSENTIALS.
    static let personaTable = """
    athlete|Athlete|🏃|Training, runs & recovery|athlete-workout athlete-timer athlete-run athlete-strength athlete-rhr gen-sleep athlete-race
    writer|Writer|✍️|Daily words & drafts|writer-daily writer-log writer-wpd writer-words writer-draft
    artist|Artist|🎨|Practice & finished work|artist-sketch artist-hours artist-sketchbook artist-series gen-mood
    engineer|Engineer|🛠️|Shipping & deep work|engineer-ship engineer-log engineer-focus-timer engineer-problems engineer-side
    parent|Parent|👶|Family rhythms|parent-read parent-dinner parent-outings gen-sleep parent-party
    student|Student|📚|Study & coursework|student-study student-hours student-books student-paper gen-sleep
    gardener|Gardener|🪴|Beds, seedlings & harvest|gardener-log gardener-water gardener-seedlings gardener-harvest gardener-beds
    farmer|Farmer|🌾|Land, animals & seasons|farmer-chores farmer-harvest farmer-rain farmer-planting gen-water
    cook|Cook / homesteader|🍳|Home cooking & putting food up|cook-home cook-recipes cook-grocery cook-preserve gen-water
    musician|Musician|🎸|Practice & recording|musician-practice musician-timer musician-songs musician-ep
    reader|Reader|📖|Books, pages & progress|reader-daily reader-shelf reader-progress reader-books reader-timer reader-pages
    cinephile|Film buff|🎬|Movies, TV & watchlist|film-log film-count tv-log gen-mood
    musiclover|Music lover|🎧|Listening & discovery|music-scrobbles music-artists music-albums gen-mood
    taster|Food & drink|🍷|Wine, coffee & tasting notes|wine-journal coffee-cups coffee-log
    gamer|Gamer|🎮|Play, scores & backlog|games-backlog games-score games-playtime
    essentials|Essentials|✨|A simple starter set|gen-water gen-sleep gen-mood gen-meditate gen-steps
    """

    /// The cells of a table's line. Cut by code point: a `|` after an emoji
    /// is its own character, and this does not lean on that.
    static func cells(_ line: Substring) -> [String] {
        line.unicodeScalars.split(separator: "|", omittingEmptySubsequences: false).map { String(String.UnicodeScalarView($0)) }
    }

    @Test func theSeventyPresets() throws {
        let rows = Self.presetTable.split(separator: "\n").map(Self.cells)
        #expect(rows.count == 70)
        #expect(OnboardingPresets.order == rows.map { $0[0] })
        #expect(OnboardingPresets.presets.map(\.id) == OnboardingPresets.order)
        #expect(OnboardingPresets.all.count == 70)
        for row in rows {
            let preset = try #require(OnboardingPresets.preset(row[0]), "\(row[0])")
            #expect(preset.id == row[0])
            #expect(preset.raw["id"] == .string(row[0]), "\(row[0]): the id is in the preset")
            #expect(preset.substrate.rawValue == row[1], "\(row[0])")
            #expect((preset.inputMethod?.rawValue ?? "") == row[2], "\(row[0])")
            // A preset that names no input has no `inputMethod` key at all.
            #expect((preset.raw["inputMethod"] == nil) == row[2].isEmpty, "\(row[0])")
            #expect(preset.name == row[3], "\(row[0])")
            #expect(preset.icon.map { Array($0.utf8) } == Array(row[4].utf8), "\(row[0])")
            #expect(preset.color == row[5], "\(row[0])")
            #expect(preset.raw["color"] == .string(row[5]), "\(row[0]): no colour is an empty string")
            #expect(preset.blurb?.isEmpty == false, "\(row[0])")
            #expect(OnboardingPresets.all[row[0]] == preset)
        }
    }

    /// Rows of 05 §2.33.2 whole: a preset's unit, scale, config and goal
    /// are in real figures, as the catalogue has them.
    @Test func presetsWhole() {
        #expect(OnboardingPresets.preset("gen-water")?.raw == [
            "id": "gen-water", "color": "plum", "substrate": "number", "inputMethod": "counter", "name": "Water", "icon": "💧",
            "unit": "glasses", "goal": ["type": "streak", "frequency": "daily", "timesPerPeriod": 8],
            "blurb": "Tap a glass each time; aim for 8 a day",
        ])
        #expect(OnboardingPresets.preset("gen-sleep")?.raw == [
            "id": "gen-sleep", "color": "kraft", "substrate": "number", "inputMethod": "value", "name": "Sleep", "icon": "😴",
            "unit": "hrs", "scale": 1, "goal": ["type": "reach", "aggregation": "mean", "targetValue": 8], "blurb": "Hours of sleep a night",
        ])
        #expect(OnboardingPresets.preset("gen-mood")?.raw["rating"] == ["min": 1, "max": 5, "labels": ["awful", "bad", "ok", "good", "great"]])
        #expect(OnboardingPresets.preset("farmer-planting")?.raw["milestones"]
            == ["Prep the soil", "Order seed", "Plant the field", "First irrigation", "First sprouts"])
        #expect(OnboardingPresets.preset("writer-draft")?.raw["milestones"] == ["Outline", "Act I", "Act II", "Act III", "Type \"The End\""])
        #expect(OnboardingPresets.preset("gardener-log")?.raw["description"] == "What went in the ground, what came up, what the weather did.")
        #expect(OnboardingPresets.preset("athlete-run")?.raw["goal"] == ["type": "reach", "aggregation": "sum", "targetValue": 100, "dueInDays": 30])
        #expect(OnboardingPresets.preset("athlete-strength")?.raw == [
            "id": "athlete-strength", "color": "moss", "substrate": "dataset", "name": "Strength log", "icon": "🏋️",
            "fields": [
                ["key": "exercise", "label": "Exercise", "type": "text", "required": true],
                ["key": "sets", "label": "Sets", "type": "number", "scale": 0],
                ["key": "reps", "label": "Reps", "type": "number", "scale": 0],
                ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 0],
            ],
            "rollups": [["key": "volume", "label": "Volume", "expr": "reps * weight"]],
            // A dataset goal carries the scale of the column it is bound to.
            "goal": ["type": "reach", "basis": "rollup", "key": "volume", "aggregation": "sum", "direction": "increase", "targetValue": 10000, "scale": 0],
            "blurb": "Log sets, reps & weight per lift",
        ])
        #expect(OnboardingPresets.preset("cook-grocery")?.raw["scale"] == 2)
        #expect(OnboardingPresets.preset("reader-timer")?.raw["categories"] == ["Fiction", "Non-fiction", "Audiobook", "Comics"])
        #expect(OnboardingPresets.preset("music-artists")?.raw["connection"]
            == ["collection": "fm.teal.alpha.feed.play", "metric": "distinct", "field": "artistName", "dateField": "playedTime"])
        #expect(OnboardingPresets.preset("games-score")?.raw == [
            "id": "games-score", "color": "slate", "substrate": "game", "name": "Game night scores", "icon": "🎲", "format": "versus",
            "roundFields": [["key": "score", "label": "Score", "type": "number", "scale": 0]],
            "scoring": ["key": "score", "aggregation": "sum", "direction": "high"], "resultMode": "derived",
            "blurb": "Score board & card game nights",
        ])
        // The words are the catalogue's own: a curly apostrophe, an em dash, an arrow.
        #expect(OnboardingPresets.preset("tv-log")?.blurb == "What you\u{2019}re watching \u{2014} status & rating")
        #expect(OnboardingPresets.preset("engineer-side")?.blurb == "0 \u{2192} launch")
        #expect(OnboardingPresets.preset("writer-daily")?.blurb == "Don't break the chain")
    }

    // MARK: 05 §2.33.3: personas

    @Test func theFifteenPersonasAndEssentials() {
        let rows = Self.personaTable.split(separator: "\n").map(Self.cells)
        #expect(rows.count == 16)
        let want = rows.map { Persona(id: $0[0], label: $0[1], emoji: $0[2], blurb: $0[3], presetIds: $0[4].split(separator: " ").map(String.init)) }
        #expect(OnboardingPresets.personas.count == 15)
        for (persona, row) in zip(OnboardingPresets.personas + [OnboardingPresets.essentials], want) {
            #expect(persona.id == row.id)
            #expect(persona.label == row.label, "\(row.id)")
            #expect(Array(persona.emoji.utf8) == Array(row.emoji.utf8), "\(row.id)")
            #expect(persona.blurb == row.blurb, "\(row.id)")
            #expect(persona.presetIds == row.presetIds, "\(row.id)")
            // Every id a persona names is a preset.
            #expect(persona.presetIds.allSatisfy { OnboardingPresets.preset($0) != nil }, "\(row.id)")
        }
        #expect(OnboardingPresets.essentials.id == "essentials")
    }

    @Test func lookups() {
        // getPersona searches PERSONAS only: never ESSENTIALS.
        #expect(OnboardingPresets.persona("essentials") == nil)
        #expect(OnboardingPresets.persona("athlete")?.label == "Athlete")
        #expect(OnboardingPresets.persona("cook")?.label == "Cook / homesteader")
        #expect(OnboardingPresets.persona("nobody") == nil)
        #expect(OnboardingPresets.persona("") == nil)
        #expect(OnboardingPresets.persona(nil) == nil)
        #expect(OnboardingPresets.preset("gen-water")?.name == "Water")
        #expect(OnboardingPresets.preset("nope") == nil)
        #expect(OnboardingPresets.preset("") == nil)
        #expect(OnboardingPresets.preset(nil) == nil)
        #expect(OnboardingPresets.preset("athlete") == nil)
        // What a JS object inherits is no preset.
        #expect(OnboardingPresets.preset("toString") == nil)
        #expect(OnboardingPresets.preset("constructor") == nil)
        // A preset shared by several personas is one preset.
        let naming = { (id: String) in OnboardingPresets.personas.filter { $0.presetIds.contains(id) }.map(\.id) }
        #expect(naming("gen-sleep") == ["athlete", "parent", "student"])
        #expect(naming("gen-mood") == ["artist", "cinephile", "musiclover"])
        #expect(naming("gen-water") == ["farmer", "cook"])
    }

    // MARK: 05 §2.33.1: the colours

    /// PRESET_COLOR: within each group of `[...PERSONAS, ESSENTIALS]` the
    /// preset at place `i` takes `LABEL_IDS[i % 6]`, unless an earlier group
    /// gave it one. A preset no group names has none.
    @Test func aPresetWearsTheLabelOfItsPlace() {
        let labels = TrackerLabels.labels.map(\.id.rawValue)
        #expect(labels == ["brick", "slate", "mustard", "moss", "plum", "kraft"])
        var colour: [String: String] = [:]
        for group in OnboardingPresets.personas + [OnboardingPresets.essentials] {
            for (place, id) in group.presetIds.enumerated() where colour[id] == nil { colour[id] = labels[place % labels.count] }
        }
        for preset in OnboardingPresets.presets {
            #expect(preset.color == (colour[preset.id] ?? ""), "\(preset.id)")
        }
        let unnamed = OnboardingPresets.presets.filter { $0.color.isEmpty }.map(\.id)
        #expect(unnamed == ["engineer-focus", "musician-minutes"])
        // The first persona to name a shared preset gives it its colour:
        // Sleep is the athlete's sixth, Water the farmer's fifth.
        #expect(OnboardingPresets.preset("gen-sleep")?.color == "kraft")
        #expect(OnboardingPresets.preset("gen-water")?.color == "plum")
        #expect(OnboardingPresets.preset("gen-meditate")?.color == "moss")
    }

    // MARK: The fixture: the module's own exports

    @Test func theCatalogueAsTheModuleExportsIt() throws {
        let fixture: JSPresetsFixture = try JSCataloguesFixture.load("js-catalogues-presets")
        var rows = Mismatches()
        rows.check(OnboardingPresets.order, fixture.order, "Object.keys(PRESETS)")
        rows.check(OnboardingPresets.all.count, fixture.presets.count, "PRESETS, how many")
        for id in fixture.order {
            rows.check(OnboardingPresets.preset(id).map { JSONValue.object($0.raw) }, fixture.presets[id], "PRESETS[\(id)]")
        }
        let persona = { (p: Persona) in JSPresetsFixture.PersonaRow(id: p.id, label: p.label, emoji: p.emoji, blurb: p.blurb, presetIds: p.presetIds) }
        rows.check(OnboardingPresets.personas.map(persona), fixture.personas, "PERSONAS")
        rows.check(persona(OnboardingPresets.essentials), fixture.essentials, "ESSENTIALS")
        rows.check(TrackerLabels.labels.map(\.id.rawValue), fixture.labels, "LABEL_IDS")
        for row in fixture.lookups {
            // `inherited`: the JS answered with what every object inherits. The port has no such preset.
            rows.check(OnboardingPresets.preset(row.id)?.id, row.preset, "getPreset(\"\(row.id)\")")
            rows.check(OnboardingPresets.persona(row.id)?.id, row.persona, "getPersona(\"\(row.id)\")")
        }
        #expect(fixture.lookups.contains { $0.inherited == true })
        rows.report("onboardingPresets.js: PRESETS, PERSONAS, ESSENTIALS, getPreset, getPersona")
    }

    // MARK: buildPresetFields

    /// A `newId` that counts, so a test can say which ids were made.
    final class Counter {
        var made: [String] = []
        func next() -> String {
            made.append("step\(made.count)")
            return made[made.count - 1]
        }
    }

    @Test func buildPresetFieldsVectors() throws {
        let now = JSCataloguesFixture.pinned
        #expect(ISOTime.string(now) == "2026-10-18T19:20:00.000Z")
        let build = { (id: String) -> JSONObject in
            OnboardingPresets.buildPresetFields(try #require(OnboardingPresets.preset(id)), now: now, newId: { "id" })
        }
        // A target is scaled into the record's units: 8 hours at scale 1 is 80.
        #expect(try build("gen-sleep") == [
            "name": "Sleep", "icon": "😴", "color": "kraft", "inputMethod": "value", "unit": "hrs", "scale": 1,
            "goal": ["type": "reach", "basis": "value", "aggregation": "mean", "direction": "increase", "targetValue": 80],
        ])
        // A yes or no has no scale; its cadence is nested.
        #expect(try build("gen-meditate") == [
            "name": "Meditate", "icon": "🧘", "color": "moss", "inputMethod": "toggle", "goal": ["type": "streak", "cadence": ["frequency": "daily"]],
        ])
        #expect(try build("gen-water")["goal"] == ["type": "streak", "cadence": ["frequency": "daily", "timesPerPeriod": 8]])
        // A rating's target is on the rating's own scale.
        #expect(try build("gen-mood") == [
            "name": "Mood", "icon": "🙂", "color": "plum", "inputMethod": "rating", "scale": 0,
            "rating": ["min": 1, "max": 5, "labels": ["awful", "bad", "ok", "good", "great"]],
            "goal": ["type": "reach", "basis": "value", "aggregation": "mean", "direction": "increase", "targetValue": 4],
        ])
        // A deadline is `dueInDays` from now, as a full ISO datetime.
        #expect(try build("athlete-run")["goal"] == [
            "type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 1000,
            "deadline": "2026-11-17T19:20:00.000Z",
        ])
        #expect(try build("parent-outings")["goal"]?.objectValue?["deadline"] == "2027-10-18T19:20:00.000Z")
        // A connection is cleaned and counts from now.
        #expect(try build("music-scrobbles")["connection"]
            == ["collection": "fm.teal.alpha.feed.play", "metric": "count", "dateField": "playedTime", "connectedAt": "2026-10-18T19:20:00.000Z"])
        // No colour, no `color` key.
        #expect(try build("engineer-focus")["color"] == nil)
        #expect(try build("reader-timer") == [
            "name": "Reading time", "icon": "⏳", "color": "plum", "inputMethod": "clock",
            "categories": ["Fiction", "Non-fiction", "Audiobook", "Comics"], "goal": ["type": "streak", "cadence": ["frequency": "daily"]],
        ])
        #expect(try build("gardener-log") == [
            "name": "Garden log", "icon": "🌱", "color": "brick", "inputMethod": "composer",
            "description": "What went in the ground, what came up, what the weather did.",
        ])
        // A dataset's goal is scaled by its own `scale`, which is not written.
        #expect(try build("athlete-strength")["goal"]
            == ["type": "reach", "basis": "rollup", "key": "volume", "aggregation": "sum", "direction": "increase", "targetValue": 10000])
        #expect(try build("games-score") == [
            "name": "Game night scores", "icon": "🎲", "color": "slate", "inputMethod": "scorecard", "format": "versus",
            "roundFields": [["key": "score", "label": "Score", "type": "number", "scale": 0]],
            "scoring": ["key": "score", "aggregation": "sum", "direction": "high"], "resultMode": "derived",
        ])
        // A project's steps take an id each, in order, and it starts now.
        let counter = Counter()
        let planting = OnboardingPresets.buildPresetFields(try #require(OnboardingPresets.preset("farmer-planting")), now: now, newId: counter.next)
        #expect(planting == [
            "name": "Spring planting", "icon": "🌱", "color": "moss", "startDate": "2026-10-18T19:20:00.000Z",
            "milestones": [
                ["id": "step0", "title": "Prep the soil", "order": 0], ["id": "step1", "title": "Order seed", "order": 1],
                ["id": "step2", "title": "Plant the field", "order": 2], ["id": "step3", "title": "First irrigation", "order": 3],
                ["id": "step4", "title": "First sprouts", "order": 4],
            ],
        ])
        #expect(counter.made.count == 5)
    }

    /// A list's or a game's reach counts entries, whatever the descriptor's
    /// basis says; a goal that is neither a streak nor a reach is none.
    @Test func presetGoals() throws {
        let now = JSCataloguesFixture.pinned
        let build = { (raw: JSONObject) -> JSONObject in
            OnboardingPresets.buildPresetFields(try #require(OnboardingPreset(raw: raw)), now: now, newId: { "id" })
        }
        #expect(try build(["substrate": "list", "name": "Notes", "goal": ["type": "reach", "basis": "value", "targetValue": 9.5]])["goal"]
            == ["type": "reach", "basis": "count", "aggregation": "sum", "direction": "increase", "targetValue": 10])
        #expect(try build(["substrate": "game", "name": "Darts", "goal": ["type": "reach", "targetValue": 20]])["goal"]
            == ["type": "reach", "basis": "count", "aggregation": "sum", "direction": "increase", "targetValue": 20])
        #expect(try build(["substrate": "number", "inputMethod": "value", "goal": ["type": "limit", "targetValue": 5]])["goal"] == nil)
        #expect(try build(["substrate": "number", "inputMethod": "value", "goal": ["type": "streak", "timesPerPeriod": 1, "rate": 0]])["goal"]
            == ["type": "streak", "cadence": ["frequency": "daily", "rate": 0]])
        // toStored: Math.round of the IEEE product, a tie toward +infinity.
        let target = { (value: JSONValue, scale: JSONValue) -> JSONValue? in
            try build(["substrate": "number", "inputMethod": "value", "scale": scale, "goal": ["type": "reach", "targetValue": value]])["goal"]?
                .objectValue?["targetValue"]
        }
        #expect(try target(2.675, 2) == 268)
        #expect(try target(1.005, 2) == 100)
        #expect(try target(-2.5, 0) == -2)
        #expect(try target("5.5", 0) == 6)
        // A count is Math.round of the target: a tie goes toward +infinity, not away from zero.
        let count = { (value: JSONValue) -> JSONValue? in
            try build(["substrate": "number", "inputMethod": "value", "goal": ["type": "reach", "basis": "count", "targetValue": value]])["goal"]?
                .objectValue?["targetValue"]
        }
        #expect(try count(-2.5) == -2)
        #expect(try count(-1.5) == -1)
        #expect(try count(2.5) == 3)
        #expect(try count("7.5") == 8)
        // A deadline is cut to the whole millisecond, as a JS Date is: 0.123456789 days is 10666666.5696 ms.
        let deadline = { (days: JSONValue) -> JSONValue? in
            try build(["substrate": "number", "inputMethod": "value", "goal": ["type": "reach", "targetValue": 1, "dueInDays": days]])["goal"]?
                .objectValue?["deadline"]
        }
        #expect(try deadline(0.123456789) == "2026-10-18T22:17:46.666Z")
        #expect(try deadline(-0.123456789) == "2026-10-18T16:22:13.333Z")
        #expect(try deadline(2.9999999999) == "2026-10-21T19:19:59.999Z")
        #expect(try deadline(0) == nil)
        #expect(try deadline("7") == "2026-10-25T19:20:00.000Z")
        // Where the JS throws (a deadline that is no date), there is none.
        #expect(try deadline("soon") == nil)
        #expect(try deadline(1e12) == nil)
        // The scale reads a number written as text, cut to 0...6.
        #expect(try target(1, "2") == 100)
        #expect(try target(1, 9) == 1_000_000)
        #expect(try target(1, -1) == 1)
        // A target that is no number is NaN, written as `null` (as JSON.stringify writes it).
        let nan = try #require(try target("abc", 0))
        #expect(nan.doubleValue?.isNaN == true)
        #expect(String(decoding: try TrackerJSON.encode(nan), as: UTF8.self) == "null")
        // A preset with no substrate this app knows is no preset.
        #expect(OnboardingPreset(raw: ["name": "x"]) == nil)
        #expect(OnboardingPreset(raw: ["substrate": "mystery"]) == nil)
        #expect(OnboardingPreset(raw: ["substrate": "number"])?.id == "")
    }

    /// 05 §5.2's bench, for EVERY preset: `presetFields(p, { now })` is
    /// `buildPresetFields(p)` with two defaults written out, a yes-or-no's
    /// `scale: 0` and a manual step's `done: false`. With `now` handed to
    /// both, the connection's stamp, the start date and the deadline agree
    /// to the millisecond; only the random ids are set aside.
    @Test func everyPresetAgreesWithPresetFields() throws {
        let fixture = try JSPresetFieldsFixture.load()
        let now = try #require(JSDate.parse(fixture.now, cal: JSCoreFixture.london))
        #expect(now == JSCataloguesFixture.pinned)
        #expect(fixture.presets.map(\.id) == OnboardingPresets.order)
        var rows = Mismatches()
        for row in fixture.presets {
            let preset = try #require(OnboardingPresets.preset(row.id), "\(row.id)")
            let counter = Counter()
            var legacy = OnboardingPresets.buildPresetFields(preset, now: now, newId: counter.next)
            // Each step took the next id.
            let ids = (legacy["milestones"]?.arrayValue ?? []).map { $0.objectValue?["id"]?.stringValue }
            rows.check(ids, counter.made.map(Optional.some), "\(row.id): the steps' ids")
            legacy = JSCataloguesFixture.withoutRowIds(legacy)
            if preset.substrate == .number, preset.inputMethod == .toggle { legacy["scale"] = 0 }
            if preset.substrate == .project {
                legacy["milestones"] = .array((legacy["milestones"]?.arrayValue ?? []).map { step in
                    var step = step.objectValue ?? [:]
                    if step["done"] == nil { step["done"] = false }
                    return .object(step)
                })
            }
            rows.check(legacy, row.fields, "presetFields(\(row.id)) is buildPresetFields")
        }
        #expect(rows.checked == 140)
        rows.report("buildPresetFields against preset-fields.json")
    }

    /// `js-catalogues-presets.json`: the JS's own `buildPresetFields` with
    /// its clock pinned, for every preset of the catalogue, every first-run
    /// idea's, then presets drawn with keys of every kind.
    @Test func buildPresetFieldsAsTheJSBuilds() throws {
        let fixture: JSPresetsFixture = try JSCataloguesFixture.load("js-catalogues-presets")
        let now = JSCoreFixture.date(ms: fixture.now)
        var rows = Mismatches()
        var drawn = 0
        for row in fixture.built {
            let preset: OnboardingPreset
            let what: String
            if let id = row.id {
                preset = try #require(OnboardingPresets.preset(id), "\(id)")
                what = id
            } else {
                let raw = try #require(row.preset?.objectValue, "a built row has neither an id nor a preset")
                preset = try #require(OnboardingPreset(raw: raw), "a drawn preset names no substrate: \(raw)")
                what = row.idea ?? "\(JSONValue.object(raw))"
                drawn += 1
            }
            let counter = Counter()
            var got = OnboardingPresets.buildPresetFields(preset, now: now, newId: counter.next)
            rows.check(got["milestones"]?.arrayValue?.count, row.steps, "\(what): how many steps")
            rows.check(counter.made.count, row.steps ?? 0, "\(what): how many ids were made")
            got = JSCataloguesFixture.withoutRowIds(got, in: ["milestones"])
            if row.nanTarget == true {
                // The JS holds NaN, which the fixture cannot: the row leaves the key out.
                var goal = got["goal"]?.objectValue ?? [:]
                rows.check(goal["targetValue"]?.doubleValue?.isNaN, true, "\(what): the target is NaN")
                goal.removeValue(forKey: "targetValue")
                got["goal"] = .object(goal)
            }
            rows.check(got, row.r, "buildPresetFields(\(what))")
        }
        #expect(drawn >= 300)
        #expect(fixture.built.contains { $0.nanTarget == true })
        rows.report("onboardingPresets.js#buildPresetFields")
    }
}
