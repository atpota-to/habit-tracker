// The glyph a tracker wears: `src/utils/trackerGlyph.js`
// (docs/ios/port/05-utils-trackers.md §5.7; `scripts/check-glyphs.mjs`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct TrackerGlyphTests {
    /// `T(value, substrate)`.
    static func t(_ value: JSONObject, _ substrate: String? = "number") -> GlyphName {
        TrackerGlyph.name(for: GlyphSubject(substrate: substrate, value: TrackerValue(raw: value)))
    }
    /// `N(name, inputMethod, substrate, icon)`.
    static func n(_ name: String, _ input: String? = "toggle", _ substrate: String = "number", _ icon: String? = nil) -> GlyphName {
        var value: JSONObject = ["name": .string(name)]
        if let input { value["inputMethod"] = .string(input) }
        if let icon { value["icon"] = .string(icon) }
        return t(value, substrate)
    }
    /// `E(icon, name)`.
    static func e(_ icon: String, _ name: String = "Thing") -> GlyphName { n(name, "value", "number", icon) }

    @Test func theNamesInTheJSOrder() {
        #expect(GlyphName.allCases.map(\.rawValue) == [
            "run", "water", "mood", "stretch", "strength", "garden", "book", "meditate", "weight", "sleep",
            "trophy", "yesNo", "count", "amount", "rating", "time", "notes", "form", "project", "film", "plug",
        ])
        #expect(TrackerGlyph.fallback == .amount)
    }

    /// Every glyph the web gave a preset (the exporter's `glyph`) is one of them.
    @Test func everyPresetsGlyphIsAName() throws {
        let fixture = try TrackerJSON.decode(Fixtures.data("preset-fields-london-2026-10-18T2020.json"))
        var names: [String] = []
        func walk(_ v: JSONValue) {
            if let glyph = v.objectValue?["glyph"]?.stringValue { names.append(glyph) }
            v.objectValue?.values.forEach(walk)
            v.arrayValue?.forEach(walk)
        }
        walk(fixture)
        #expect(names.count > 70)
        #expect(names.filter { GlyphName(rawValue: $0) == nil } == [])
        #expect(names.contains("film"))
    }

    @Test(arguments: [
        ("Build raised beds", nil, "project", "🪵", .project),
        ("Build raised beds", nil, "project", nil, .garden),
        ("Beds to weed", "toggle", "number", nil, .garden),
        ("Weed the flower bed", "toggle", "number", nil, .garden),
        ("In bed by 11", "toggle", "number", nil, .sleep),
        ("Bed by 10:30", "toggle", "number", nil, .sleep),
        ("Bedtime", "toggle", "number", nil, .sleep),
        ("Naps", "counter", "number", nil, .sleep),
        ("Make the bed", "toggle", "number", nil, .yesNo),
        ("Made my bed", "toggle", "number", nil, .yesNo),
        ("Making the bed", "counter", "number", nil, .count),
        ("Bedroom tidy", "toggle", "number", nil, .yesNo),
        ("Read before bed", "toggle", "number", nil, .book),
        ("Workouts", nil, "dataset", nil, .strength),
        ("Workout", nil, "dataset", nil, .strength),
        ("Focus hours", "value", "number", "🎯", .amount),
        ("Darts", "scorecard", "game", "🎯", .trophy),
        ("Run", nil, "number", "📖", .book),
        ("Reading", nil, "time", "🏃", .run),
        ("Lift", nil, "number", "🏋️", .strength),
        ("Evening jog", "toggle", "number", nil, .run),
        ("Garden log", "note", "list", nil, .garden),
        ("Sleep", "clock", "time", nil, .sleep),
        ("Read every day", nil, "number", nil, .book),
        ("Lift weights", nil, "number", nil, .strength),
        ("Brunch", "counter", "number", nil, .count),
        ("Already", "toggle", "number", nil, .yesNo),
        ("Morning run", nil, "number", "🦄", .run),
        ("Run", nil, "number", "🚶", .run),
        ("Sleep cycles", "value", "number", nil, .sleep),
        ("Cycle tracking", "toggle", "number", nil, .yesNo),
        ("Menstrual cycle", "toggle", "number", nil, .yesNo),
        ("Cycle day", "counter", "number", nil, .count),
        ("Walkthroughs", "counter", "number", nil, .count),
        ("Swimwear", "value", "number", nil, .amount),
        ("Did it", "toggle", "number", nil, .yesNo),
        ("Pages", "counter", "number", nil, .count),
        ("Km", "value", "number", nil, .amount),
        ("Old", "timer", "number", nil, .amount),
        ("Energy", "rating", "number", nil, .rating),
        ("Practice", "clock", "time", nil, .time),
        ("Diary", "composer", "list", nil, .notes),
        ("Weather", "choice", "list", nil, .notes),
        ("Meals", "form", "dataset", nil, .form),
        ("Chess", "scorecard", "game", nil, .trophy),
        ("Thing", nil, "number", nil, .amount),
        ("Thing", nil, "time", nil, .time),
        ("Thing", nil, "list", nil, .notes),
        ("Thing", nil, "dataset", nil, .form),
        ("Thing", nil, "game", nil, .trophy),
        ("Thing", nil, "project", nil, .project),
        ("Thing", nil, "mystery", nil, .amount),
        ("Thing", "unknown", "number", nil, .amount),
        ("Thing", "toString", "number", nil, .amount),
        ("Thing", nil, "number", "constructor", .amount),
    ] as [(String, String?, String, String?, GlyphName)])
    func aTrackersGlyph(_ name: String, _ input: String?, _ substrate: String, _ icon: String?, _ glyph: GlyphName) {
        #expect(Self.n(name, input, substrate, icon) == glyph)
    }

    @Test(arguments: ["Cycling", "Cycle to work", "Cyclists", "Bike rides", "Biking", "Swimming", "Swims", "Night walks",
                      "Walk the dog", "Walking", "Hiking", "Hikes", "Hike miles"])
    func everyWayOfMovingIsARun(_ name: String) {
        #expect(Self.n(name, "value") == .run)
    }

    /// The rules' own regular expressions, where a word scanner could slip:
    /// one space or any, a tail or none, what comes before a word.
    @Test(arguments: [
        ("Bike  rides", nil), ("bike\u{A0}ride", nil), ("BIKE RIDE", .run), ("bike-ride", nil), ("bike rider", .run),
        ("moon cycle", nil), ("moon\u{A0}cycle", nil), ("moon  cycle", .run), ("moon-cycle", .run), ("cycle  sync", nil), ("cycle, day", .run),
        ("cycle daylight", nil), ("cycle today", .run), ("motorcycle", nil), ("cycles\nphases", nil), ("life cycle, bike rides", .run),
        ("make the  bed", .sleep), ("make the bed", nil), ("remake the bed", .sleep), ("made our bed then bed", .sleep), ("bed", .sleep),
        ("veggie bed", .garden), ("seed\tbed", .sleep), ("run_club", nil), ("run–club", .run), ("5K", .run), ("50k", nil), ("élift", .strength),
        ("Ｒun", nil), ("runﬁ", .run), ("KİSS run", .run), ("weights", .strength), ("Weigh-in", .weight), ("  ", nil), ("", nil), ("🎨", nil),
    ] as [(String, GlyphName?)])
    func whatCountsAsAWord(_ name: String, _ glyph: GlyphName?) {
        #expect(TrackerGlyph.glyph(forName: name) == glyph)
    }

    @Test func connectedTrackersWearThePlugUnlessTheySayWhatTheyAre() {
        let posts: JSONValue = ["collection": "app.bsky.feed.post", "metric": "count"]
        #expect(Self.t(["name": "Posts", "icon": "💬", "inputMethod": "value", "connection": posts]) == .plug)
        #expect(Self.t(["name": "Runs", "inputMethod": "value", "connection": posts]) == .run)
        #expect(Self.t(["name": "Songs played", "icon": "💧", "inputMethod": "counter", "connection": posts]) == .water)
        #expect(Self.t(["name": "Thing", "connection": posts], "list") == .notes)
    }

    @Test func theCallersKindAnswersOnlyWhenTheTrackerDoesnt() {
        func name(_ value: JSONObject, _ substrate: String?, _ kind: String) -> GlyphName {
            TrackerGlyph.name(for: GlyphSubject(substrate: substrate, value: TrackerValue(raw: value)), kind: kind)
        }
        #expect(name(["name": "Pages", "inputMethod": "counter"], "number", "rating") == .count)
        #expect(name(["name": "Thing"], nil, "rating") == .rating)
        let none: GlyphSubject? = nil
        for (kind, glyph) in [("yesno", .yesNo), ("workout", .form), ("choice", .notes), ("game", .trophy), ("nonsense", .amount)] as [(String, GlyphName)] {
            #expect(TrackerGlyph.name(for: none, kind: kind) == glyph)
        }
        #expect(TrackerGlyph.name(for: none) == .amount)
        #expect(Self.t([:], nil) == .amount)
        // The JS's `{ kind: 'project' }` names its substrate the old way; a
        // record here always says it by its collection.
        #expect(Self.t(["name": "Thing"], "project") == .project)
    }

    @Test(arguments: [
        ("\u{1F3CB}\u{FE0F}", "Thing", .strength), ("\u{1F3CB}", "Thing", .strength), ("\u{1F3CB}\u{FE0E}", "Thing", .strength),
        ("\u{2696}\u{FE0F}", "Thing", .weight), ("\u{2696}", "Thing", .weight), ("🕯️", "Thing", .meditate), ("✏️", "Thing", .notes),
        ("⏱️", "Thing", .time), ("♟️", "Thing", .trophy), ("☮️", "Thing", .meditate),
        ("🏃‍♀️", "Thing", .run), ("🏃‍♂️", "Thing", .run), ("🏃‍♀️‍➡️", "Thing", .run), ("🏋️‍♀️", "Thing", .strength), ("🧘‍♂️", "Thing", .meditate),
        ("🧑‍🌾", "Thing", .garden), ("👩‍🌾", "Thing", .garden), ("👩‍🍳", "Thing", .amount), ("👩‍🍳", "Bread baking", .amount),
        ("👨‍👩‍👧", "Family dinner", .amount), ("👨‍👩‍👧", "Family run", .run),
        ("🏃🏽", "Thing", .run), ("🚴🏼", "Thing", .run), ("💪🏿", "Thing", .strength), ("🧘🏻‍♀️", "Thing", .meditate), ("🤸🏾‍♂️", "Thing", .stretch),
        (" 🏃", "Thing", .run), ("🙂🏃", "Thing", .mood), ("🙂 🏃", "Thing", .mood), ("🏃🙂", "Thing", .run),
        ("1️⃣", "Thing", .amount), ("🇬🇧", "Thing", .amount), ("🏴󠁧󠁢󠁳󠁣󠁴󠁿", "Thing", .amount), ("R", "Run", .run), ("", "Thing", .amount),
    ] as [(String, String, GlyphName)])
    func anEmojisGlyph(_ icon: String, _ name: String, _ glyph: GlyphName) {
        #expect(Self.e(icon, name) == glyph)
    }

    @Test func anIconThatIsNoStringIsNoEmoji() {
        #expect(Self.t(["name": "Thing", "inputMethod": "value", "icon": 5]) == .amount)
        #expect(Self.t(["name": "Thing", "inputMethod": "value", "icon": .null]) == .amount)
    }

    @Test func theFirstEmojisParts() {
        #expect(TrackerGlyph.emojiParts("🧑‍🌾") == ["🧑", "🌾"])
        #expect(TrackerGlyph.emojiParts("🏃🏽‍♀️") == ["🏃", "♀"])
        #expect(TrackerGlyph.emojiParts("") == [] && TrackerGlyph.emojiParts(nil) == [])
        #expect(TrackerGlyph.emojiParts("🙂🏃") == ["🙂"])
    }

    @Test func theEmojiTable() {
        let codes = TrackerGlyph.emojiGroups.map { glyph, list in
            "\(glyph.rawValue) " + list.unicodeScalars.map { "U+" + String($0.value, radix: 16, uppercase: true) }.joined(separator: " ")
        }
        #expect(codes == [
            "run U+1F3C3 U+1F45F U+1F97E U+1F6B4 U+1F3CA U+1F6B6",
            "water U+1F4A7 U+1F6B0 U+1F964 U+1FAD7",
            "mood U+1F642 U+1F60A U+1F600 U+1F603 U+1F604 U+1F610 U+1F641 U+1F614 U+1F60C U+1F970 U+1F60D U+1F929 U+1F622 U+1F61E U+1FAE0",
            "stretch U+1F938 U+1F9CE U+1F646",
            "strength U+1F3CB U+1F4AA U+1F93E",
            "garden U+1F331 U+1F33F U+1FAB4 U+1F955 U+1F33B U+1F337 U+1F345 U+1F33E",
            "book U+1F4D6 U+1F4DA U+1F4D5 U+1F4D7 U+1F4D8 U+1F4D9 U+1F516",
            "meditate U+1F9D8 U+1F56F U+262E",
            "weight U+2696",
            "sleep U+1F634 U+1F6CC U+1F4A4 U+1F319",
            "trophy U+1F3C6 U+1F947 U+1F3C5 U+1F0CF U+1F3B2 U+265F U+1F0A1",
            "project U+1F528 U+1F6E0 U+1F3D7 U+1F9F1 U+1FAB5 U+1FA9A U+1F527",
            "notes U+1F4DD U+270F U+1F4D3 U+1F4D4",
            "time U+23F1 U+23F0 U+231B",
            "film U+1F3AC U+1F39E U+1F37F U+1F4FD U+1F3A5",
        ])
        #expect(TrackerGlyph.nameRules.map(\.glyph) ==
            [.run, .water, .mood, .stretch, .strength, .garden, .book, .film, .meditate, .weight, .sleep])
    }

    // MARK: Fixtures

    /// check-glyphs' `EXPECT`, for the trackers the exported fixtures hold.
    @Test func everyFixtureTrackerWearsWhatItsArtboardsDraw() throws {
        let expect: [String: GlyphName] = [
            "Meditate": .meditate, "Stretch": .stretch, "Strength": .strength, "Reading": .book, "Weight": .weight, "Garden log": .garden,
            "Run": .run, "Mood": .mood, "Water": .water, "Kitchen reno": .project, "Ride": .run, "Pool swims": .run, "Cycling": .run,
            "Running": .run, "Links shared": .count, "Posts": .plug, "Sky": .notes, "Resting pulse": .amount, "Crew km": .amount,
        ]
        let kinds = Set(Substrate.allCases.map(\.collection.nsid))
        var seen: [String: Set<GlyphName>] = [:]
        func walk(_ v: JSONValue) {
            if let v = v.objectValue, let value = v["value"]?.objectValue, let type = value["$type"]?.stringValue, kinds.contains(type) {
                let ref = RepoRecord(uri: v["uri"]?.stringValue ?? "at://t", rkey: "t", collection: type, value: value)
                seen[value["name"]?.stringValue ?? "", default: []].insert(TrackerGlyph.name(for: ref))
                return
            }
            v.objectValue?.values.forEach(walk)
            v.arrayValue?.forEach(walk)
        }
        for file in try Fixtures.fileNames() where file.hasPrefix("preview-") { walk(try TrackerJSON.decode(Fixtures.data(file))) }
        #expect(seen == expect.mapValues { [$0] })
        // The library and pace variants' (D-30, D-31), which no fixture has.
        #expect(Self.n("Books", "value", "number", "📚") == .book)
        #expect(Self.n("Sketchbook", "note", "list", "✏️") == .notes)
        #expect(Self.n("Films", "value", "number", "🎬") == .film)
        #expect(Self.n("Coffee", "counter") == .count && Self.n("Evening jog", nil) == .run)
    }

    /// check-glyphs' `PRESET_GLYPHS`: the tracker each preset makes, on
    /// either system, and its idea row.
    @Test func everyPresetWearsTheGlyphListedForIt() throws {
        let listed: [String: String] = [
            "water": "gen-water gardener-water idea:water",
            "sleep": "gen-sleep mind-dreams idea:sleep",
            "mood": "gen-mood idea:mood",
            "meditate": "gen-meditate idea:meditation",
            "run": "gen-steps idea:steps athlete-run fit-run fit-ride fit-swim fit-walk fit-hike pets-walk"
                + " idea:running workout-run workout-ride workout-swim workout-walk workout-hike workout-row",
            "yesNo": "health-medication health-vitamins health-floss mind-outside writer-daily artist-photo"
                + " musician-practice learn-language engineer-ship work-inbox money-nospend home-tidy parent-dinner"
                + " social-call farmer-chores cook-home cook-prep games-puzzle less-phone",
            "amount": "athlete-rhr writer-wpd artist-pieces artist-sketchbook musician-songs musician-shows"
                + " musician-minutes learn-words learn-courses engineer-problems student-hours engineer-focus"
                + " money-spending money-savings money-worth home-declutter parent-outings social-letters"
                + " farmer-rain farmer-harvest cook-recipes cook-grocery taste-new out-nights",
            "rating": "health-energy",
            "garden": "home-plants gardener-log gardener-harvest gardener-seedlings gardener-timer farmer-planting",
            "project": "artist-series musician-ep student-paper engineer-log engineer-side home-upkeep home-room"
                + " parent-party gardener-beds cook-preserve out-trip",
            "notes": "mind-journal mind-gratitude mind-therapy writer-words writer-log artist-sketch artist-makes"
                + " home-chores family-journal farmer-notes out-birds pets-vet cycling-maintenance idea:journal",
            "book": "reader-books reader-timer reader-daily reader-pages reader-quotes reader-articles"
                + " reader-progress reader-shelf writer-draft student-study parent-read idea:books idea:reading",
            "strength": "athlete-workout athlete-strength pets-training idea:strength",
            "trophy": "athlete-race games-score games-darts games-tennis games-golf games-chess",
            "time": "athlete-timer writer-timer artist-timer musician-timer student-timer engineer-focus-timer"
                + " games-playtime less-screen idea:guitar",
            "form": "health-pressure health-symptoms tv-log music-albums music-gigs writer-submissions"
                + " work-applications money-subscriptions cook-bakes coffee-log wine-journal taste-restaurants"
                + " out-places games-backlog",
            "film": "film-log film-count film-cinema tv-time idea:films",
            "plug": "music-scrobbles music-artists online-posts online-photos online-links online-replies"
                + " online-likes online-follows idea:bluesky",
            "count": "music-podcasts farmer-eggs cook-veg coffee-cups pets-feed less-alcohol less-smoking"
                + " less-takeaway less-sweets idea:coffee",
            "weight": "health-weight idea:weight",
            "stretch": "fit-stretch",
        ]
        var expect: [String: String] = [:]
        for (glyph, ids) in listed { for id in ids.split(separator: " ") { expect[String(id)] = glyph } }
        let presets = try TrackerJSON.decode(Fixtures.data("preset-fields-london-2026-10-18T2020.json")).objectValue?["presets"]?.objectValue ?? [:]
        #expect(presets.count == 159)
        for (id, fields) in presets {
            let preset = fields.objectValue ?? [:]
            #expect(preset["glyph"]?.stringValue == expect[id], "\(id)")
            for system in ["metric", "imperial"] {
                let made = Self.t(preset[system]?.objectValue ?? [:], preset["substrate"]?.stringValue)
                #expect(made.rawValue == expect[id], "\(id), \(system)")
            }
        }
        // An idea's row reads its preset's own words, before a system is picked.
        for idea in FirstRunIdeas.ideas {
            #expect(Self.t(idea.preset.raw, idea.preset.substrate.rawValue).rawValue == expect[idea.id], "\(idea.id)")
        }
        #expect(Set(expect.keys) == Set(presets.keys).union(FirstRunIdeas.ideas.map(\.id)))
    }

    @Test func aUnitNeverPicksTheGlyph() {
        let run: JSONObject = ["name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3]
        #expect(Self.t(run) == .run)
        #expect(Self.t(run.merging(["unitOverride": "mi"]) { $1 }) == .run)
        #expect(Self.t(run.merging(["name": "Crew"]) { $1 }) == Self.t(["name": "Crew", "inputMethod": "value", "unit": "km", "scale": 1]))
    }

    // MARK: Films and Books

    static let films: JSONObject = ["name": "Films", "inputMethod": "value", "connection": [
        "collection": "social.popfeed.feed.log", "metric": "count", "filters": [["path": "creativeWorkType", "op": "eq", "equals": "movie"]],
    ]]
    static let books: JSONObject = ["name": "Books", "inputMethod": "value", "connection": [
        "collection": "buzz.bookhive.book", "metric": "count", "dateField": "finishedAt",
        "filters": [["path": "status", "op": "eq", "equals": "buzz.bookhive.defs#finished"]],
    ]]

    @Test func theFilmGlyph() {
        #expect(TrackerGlyph.emojiGroups.first { $0.key == .film }?.value == "🎬🎞🍿📽🎥")
        for emoji in ["🎬", "🎞", "\u{1F39E}\u{FE0F}", "🍿", "📽", "\u{1F4FD}\u{FE0F}", "🎥"] { #expect(TrackerGlyph.glyph(forEmoji: emoji) == .film) }
        for name in ["Movie night", "cinema trips", "Film club", "Films watched", "Watch 52 films in a year", "Movies & TV", "movie"] {
            #expect(TrackerGlyph.glyph(forName: name) == .film)
        }
        for name in ["Filming", "Cinemas"] { #expect(TrackerGlyph.glyph(forName: name) == nil) }
        for name in ["Book films", "Read films"] { #expect(TrackerGlyph.glyph(forName: name) == .book) }
    }

    @Test func aLibraryWearsItsOwnGlyphNeverThePlug() {
        func named(_ t: JSONObject, _ name: String, icon: JSONValue = .null) -> GlyphName { Self.t(t.merging(["name": .string(name), "icon": icon]) { $1 }) }
        #expect(Self.t(Self.books) == .book && Self.t(Self.films) == .film)
        #expect(Library.libraryOf(substrate: "number", connection: Self.films["connection"]) == .films)
        #expect(Library.libraryOf(substrate: "number", connection: Self.books["connection"]) == .books)
        #expect(named(Self.films, "What I watched") == .film && named(Self.books, "What I finished") == .book)
        #expect(named(Self.films, "Reading 2027") == .book && named(Self.books, "Films") == .film)
        #expect(named(Self.films, "Diary", icon: "📚") == .book)
        #expect(Self.t(["name": "Shows", "inputMethod": "value", "connection": [
            "collection": "social.popfeed.feed.log", "metric": "count", "filters": [["path": "creativeWorkType", "op": "eq", "equals": "tv_show"]],
        ]]) == .plug)
    }

    // MARK: Workouts

    static func workout(_ sport: String?, _ more: JSONObject = [:]) -> JSONObject {
        var value: JSONObject = ["name": "Thing", "inputMethod": "form", "entryMode": "workout"]
        if let sport { value["sport"] = .string(sport) }
        return value.merging(more) { $1 }
    }

    @Test func aWorkoutWearsItsSportsGlyph() {
        #expect(TrackerGlyph.sportGlyphs.map(\.key) == Workout.sportIds)
        for (sport, glyph) in TrackerGlyph.sportGlyphs {
            #expect(Self.t(Self.workout(sport), "dataset") == glyph)
            #expect(Self.t(Self.workout(sport, ["name": "Pool laps"]), "dataset") == .run)
            #expect(Self.t(Self.workout(sport, ["icon": "📖"]), "dataset") == .book)
            #expect(Self.t(Self.workout(sport, ["name": "Strength"]), "dataset") == .strength)
            #expect(Self.t(["name": "Thing", "inputMethod": "form", "sport": .string(sport)], "dataset") == .form)
        }
        #expect(Self.t(Self.workout("ski"), "dataset") == .run)
        #expect(Self.t(Self.workout(nil), "dataset") == .run)
        #expect(Self.t(["name": "Thing", "inputMethod": "value", "entryMode": "workout", "sport": "run"]) == .amount)
        #expect(Self.t(["name": "Thing", "inputMethod": "form", "entryMode": "generic"], "dataset") == .form)
        let plain = GlyphSubject(substrate: "dataset", value: TrackerValue(raw: Self.workout(nil)))
        #expect(TrackerGlyph.name(for: plain, kind: "workout") == .run)
    }

    // MARK: Drafts and challenges

    struct Draft: GlyphDraft {
        var substrate: Substrate?
        var inputMethod: InputMethod?
        var name = "", icon = ""
        var connection: ConnectionConfig?
        var entryModeName: String?, sportName: String?
    }
    static func drafted(_ d: Draft, _ kind: String? = nil) -> GlyphName { TrackerGlyph.name(for: TrackerGlyph.draftAsTracker(d), kind: kind) }

    @Test func aDraftWearsTheGlyphTheSavedTrackerWill() {
        func amount(_ name: String, _ icon: String = "") -> Draft { Draft(substrate: .number, inputMethod: .value, name: name, icon: icon) }
        #expect(Self.drafted(amount("Run")) == .run && Self.drafted(amount("Run"), "amount") == .run)
        #expect(Self.drafted(amount("")) == .amount && Self.drafted(amount("Thing", "🏃")) == .run)
        #expect(Self.drafted(Draft(substrate: .number, inputMethod: .toggle, name: "Meditate")) == .meditate)
        #expect(Self.drafted(Draft(substrate: .number, inputMethod: .toggle, name: "Vitamins")) == .yesNo)
        #expect(Self.drafted(Draft(substrate: .time, inputMethod: .clock, name: "Reading")) == .book)
        #expect(Self.drafted(Draft(substrate: .list, inputMethod: .note, name: "Garden log")) == .garden)
        #expect(Self.drafted(Draft(substrate: .dataset, inputMethod: .form, name: "Meals")) == .form)
        #expect(Self.drafted(Draft(substrate: .project, name: "Kitchen reno")) == .project)
        #expect(Self.drafted(Draft(substrate: .game, inputMethod: .scorecard, name: "Darts")) == .trophy)
        // From another app: the plug before its source is picked.
        let picking = ConnectionConfig(raw: ["metric": "count"])
        #expect(Self.drafted(Draft(substrate: .number, inputMethod: .value, connection: picking)) == .plug)
        #expect(Self.drafted(Draft(substrate: .number, inputMethod: .value, name: "Posts",
                                   connection: ConnectionConfig(raw: ["metric": "count", "collection": "app.bsky.feed.post"]))) == .plug)
        #expect(Self.drafted(Draft(substrate: .number, inputMethod: .value, name: "Runs", connection: picking)) == .run)
        // No kind picked: no tracker, and the fallback.
        #expect(TrackerGlyph.draftAsTracker(Draft()) == nil && TrackerGlyph.draftAsTracker(nil) == nil)
        #expect(Self.drafted(Draft()) == .amount)
        // A workout before and after its sport, and one kept off anything else.
        #expect(Self.drafted(Draft(substrate: .dataset, inputMethod: .form, entryModeName: "workout")) == .run)
        #expect(TrackerGlyph.draftAsTracker(Draft(substrate: .dataset, inputMethod: .form, name: "Laps", entryModeName: "workout", sportName: "swim"))?.value.raw
            == ["name": "Laps", "inputMethod": "form", "entryMode": "workout", "sport": "swim"])
        #expect(TrackerGlyph.draftAsTracker(Draft(substrate: .game, name: "Darts", entryModeName: "workout"))?.value.raw == ["name": "Darts"])
    }

    static func challenge(_ name: String?, _ substrate: String?, _ template: JSONObject, icon: String? = nil) -> GlyphSubject? {
        var raw: JSONObject = ["goal": ["type": "streak", "cadence": ["frequency": "weekly"]], "template": .object(template)]
        if let name { raw["name"] = .string(name) }
        if let substrate { raw["substrate"] = .string(substrate) }
        if let icon { raw["icon"] = .string(icon) }
        return TrackerGlyph.challengeAsTracker(ChallengeValue(raw: raw))
    }
    static func subject(_ substrate: String, _ value: JSONObject) -> GlyphSubject { GlyphSubject(substrate: substrate, value: TrackerValue(raw: value)) }

    @Test func aChallengeIsTheTrackerJoiningItMakes() {
        let distance: JSONValue = [["key": "distance", "type": "number"]]
        for sport in Workout.sportIds {
            let made = Self.challenge("November", "dataset", ["inputMethod": "form", "entryMode": "workout", "sport": .string(sport), "fields": distance])
            #expect(made == Self.subject("dataset", ["name": "November", "inputMethod": "form", "entryMode": "workout", "sport": .string(sport)]))
            #expect(TrackerGlyph.name(for: made) == .run)
            // check-glyphs: a streak on a workout wears its sport (D-37).
            #expect(TrackerGlyph.emoji(for: made) == TrackerGlyph.sportEmoji(sport))
        }
        #expect(Self.challenge("November", "dataset", ["inputMethod": "form", "sport": "run"]) == Self.subject("dataset", ["name": "November", "inputMethod": "form"]))
        #expect(Self.challenge("Paddles", "dataset", ["inputMethod": "form", "entryMode": "workout", "sport": "kayak"])
            == Self.subject("dataset", ["name": "Paddles", "inputMethod": "form", "entryMode": "workout"]))
        #expect(Self.challenge("Darts", "game", ["inputMethod": "scorecard", "entryMode": "workout"]) == Self.subject("game", ["name": "Darts", "inputMethod": "scorecard"]))
        // Without a name, an input or an icon of its own.
        #expect(Self.challenge(nil, "time", [:]) == Self.subject("time", ["name": "Challenge", "inputMethod": "clock"]))
        #expect(Self.challenge("", "list", ["icon": "🌱"]) == Self.subject("list", ["name": "Challenge", "inputMethod": "value", "icon": "🌱"]))
        #expect(Self.challenge("A", "project", ["icon": "🌱", "inputMethod": "form"], icon: "🏃") == Self.subject("project", ["name": "A", "icon": "🏃"]))
        #expect(Self.challenge("A", nil, [:]) == nil && TrackerGlyph.challengeAsTracker(nil) == nil)
    }
}
