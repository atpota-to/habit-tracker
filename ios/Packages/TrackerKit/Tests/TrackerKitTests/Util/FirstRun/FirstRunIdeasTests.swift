// First run's ideas: `src/utils/firstRunIdeas.js`
// (docs/ios/port/05-utils-trackers.md §5.13.1; check-welcome.mjs 'ideas').
// The table's glyphs are TrackerGlyph's test's, and its seeded fields
// `FirstRun.seedItemsFor`'s.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FirstRunIdeasTests {
    // MARK: The fifteen

    @Test(arguments: [
        ("idea:running", "Running", .evening, true, nil),
        ("idea:water", "Water", .evening, true, nil),
        ("idea:mood", "Mood", .evening, true, nil),
        ("idea:reading", "Reading", .evening, true, nil),
        ("idea:sleep", "Sleep", .morning, true, nil),
        ("idea:meditation", "Meditation", .morning, true, nil),
        ("idea:workouts", "Workouts", .evening, true, nil),
        ("idea:steps", "Steps", .evening, true, nil),
        ("idea:weight", "Weight", .morning, true, nil),
        ("idea:journal", "Journal", .evening, true, nil),
        ("idea:stretching", "Stretching", .evening, true, nil),
        ("idea:gardening", "Gardening", .evening, true, nil),
        ("idea:guitar", "Guitar practice", .evening, true, nil),
        ("idea:coffee", "Coffee", .evening, true, nil),
        ("idea:bluesky", "Bluesky posts", .evening, false, "counts itself"),
    ] as [(String, String, IdeaSlot, Bool, String?)])
    func eachIdea(_ id: String, _ label: String, _ slot: IdeaSlot, _ asked: Bool, _ note: String?) throws {
        let idea = try #require(FirstRunIdeas.ideas.first { $0.id == id })
        #expect(idea.label == label && idea.slot == slot && idea.asked == asked)
        #expect(idea.note == note)
        #expect(!idea.isCustom)
        #expect(idea.preset.name == label)
        // Each has an emoji of its own, one whole emoji (D-36; which one,
        // `TrackerMarksTests.everyIdeaStartsWithAnEmoji`).
        let icon = try #require(idea.preset.icon)
        #expect(!icon.isEmpty && TrackerGlyph.emoji(of: icon) == icon)
        if asked {
            let prompt = try #require(idea.prompt)
            #expect(prompt.count <= 120 && prompt.hasSuffix("?"))
        } else {
            #expect(idea.prompt == nil)
        }
    }

    @Test func inTheArtboardsOrder() {
        #expect(FirstRunIdeas.ideas.map(\.label) == [
            "Running", "Water", "Mood", "Reading", "Sleep", "Meditation", "Workouts", "Steps", "Weight", "Journal",
            "Stretching", "Gardening", "Guitar practice", "Coffee", "Bluesky posts",
        ])
    }

    @Test func theirPresets() throws {
        func raw(_ id: String) throws -> JSONObject { try #require(FirstRunIdeas.ideas.first { $0.id == id }).preset.raw }
        // From the catalogue, under its own name and colour, with the preset's emoji (D-36).
        #expect(try raw("idea:water") == [
            "id": "gen-water", "substrate": "number", "inputMethod": "counter", "name": "Water", "icon": "💧", "unit": "glasses",
            "color": "slate", "goal": ["type": "streak", "frequency": "daily", "timesPerPeriod": 8],
            "blurb": "Tap a glass each time; aim for 8 a day",
        ])
        #expect(try raw("idea:coffee") == [
            "id": "coffee-cups", "substrate": "number", "inputMethod": "counter", "name": "Coffee", "icon": "☕", "unit": "cups",
            "color": "kraft", "blurb": "Tap a cup each time",
        ])
        // The app's own, with no id.
        #expect(try raw("idea:weight") == [
            "substrate": "number", "inputMethod": "value", "name": "Weight", "icon": "\u{2696}\u{FE0F}", "dimension": "mass", "unit": "kg",
        ])
        #expect(try #require(FirstRunIdeas.ideas.first { $0.id == "idea:weight" }).preset.id == "")
        #expect(try raw("idea:bluesky")["connection"] == ["collection": "app.bsky.feed.post", "metric": "count"])
    }

    // MARK: More ideas

    @Test func theGroups() {
        let want: [(String, String, String)] = [
            ("athlete", "Athlete", "athlete-workout, athlete-timer, athlete-run, athlete-strength, athlete-rhr, athlete-race (not asked)"),
            ("writer", "Writer", "writer-daily, writer-log, writer-wpd, writer-words, writer-draft (not asked)"),
            ("artist", "Artist", "artist-sketch, artist-hours, artist-sketchbook, artist-series (not asked)"),
            ("engineer", "Engineer", "engineer-ship, engineer-log, engineer-focus-timer, engineer-problems, engineer-side (not asked)"),
            ("parent", "Parent", "parent-read, parent-dinner, parent-outings, parent-party (not asked)"),
            ("student", "Student", "student-study, student-hours, student-books, student-paper (not asked)"),
            ("gardener", "Gardener", "gardener-log, gardener-water, gardener-seedlings, gardener-harvest, gardener-beds (not asked)"),
            ("farmer", "Farmer", "farmer-chores, farmer-harvest, farmer-rain, farmer-planting (not asked)"),
            ("cook", "Cook / homesteader", "cook-home, cook-recipes, cook-grocery, cook-preserve (not asked)"),
            ("musician", "Musician", "musician-practice, musician-timer, musician-songs, musician-ep (not asked)"),
            ("reader", "Reader", "reader-daily, reader-shelf, reader-progress, reader-books, reader-timer, reader-pages"),
            ("cinephile", "Film buff", "film-log, film-count, tv-log"),
            ("musiclover", "Music lover", "music-scrobbles (not asked), music-artists (not asked), music-albums"),
            ("taster", "Food & drink", "wine-journal, coffee-log"),
            ("gamer", "Gamer", "games-backlog, games-score, games-playtime"),
        ]
        let groups = FirstRunIdeas.ideaGroups()
        #expect(groups.map(\.id) == want.map(\.0) && groups.map(\.label) == want.map(\.1))
        for (group, row) in zip(groups, want) {
            #expect(group.ideas.map { $0.preset.id + ($0.asked ? "" : " (not asked)") }.joined(separator: ", ") == row.2, "\(row.0)")
        }
        let ideas = groups.flatMap(\.ideas)
        #expect(Set(ideas.map(\.id)).count == ideas.count)
        // Each keeps its preset's emoji (the web's 62, none without one).
        #expect(ideas.count == 62)
        #expect(ideas.allSatisfy { $0.id == "preset:\($0.preset.id)" && !TrackerGlyph.emoji(of: $0.preset.icon).isEmpty && $0.slot == .evening })
        #expect(ideas.filter { $0.note == "counts itself" }.map(\.preset.id) == ["music-scrobbles", "music-artists"])
        #expect(ideas.filter { $0.preset.substrate == .project }.allSatisfy { !$0.asked })
    }

    // MARK: Typed

    @Test func aTypedName() {
        #expect(FirstRunIdeas.customName("  pottery   class ") == "Pottery class")
        #expect(FirstRunIdeas.customName(String(repeating: "x", count: 70)) == "X" + String(repeating: "x", count: 63))
        // Counted in code points, and a first letter past the BMP stays.
        #expect(FirstRunIdeas.customName(String(repeating: "🎨", count: 70)) == String(repeating: "🎨", count: 64))
        #expect(FirstRunIdeas.customName("🎨 paint") == "🎨 paint")
        #expect(FirstRunIdeas.customName("ßß") == "SSß")
        #expect(FirstRunIdeas.customName(" \n ") == "")
    }

    @Test func aTypedIdea() throws {
        let c = try #require(FirstRunIdeas.customIdea("Pottery class"))
        #expect(c.id == "custom:pottery class" && c.label == "Pottery class")
        #expect(c.isCustom && c.asked && c.slot == .evening && c.prompt == nil)
        #expect(c.preset.raw == ["substrate": "number", "inputMethod": "toggle", "name": "Pottery class"])
        #expect(FirstRunIdeas.customIdea("  pottery   class ") == c)
        #expect(FirstRunIdeas.customIdea("   ") == nil)
        #expect(FirstRunIdeas.customIdea("ΣΑΣ")?.id == "custom:σας")
    }

    @Test func theIndex() throws {
        let c = try #require(FirstRunIdeas.customIdea("Pottery class"))
        let index = FirstRunIdeas.ideaIndex([c])
        #expect(index[c.id] == c)
        #expect(FirstRunIdeas.ideaIndex()["idea:mood"]?.label == "Mood")
        #expect(FirstRunIdeas.ideaIndex()[c.id] == nil)
        #expect(index.ideas.first?.id == "idea:running" && index.ideas.last?.id == c.id)
        #expect(Set(index.ideas.map(\.id)).count == index.ideas.count)
        // The first of an id wins.
        var other = c
        other.label = "Another"
        #expect(FirstRunIdeas.ideaIndex([c, other])[c.id]?.label == "Pottery class")
    }

    /// Two spellings of one word are two ideas, each found by its own (Node).
    @Test func anIdeaIsItsCodeUnits() throws {
        let composed = try #require(FirstRunIdeas.customIdea("Caf\u{E9}"))
        let decomposed = try #require(FirstRunIdeas.customIdea("Cafe\u{301}"))
        let index = FirstRunIdeas.ideaIndex([composed, decomposed])
        #expect(index.ideas.count == FirstRunIdeas.ideaIndex().ideas.count + 2)
        #expect(index[decomposed.id]?.label.unicodeScalars.count == 5)
        #expect(FirstRunIdeas.findIdea("CAFE\u{301}", index)?.label.unicodeScalars.count == 5)
        #expect(FirstRunIdeas.findIdea("CAF\u{C9}", index)?.label.unicodeScalars.count == 4)
    }

    @Test func aTypedWordFindsItsChip() throws {
        let index = FirstRunIdeas.ideaIndex()
        #expect(FirstRunIdeas.findIdea("water", index)?.id == "idea:water")
        #expect(FirstRunIdeas.findIdea("  WATER ", index)?.id == "idea:water")
        #expect(FirstRunIdeas.findIdea("guitar   practice", index)?.id == "idea:guitar")
        #expect(FirstRunIdeas.findIdea("pottery", index) == nil)
        #expect(FirstRunIdeas.findIdea("", index) == nil)
        #expect(FirstRunIdeas.findIdea("water", nil) == nil)
        let c = try #require(FirstRunIdeas.customIdea("Pottery class"))
        #expect(FirstRunIdeas.findIdea("POTTERY class", FirstRunIdeas.ideaIndex([c])) == c)
    }
}
