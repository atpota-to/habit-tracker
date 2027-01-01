// First run's ideas: `src/utils/firstRunIdeas.js`
// (docs/ios/port/05-utils-trackers.md §5.13.1, §2.34; check-welcome.mjs
// 'ideas', check-presets.mjs). Every chip, group and note is held to the web's
// own answers in `IdeasCatalogueTests` (`ideas.json`); these are the facts a
// reader would look for by name. Seeded fields are `FirstRun.seedItemsFor`'s.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FirstRunIdeasTests {
    static let us = Locale(identifier: "en_US")

    // MARK: The fifteen

    @Test(arguments: [
        ("idea:running", "Running", "fit-run", .evening, true, "500 km a year", "310 mi a year"),
        ("idea:water", "Water", "gen-water", .evening, true, "8 a day", "8 a day"),
        ("idea:mood", "Mood", "gen-mood", .evening, true, "1 to 5", "1 to 5"),
        ("idea:books", "Books", "reader-books", .evening, false, "24 a year", "24 a year"),
        ("idea:sleep", "Sleep", "gen-sleep", .morning, true, "7 to 9 hrs", "7 to 9 hrs"),
        ("idea:meditation", "Meditation", "gen-meditate", .morning, true, "every day", "every day"),
        ("idea:strength", "Strength training", "athlete-strength", .evening, true, "3 a week", "3 a week"),
        ("idea:steps", "Steps", "gen-steps", .evening, true, "8,000 a day", "8,000 a day"),
        ("idea:weight", "Weight", "health-weight", .morning, true, "kg", "lb"),
        ("idea:journal", "Journal", "mind-journal", .evening, true, nil, nil),
        ("idea:reading", "Reading", "reader-timer", .evening, true, "every day", "every day"),
        ("idea:films", "Films", "film-count", .evening, false, "52 a year", "52 a year"),
        ("idea:guitar", "Guitar practice", "musician-timer", .evening, true, "150 hours a year", "150 hours a year"),
        ("idea:coffee", "Coffee", "coffee-cups", .evening, true, "a count", "a count"),
        ("idea:bluesky", "Bluesky posts", "online-posts", .evening, false, "counts itself", "counts itself"),
    ] as [(String, String, String, IdeaSlot, Bool, String?, String?)])
    func eachIdea(_ id: String, _ label: String, _ presetId: String, _ slot: IdeaSlot, _ asked: Bool, _ note: String?,
                  _ imperial: String?) throws {
        let idea = try #require(FirstRunIdeas.ideas.first { $0.id == id })
        #expect(idea.label == label && idea.slot == slot && idea.asked == asked && idea.presetId == presetId)
        // A catalogue idea's note is its reader's, never one of its own.
        #expect(idea.note == nil)
        #expect(idea.note(system: .metric, locale: Self.us) == note && idea.note(system: .imperial, locale: Self.us) == imperial)
        #expect(!idea.isCustom)
        #expect(idea.preset.name == label && idea.preset.id == presetId)
        // Each has an emoji of its own, one whole emoji (D-37; which one,
        // `TrackerMarksTests.everyIdeaStartsWithAnEmoji`).
        let icon = try #require(idea.preset.icon)
        #expect(!icon.isEmpty && TrackerGlyph.emoji(of: icon) == icon)
        // A question of its own, where it has one, is a question; one that
        // counts itself is never asked.
        if let prompt = idea.prompt { #expect(prompt.count <= 120 && prompt.hasSuffix("?") && asked) }
    }

    @Test func inTheirOrder() {
        #expect(FirstRunIdeas.ideas.map(\.label) == [
            "Running", "Water", "Mood", "Books", "Sleep", "Meditation", "Strength training", "Steps", "Weight", "Journal",
            "Reading", "Films", "Guitar practice", "Coffee", "Bluesky posts",
        ])
        // Seven ways of logging between them: a workout and a form, a count, a
        // rating, an amount, a yes or no, a journal and a clock.
        let kinds = Set(FirstRunIdeas.ideas.map { "\($0.preset.substrate.rawValue) \($0.preset.raw["inputMethod"]?.stringValue ?? "")" })
        #expect(kinds.count == 7)
    }

    @Test func theirPresets() throws {
        func raw(_ id: String) throws -> JSONObject { try #require(FirstRunIdeas.ideas.first { $0.id == id }).preset.raw }
        // The catalogue's preset, under the chip's own colour, with its emoji (D-37).
        #expect(try raw("idea:water") == [
            "id": "gen-water", "substrate": "number", "inputMethod": "counter", "name": "Water", "icon": "💧", "unit": "glasses",
            "color": "slate", "goal": ["type": "streak", "frequency": "daily", "timesPerPeriod": 8],
            "blurb": "Tap a glass each time, eight a day",
        ])
        #expect(try raw("idea:coffee") == [
            "id": "coffee-cups", "substrate": "number", "inputMethod": "counter", "name": "Coffee", "icon": "☕", "unit": "cups",
            "color": "kraft", "blurb": "Tap a cup each time",
        ])
        #expect(try raw("idea:weight") == [
            "id": "health-weight", "substrate": "number", "inputMethod": "value", "name": "Weight", "icon": "\u{2696}\u{FE0F}",
            "dimension": "mass", "unit": "kg", "color": "moss", "slot": "morning", "blurb": "A weigh-in, as often as you like",
        ])
        #expect(try raw("idea:bluesky")["connection"] == ["collection": "app.bsky.feed.post", "metric": "count"])
        // A chip may rename its preset and give it another emoji.
        let reading = try raw("idea:reading"), timer = try #require(OnboardingPresets.preset("reader-timer"))
        #expect(reading["name"] == "Reading" && reading["icon"] == "📖" && timer.name != "Reading")
        #expect(try raw("idea:guitar")["name"] == "Guitar practice" && raw("idea:strength")["name"] == "Strength training")
        // Running is a workout with a goal for the year on its distance; Books
        // and Films are kept in Bookhive and Popfeed.
        let running = try raw("idea:running")
        #expect(running["entryMode"] == "workout" && running["sport"] == "run")
        #expect(running["goal"] == ["type": "reach", "aggregation": "sum", "perYear": 500, "basis": "field", "key": "distance"])
        #expect(Library.libraryOfConnection(try raw("idea:books")["connection"]) == .books)
        #expect(Library.libraryOfConnection(try raw("idea:films")["connection"]) == .films)
    }

    // MARK: More ideas

    @Test func theGroups() {
        let groups = FirstRunIdeas.ideaGroups()
        #expect(groups.map(\.label) == [
            "Fitness", "Health and body", "Mind", "Reading", "Film and TV", "Listening", "Writing", "Art and making", "Playing music",
            "Learning", "Work and focus", "Money", "Home", "Family and friends", "Garden", "Farm and land", "Kitchen", "Food and drink",
            "Outdoors", "Pets", "Games", "Online", "Cutting back",
        ])
        #expect(groups.map(\.id) == OnboardingPresets.personas.map(\.id))
        // Whole: every preset of its group, in the group's order.
        #expect(groups.map { $0.ideas.compactMap(\.presetId) } == OnboardingPresets.personas.map(\.presetIds))
        #expect(groups.allSatisfy { !$0.emoji.isEmpty && TrackerGlyph.emoji(of: $0.emoji) == $0.emoji })
        // A preset a chip stands for is the chip's idea, and one two groups
        // name is one idea in both: the same thing is never two picks.
        let fitness = groups[0].ideas.map(\.id)
        #expect(fitness.prefix(4) == ["idea:running", "idea:strength", "preset:athlete-timer", "idea:steps"])
        let ideas = groups.flatMap(\.ideas)
        #expect(ideas.count == 148 && Set(ideas.map(\.id)).count == 145)
        for id in ["mind-outside", "music-scrobbles", "money-nospend"] {
            #expect(groups.count { $0.ideas.contains { $0.presetId == id } } == 2, "\(id)")
        }
        #expect(ideas.allSatisfy { !TrackerGlyph.emoji(of: $0.preset.icon).isEmpty })
        #expect(ideas.allSatisfy { $0.id == "preset:\($0.preset.id)" || FirstRunIdeas.ideas.contains($0) })
        // What a check-in can't ask: what counts itself, and a project.
        #expect(ideas.filter { !$0.asked }.allSatisfy { $0.preset.substrate == .project || $0.preset.raw["connection"] != nil })
        #expect(ideas.filter { $0.preset.substrate == .project }.allSatisfy { !$0.asked })
        #expect(ideas.filter { $0.slot == .morning }.compactMap(\.presetId)
            == ["gen-sleep", "health-weight", "athlete-rhr", "health-pressure", "health-medication", "health-vitamins", "gen-meditate",
                "mind-dreams"])
        #expect(ideas.first { $0.presetId == "online-likes" }?.note(system: .metric, locale: Self.us) == "counts itself")
    }

    @Test func howManyOfAGroupArePicked() {
        let groups = FirstRunIdeas.ideaGroups()
        let picked = ["idea:running", "preset:fit-ride", "idea:books", "custom:knitting"]
        #expect(groups[0].pickedCount(picked) == 2 && groups[3].pickedCount(picked) == 1 && groups[2].pickedCount(picked) == 0)
        #expect(groups[0].pickedCount([]) == 0)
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
