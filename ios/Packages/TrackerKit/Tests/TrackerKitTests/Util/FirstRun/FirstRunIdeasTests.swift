import Foundation
import Testing
@testable import TrackerKit

/// `FirstRunIdeas` against utils/firstRunIdeas.js: 05 §5.13.1's tables and
/// vectors (check-welcome's ideas group), then `js-catalogues-ideas.json`.
/// The glyph each idea's tracker wears is in `TrackerGlyphTests`; its
/// seeded fields are `FirstRun.seedItemsFor`'s (05 §4.2 step 6), held in
/// the fixture for that unit.
@Suite struct FirstRunIdeasTests {
    // MARK: 05 §5.13.1: IDEAS

    /// The table's first columns: id, label, slot, asked, sensitive, note.
    @Test func theFifteenIdeas() {
        let table: [(String, String, FirstRunIdea.Slot, Bool, String?, String?)] = [
            ("idea:running", "Running", .evening, true, nil, nil),
            ("idea:water", "Water", .evening, true, nil, nil),
            ("idea:mood", "Mood", .evening, true, "mood", nil),
            ("idea:reading", "Reading", .evening, true, nil, nil),
            ("idea:sleep", "Sleep", .morning, true, nil, nil),
            ("idea:meditation", "Meditation", .morning, true, nil, nil),
            ("idea:workouts", "Workouts", .evening, true, nil, nil),
            ("idea:steps", "Steps", .evening, true, nil, nil),
            ("idea:weight", "Weight", .morning, true, "weight", nil),
            ("idea:journal", "Journal", .evening, true, nil, nil),
            ("idea:stretching", "Stretching", .evening, true, nil, nil),
            ("idea:gardening", "Gardening", .evening, true, nil, nil),
            ("idea:guitar", "Guitar practice", .evening, true, nil, nil),
            ("idea:coffee", "Coffee", .evening, true, nil, nil),
            ("idea:bluesky", "Bluesky posts", .evening, false, nil, "counts itself"),
        ]
        #expect(FirstRunIdeas.ideas.count == 15)
        for (idea, row) in zip(FirstRunIdeas.ideas, table) {
            #expect(idea.id == row.0)
            #expect(idea.label == row.1, "\(row.0)")
            #expect(idea.slot == row.2, "\(row.0)")
            #expect(idea.asked == row.3, "\(row.0)")
            #expect(idea.sensitive == row.4, "\(row.0)")
            #expect(idea.note == row.5, "\(row.0)")
            #expect(!idea.custom, "\(row.0)")
        }
        // The questions, in order (05 §2.28). Bluesky posts has none: it counts itself.
        #expect(FirstRunIdeas.ideas.map(\.prompt) == [
            "How far did you run?", "How many glasses of water today?", "How was today, overall?", "How long did you read today?",
            "How long did you sleep?", "Did you meditate today?", "Did you train today?", "How many steps today?",
            "What did you weigh this morning?", "Anything to write down today?", "Did you stretch today?", "Anything from the garden today?",
            "How long did you play today?", "How many cups of coffee today?", nil,
        ])
    }

    /// check-welcome's bench: every idea has `id === 'idea:' + key` and a
    /// preset with a substrate; `bluesky` has the note and is not asked;
    /// every asked idea has a prompt of at most 120 characters ending `?`.
    @Test func theBenchOnIdeas() throws {
        for idea in FirstRunIdeas.ideas {
            #expect(idea.id == "idea:" + (idea.key ?? "?"))
            #expect(Substrate.allCases.contains(idea.preset.substrate))
            // The idea's label is its tracker's name.
            #expect(idea.preset.name == idea.label, "\(idea.id)")
            // An idea's tracker carries no emoji, the catalogue's included.
            #expect(idea.preset.raw["icon"] == nil, "\(idea.id)")
            if idea.asked {
                let prompt = try #require(idea.prompt, "\(idea.id)")
                #expect(prompt.utf16.count <= 120 && prompt.hasSuffix("?"), "\(idea.id)")
            }
        }
        let bluesky = try #require(FirstRunIdeas.ideas.first { $0.key == "bluesky" })
        #expect(bluesky.note == "counts itself")
        #expect(!bluesky.asked)
        #expect(FirstRunIdeas.ideas.filter { !$0.asked }.map(\.id) == ["idea:bluesky"])
    }

    /// 05 §2.28's presets: the ones written out, and the catalogue's under
    /// a chip's own name and colour.
    @Test func thePresetsOfTheIdeas() throws {
        let preset = { (key: String) in try #require(FirstRunIdeas.ideas.first { $0.key == key }, "\(key)").preset.raw }
        #expect(try preset("running") == [
            "substrate": "number", "inputMethod": "value", "name": "Running", "unit": "km", "scale": 1, "color": "brick",
            // Stored figures: 5.0 and 10.0 km at scale 1.
            "presets": [["id": "easy", "label": "5 km", "value": 50, "op": "set"], ["id": "long", "label": "10 km", "value": 100, "op": "set"]],
        ])
        #expect(try preset("mood") == [
            "substrate": "number", "inputMethod": "rating", "name": "Mood", "color": "plum",
            "rating": ["min": 1, "max": 5, "labels": ["Awful", "Low", "Okay", "Good", "Great"]],
        ])
        #expect(try preset("reading") == ["substrate": "time", "name": "Reading", "color": "mustard", "categories": ["Fiction", "Non-fiction"]])
        #expect(try preset("workouts") == [
            "substrate": "dataset", "name": "Workouts", "color": "kraft",
            "fields": [
                ["key": "exercise", "label": "Exercise", "type": "text", "required": true],
                ["key": "sets", "label": "Sets", "type": "number", "scale": 0],
                ["key": "reps", "label": "Reps", "type": "number", "scale": 0],
                ["key": "weight", "label": "Weight", "type": "number", "unit": "kg", "scale": 1],
            ],
            "rollups": [["key": "volume", "label": "Volume", "expr": "sets * reps * weight"]],
        ])
        // No colour: Weight is grey.
        #expect(try preset("weight") == ["substrate": "number", "inputMethod": "value", "name": "Weight", "unit": "kg", "scale": 1])
        #expect(try preset("journal") == ["substrate": "list", "inputMethod": "composer", "name": "Journal", "color": "kraft"])
        #expect(try preset("stretching") == [
            "substrate": "number", "inputMethod": "toggle", "name": "Stretching", "color": "moss", "goal": ["type": "streak", "frequency": "daily"],
        ])
        #expect(try preset("gardening") == ["substrate": "list", "inputMethod": "note", "name": "Gardening", "color": "moss"])
        #expect(try preset("guitar") == ["substrate": "time", "name": "Guitar practice", "color": "plum", "categories": []])
        #expect(try preset("bluesky") == [
            "substrate": "number", "inputMethod": "value", "name": "Bluesky posts", "unit": "posts", "color": "slate",
            "connection": ["collection": "app.bsky.feed.post", "metric": "count"],
        ])
        // `{ ...PRESETS[id], name, color, icon: undefined }`: the catalogue's preset, renamed, recoloured, no emoji.
        let borrowed: [(String, String, String, String)] = [
            ("water", "gen-water", "Water", "slate"), ("sleep", "gen-sleep", "Sleep", "slate"), ("meditation", "gen-meditate", "Meditation", "moss"),
            ("steps", "gen-steps", "Steps", "brick"), ("coffee", "coffee-cups", "Coffee", "kraft"),
        ]
        for (key, id, name, color) in borrowed {
            var want = try #require(OnboardingPresets.preset(id)).raw
            want["name"] = .string(name)
            want["color"] = .string(color)
            want["icon"] = nil
            #expect(try preset(key) == want, "\(key)")
            #expect(try preset(key)["id"] == .string(id), "\(key)")
        }
    }

    // MARK: 05 §5.13.1: ideaGroups

    /// "More ideas": each preset once, never one a chip already covers; a
    /// project and a tracker that counts itself are not asked.
    @Test func moreIdeas() {
        let table: [(String, String, String)] = [
            ("athlete", "Athlete", "athlete-workout athlete-timer athlete-run athlete-strength athlete-rhr athlete-race!"),
            ("writer", "Writer", "writer-daily writer-log writer-wpd writer-words writer-draft!"),
            ("artist", "Artist", "artist-sketch artist-hours artist-sketchbook artist-series!"),
            ("engineer", "Engineer", "engineer-ship engineer-log engineer-focus-timer engineer-problems engineer-side!"),
            ("parent", "Parent", "parent-read parent-dinner parent-outings parent-party!"),
            ("student", "Student", "student-study student-hours student-books student-paper!"),
            ("gardener", "Gardener", "gardener-log gardener-water gardener-seedlings gardener-harvest gardener-beds!"),
            ("farmer", "Farmer", "farmer-chores farmer-harvest farmer-rain farmer-planting!"),
            ("cook", "Cook / homesteader", "cook-home cook-recipes cook-grocery cook-preserve!"),
            ("musician", "Musician", "musician-practice musician-timer musician-songs musician-ep!"),
            ("reader", "Reader", "reader-daily reader-shelf reader-progress reader-books reader-timer reader-pages"),
            ("cinephile", "Film buff", "film-log film-count tv-log"),
            ("musiclover", "Music lover", "music-scrobbles! music-artists! music-albums"),
            ("taster", "Food & drink", "wine-journal coffee-log"),
            ("gamer", "Gamer", "games-backlog games-score games-playtime"),
        ]
        let groups = FirstRunIdeas.ideaGroups()
        #expect(groups.map(\.id) == table.map(\.0))
        #expect(groups.map(\.label) == table.map(\.1))
        for (group, row) in zip(groups, table) {
            // `!` marks an idea a check-in does not ask about.
            let want = row.2.split(separator: " ").map { (id: $0.hasSuffix("!") ? String($0.dropLast()) : String($0), asked: !$0.hasSuffix("!")) }
            #expect(group.ideas.map(\.id) == want.map { "preset:" + $0.id }, "\(row.0)")
            #expect(group.ideas.map(\.asked) == want.map(\.asked), "\(row.0)")
        }
        let ideas = groups.flatMap(\.ideas)
        #expect(ideas.count == 62)
        // Each preset once, and none a chip covers.
        #expect(Set(ideas.map(\.id)).count == ideas.count)
        #expect(FirstRunIdeas.covered == ["gen-water", "gen-sleep", "gen-mood", "gen-meditate", "gen-steps", "coffee-cups"])
        for id in FirstRunIdeas.covered { #expect(!ideas.contains { $0.id == "preset:" + id }, "\(id)") }
        for idea in ideas {
            let id = String(idea.id.dropFirst("preset:".count))
            let preset = OnboardingPresets.preset(id)
            #expect(idea.label == preset?.name, "\(idea.id)")
            #expect(idea.slot == .evening && idea.key == nil && idea.prompt == nil && idea.sensitive == nil && !idea.custom, "\(idea.id)")
            // The preset, without its emoji.
            var want = preset?.raw
            want?["icon"] = nil
            #expect(idea.preset.raw == want, "\(idea.id)")
            #expect(idea.note == (preset?.raw["connection"] != nil ? "counts itself" : nil), "\(idea.id)")
            #expect(idea.asked == (preset?.raw["connection"] == nil && preset?.substrate != .project), "\(idea.id)")
        }
        #expect(ideas.filter { $0.note != nil }.map(\.id) == ["preset:music-scrobbles", "preset:music-artists"])
    }

    // MARK: 05 §5.13.1: typed ideas

    @Test func customNames() {
        #expect(FirstRunIdeas.customName("  pottery   class ") == "Pottery class")
        // At most 64 characters, counted as code points.
        #expect(FirstRunIdeas.customName(String(repeating: "x", count: 70)).unicodeScalars.count == 64)
        #expect(FirstRunIdeas.customName(String(repeating: "x", count: 70)) == "X" + String(repeating: "x", count: 63))
        #expect(FirstRunIdeas.customName(String(repeating: "😀", count: 70)).unicodeScalars.count == 64)
        #expect(FirstRunIdeas.customName(nil) == "")
        #expect(FirstRunIdeas.customName("") == "")
        #expect(FirstRunIdeas.customName("   ") == "")
        #expect(FirstRunIdeas.customName("a") == "A")
        #expect(FirstRunIdeas.customName("Already Capital") == "Already Capital")
        #expect(FirstRunIdeas.customName("tab\tand\u{A0}nbsp") == "Tab and nbsp")
        // The first UTF-16 unit's capital: `ß` is `SS`, and half of a pair has none.
        #expect(FirstRunIdeas.customName("\u{DF}eta") == "SSeta")
        #expect(FirstRunIdeas.customName("\u{10428}\u{10429}") == "\u{10428}\u{10429}")
        #expect(FirstRunIdeas.customName("\u{E9}clair") == "\u{C9}clair")
    }

    @Test func customIdeas() throws {
        let idea = try #require(FirstRunIdeas.customIdea("Pottery class"))
        #expect(idea.id == "custom:pottery class")
        #expect(idea.label == "Pottery class")
        // A toggle: the one shape that fits anything.
        #expect(idea.preset.raw == ["substrate": "number", "inputMethod": "toggle", "name": "Pottery class"])
        #expect(idea.slot == .evening && idea.custom && idea.asked)
        #expect(idea.key == nil && idea.prompt == nil && idea.note == nil && idea.sensitive == nil)
        #expect(FirstRunIdeas.customIdea("   ") == nil)
        #expect(FirstRunIdeas.customIdea(nil) == nil)
        #expect(FirstRunIdeas.customIdea("  pottery   class ") == idea)
    }

    @Test func theIndex() throws {
        let typed = try #require(FirstRunIdeas.customIdea("Pottery class"))
        // ideaIndex([c]).get(c.id) === c
        #expect(FirstRunIdeas.ideaIndex([typed])[typed.id] == typed)
        #expect(FirstRunIdeas.ideaIndex()["idea:mood"]?.label == "Mood")
        // IDEAS, then the catalogue's, then what was typed; an id is there once and the first stays.
        let index = FirstRunIdeas.ideaIndex([typed, typed])
        #expect(index.values.count == 15 + 62 + 1)
        #expect(index.values.prefix(15).map(\.id) == FirstRunIdeas.ideas.map(\.id))
        #expect(index.values.last == typed)
        #expect(index.has("preset:athlete-run") && !index.has("preset:gen-water") && !index.has("idea:pottery"))
        #expect(index["custom:pottery"] == nil)
        var other = FirstRunIdeas.ideas[0]
        other.label = "Another"
        #expect(FirstRunIdeas.ideaIndex([other])["idea:running"]?.label == "Running")
        // Two ids are one when their code units are: "é" typed two ways is two ideas.
        let composed = try #require(FirstRunIdeas.customIdea("\u{E9}clair"))
        let decomposed = try #require(FirstRunIdeas.customIdea("e\u{301}clair"))
        let both = FirstRunIdeas.ideaIndex([composed, decomposed])
        #expect(both.values.count == 15 + 62 + 2)
        #expect(both[composed.id]?.label.unicodeScalars.count == 6 && both[decomposed.id]?.label.unicodeScalars.count == 7)
    }

    @Test func findIdea() throws {
        let index = FirstRunIdeas.ideaIndex()
        #expect(FirstRunIdeas.findIdea("water", index)?.id == "idea:water")
        #expect(FirstRunIdeas.findIdea("  WATER ", index)?.id == "idea:water")
        #expect(FirstRunIdeas.findIdea("guitar   practice", index)?.id == "idea:guitar")
        #expect(FirstRunIdeas.findIdea("pottery", index) == nil)
        #expect(FirstRunIdeas.findIdea("", index) == nil)
        #expect(FirstRunIdeas.findIdea(nil, index) == nil)
        #expect(FirstRunIdeas.findIdea("water", nil) == nil)
        // A typed idea in the index is found again.
        let typed = try #require(FirstRunIdeas.customIdea("Pottery class"))
        #expect(FirstRunIdeas.findIdea(" pottery  CLASS", FirstRunIdeas.ideaIndex([typed])) == typed)
        // A catalogue idea is found by its preset's name.
        #expect(FirstRunIdeas.findIdea("garden log", index)?.id == "preset:gardener-log")
    }

    // MARK: The fixture: firstRunIdeas.js

    private static func same(_ idea: FirstRunIdea, _ row: JSIdeasFixture.Idea, _ rows: inout Mismatches) {
        rows.checkText(idea.id, row.id, "id")
        rows.checkText(idea.key, row.key, "\(row.id): key")
        rows.checkText(idea.label, row.label, "\(row.id): label")
        rows.checkText(idea.prompt, row.prompt, "\(row.id): prompt")
        rows.checkText(idea.note, row.note, "\(row.id): note")
        rows.checkText(idea.slot.rawValue, row.slot, "\(row.id): slot")
        rows.checkText(idea.sensitive, row.sensitive, "\(row.id): sensitive")
        rows.check(idea.custom, row.custom ?? false, "\(row.id): custom")
        rows.check(idea.asked, row.asked, "\(row.id): asked")
        rows.check(idea.preset.raw, row.preset, "\(row.id): preset")
    }

    @Test func theIdeasAsTheModuleExportsThem() throws {
        let fixture: JSIdeasFixture = try JSCataloguesFixture.load("js-catalogues-ideas")
        var rows = Mismatches()
        rows.check(FirstRunIdeas.ideas.count, fixture.ideas.count, "IDEAS.length")
        for (idea, row) in zip(FirstRunIdeas.ideas, fixture.ideas) { Self.same(idea, row, &rows) }
        let groups = FirstRunIdeas.ideaGroups()
        rows.check(groups.map(\.id), fixture.groups.map(\.id), "ideaGroups(): the groups")
        for (group, row) in zip(groups, fixture.groups) {
            rows.checkText(group.label, row.label, "\(row.id): label")
            rows.check(group.ideas.count, row.ideas.count, "\(row.id): how many ideas")
            for (idea, want) in zip(group.ideas, row.ideas) { Self.same(idea, want, &rows) }
        }
        // The shape each chip draws, which the fixture holds beside its fields.
        for row in fixture.made {
            let idea = try #require(FirstRunIdeas.ideas.first { $0.id == row.id }, "\(row.id)")
            rows.check(PresetShapes.shape(of: idea.preset).rawValue, row.shape, "shapeOf(\(row.id))")
        }
        rows.report("firstRunIdeas.js#IDEAS, ideaGroups")
    }

    @Test func typedNamesAsTheJSMakesThem() throws {
        let fixture: JSIdeasFixture = try JSCataloguesFixture.load("js-catalogues-ideas")
        var rows = Mismatches()
        for row in fixture.names {
            let what = row.text.map { "\"\($0)\"" } ?? "nil"
            rows.checkText(FirstRunIdeas.customName(row.text), row.name, "customName(\(what))")
            let idea = FirstRunIdeas.customIdea(row.text)
            rows.checkText(idea?.id, row.id, "customIdea(\(what)).id")
            if let idea {
                // The exporter checked the rest of the JS's idea: a yes or no named for the words, in the evening.
                rows.checkText(idea.label, row.name, "customIdea(\(what)).label")
                rows.check(idea.preset.raw, ["substrate": "number", "inputMethod": "toggle", "name": .string(row.name)], "customIdea(\(what)).preset")
                rows.check(idea.slot == .evening && idea.custom && idea.asked, true, "customIdea(\(what)): in the evening, typed, asked")
            }
        }
        #expect(fixture.names.contains { $0.id == nil })
        rows.report("firstRunIdeas.js#customName, customIdea")
    }

    @Test func theIndexAndFindIdeaAsTheJSAnswers() throws {
        let fixture: JSIdeasFixture = try JSCataloguesFixture.load("js-catalogues-ideas")
        let extra = { (typed: [String]) in typed.compactMap { FirstRunIdeas.customIdea($0) } }
        var rows = Mismatches()
        for row in fixture.index {
            let index = FirstRunIdeas.ideaIndex(extra(row.typed))
            rows.check(JSCataloguesFixture.units(index.values.map(\.id)), JSCataloguesFixture.units(row.ids), "ideaIndex(\(row.typed)): the ids, in order")
            rows.check(row.ids.allSatisfy { index.has($0) && index[$0]?.id.utf8.elementsEqual($0.utf8) == true }, true, "ideaIndex(\(row.typed)): each id finds its idea")
        }
        for row in fixture.finds {
            let index = FirstRunIdeas.ideaIndex(extra(row.typed ?? []))
            rows.checkText(FirstRunIdeas.findIdea(row.text, index)?.id, row.r, "findIdea(\(row.text.map { "\"\($0)\"" } ?? "nil"), ideaIndex(\(row.typed ?? [])))")
        }
        #expect(fixture.finds.contains { $0.r == nil } && fixture.finds.contains { $0.r?.hasPrefix("custom:") == true })
        rows.report("firstRunIdeas.js#ideaIndex, findIdea")
    }
}
