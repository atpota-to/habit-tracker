// An area from a template and first run's areas: `src/utils/areas.js`
// (docs/ios/port/08-utils-privacy-areas.md §2.4.9, §2.4.10, §3.5, vectors
// §5.4.12) and `scripts/check-areas.mjs`'s groups on them, computed by Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AreasTemplateTests {
    typealias X = AreasFixture
    private static let cal = StoreVectors.london

    /// The farm's Eggs by another case, its harvest as a journal, its chores
    /// archived and its rain in the private space.
    private static let mine = [
        X.tracker(.number, "3ke", "eggs"),
        X.tracker(.list, "3kh", "Crop yield"),
        X.tracker(.number, "3kc", "Livestock check", ["archivedAt": "2026-10-01T00:00:00Z"]),
        X.spaced(X.personal, .number, "3kr", "Rainfall"),
    ]

    private func rows(_ draft: [AreaTemplateRow]) -> [String] {
        draft.map { "\($0.presetId), \($0.name), \($0.substrate.rawValue), \($0.existing?.rkey ?? "nil"), \($0.checked), \($0.description ?? "nil")" }
    }
    private func template(_ presetIds: [String]) -> AreaTemplate {
        AreaTemplate(id: "x", name: "X", blurb: "", presetIds: presetIds, persona: nil)
    }
    private func seeds(_ draft: [AreaTemplateRow], _ system: UnitSystem = .metric) -> [TemplateSeedItem] {
        Areas.templateSeedItems(draft, now: X.now, system: system, cal: Self.cal)
    }

    // MARK: The checklist

    /// Its starter rows start ticked (D-60: the farm's first three), and the
    /// one you already have, which only joins.
    @Test func aTrackerYouHaveJoins() {
        let draft = Areas.templateDraft(id: "farmer", trackers: Self.mine)
        #expect(rows(draft) == [
            "farmer-chores, Livestock check, number, nil, true, nil",
            "farmer-rain, Rainfall, number, nil, true, nil",
            "farmer-harvest, Crop yield, number, nil, true, nil",
            "farmer-eggs, Eggs, number, 3ke, true, You have eggs: it joins the area.",
            "farmer-notes, Field notes, list, nil, false, nil",
            "farmer-planting, Spring planting, project, nil, false, nil",
        ])
        #expect(Areas.templateDraft(AreaTemplates.template("farmer"), trackers: Self.mine) == draft)
        #expect(draft.map(\.id) == draft.map(\.presetId))
        // With none of your own: the starter rows alone.
        #expect(Areas.templateDraft(id: "farmer").map(\.checked) == [true, true, true, false, false, false])
    }

    @Test func aChecklistsRows() {
        #expect(Areas.templateDraft(id: nil).isEmpty && Areas.templateDraft(id: "nope").isEmpty && Areas.templateDraft(nil).isEmpty)
        let odd = Areas.templateDraft(template(["gen-water", "gen-water", "nope", "gen-sleep"]))
        #expect(odd.map(\.presetId) == ["gen-water", "gen-sleep"])
        // A template that names no starter ticks every row.
        #expect(odd.map(\.checked) == [true, true])
        #expect(rows(Areas.templateDraft(id: "reader")) == [
            "reader-books, Books, number, nil, true, nil", "reader-timer, Reading time, time, nil, true, nil",
            "reader-quotes, Quotes, list, nil, true, nil", "reader-daily, Read 20 minutes, number, nil, false, nil",
            "reader-pages, Pages read, number, nil, false, nil", "reader-articles, Articles read, number, nil, false, nil",
            "reader-progress, Reading progress, dataset, nil, false, nil",
        ])
        // Training: four of its ten.
        #expect(Areas.templateDraft(id: "athlete").filter(\.checked).map(\.presetId)
            == ["fit-run", "athlete-strength", "athlete-timer", "gen-steps"])
    }

    @Test func theTrackerYouHave() {
        func found(_ name: String?, _ substrate: Substrate? = .number, _ trackers: [TrackerRef] = Self.mine) -> String? {
            Areas.existingForPreset(name: name, substrate: substrate, trackers: trackers)?.rkey
        }
        #expect(found("  EGGS ") == "3ke")
        #expect(found("Eggs", .time) == nil && found(nil) == nil && found("  ") == nil && found("Eggs", nil) == nil)
        // Only the archived one, and only the one in a space.
        #expect(found("Livestock\t  check") == nil && found("Rainfall") == nil)
        #expect(found("Morning  livestock   check", .number, [X.tracker(.number, "3kz", " morning livestock\tCHECK ")]) == "3kz")
        #expect(found("Water", .number, [X.tracker(.number, "a", "Water"), X.tracker(.number, "b", "water")]) == "a")
        #expect(Areas.existingForPreset(OnboardingPresets.preset("farmer-eggs"), trackers: Self.mine)?.rkey == "3ke")
        #expect(Areas.existingForPreset(nil, trackers: Self.mine) == nil)
        let blank = Areas.templateDraft(template(["gen-water"]), trackers: [X.tracker(.number, "b", "  ")])
        #expect(blank[0].existing == nil && blank[0].description == nil)
        // JS `toLowerCase` ends a word's sigma as a final one.
        #expect(found("ΟΔΟΣ", .number, [X.tracker(.number, "s", "οδος")]) == "s")
    }

    /// A workout named Running joins Running; a number Run is another tracker.
    @Test func yourRunning() {
        let trackers = [X.tracker(.dataset, "3krun", "Running"), X.tracker(.number, "3kr2", "Run")]
        let draft = Areas.templateDraft(id: "running", trackers: trackers)
        #expect(draft.map(\.presetId) == ["workout-run", "athlete-rhr", "gen-sleep", "athlete-race"])
        #expect(draft[0].existing == trackers[0] && draft[0].description == "You have Running: it joins the area.")
        #expect(draft.dropFirst().allSatisfy { $0.existing == nil && $0.description == nil })
    }

    // MARK: Making it

    /// Everything ticked but the planting project.
    private var farm: [AreaTemplateRow] {
        Areas.templateDraft(id: "farmer", trackers: Self.mine).map { row in
            var out = row
            out.checked = row.presetId != "farmer-planting"
            return out
        }
    }

    @Test func theTrackersToMake() {
        // As it opens it makes the starter rows it doesn't already have.
        #expect(seeds(Areas.templateDraft(id: "farmer", trackers: Self.mine)).map(\.id) == ["farmer-chores", "farmer-rain", "farmer-harvest"])
        let items = seeds(farm)
        #expect(items.map(\.id) == ["farmer-chores", "farmer-rain", "farmer-harvest", "farmer-notes"])
        #expect(items.map(\.substrate) == [.number, .number, .number, .list])
        for system in UnitSystem.allCases {
            for item in seeds(farm, system) {
                let preset = OnboardingPresets.preset(item.id)
                #expect(item.fields == Drafts.presetFields(preset, now: X.now, system: system, cal: Self.cal))
            }
        }
        let rain: JSONObject = [
            "name": "Rainfall", "icon": "🌧️", "color": "slate", "inputMethod": "value", "dimension": "length", "unit": "m", "scale": 4,
        ]
        #expect(items[1].fields == rain.merging(["unitOverride": "mm"]) { $1 })
        #expect(seeds(farm, .imperial)[1].fields == rain)
        // A goal for the year (D-60): on 3 November, the share of 500 kg the
        // rest of the year asks for, a round figure in the maker's own unit.
        func yield(_ target: Int) -> JSONObject {
            [
                "name": "Crop yield", "icon": "🧺", "color": "mustard", "inputMethod": "value", "dimension": "mass", "unit": "g", "scale": 1,
                "goal": [
                    "type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": .int(target),
                    "startDate": "2026-11-03T12:00:00.000Z", "deadline": "2026-12-31T12:00:00.000Z",
                ],
            ]
        }
        #expect(items[2].fields == yield(810_000))
        #expect(seeds(farm, .imperial)[2].fields == yield(816_466))
    }

    @Test func eachMadeOnce() {
        func row(_ id: String, _ checked: Bool = true) -> AreaTemplateRow {
            AreaTemplateRow(presetId: id, name: id, substrate: .number, checked: checked)
        }
        #expect(seeds([row("gen-water"), row("gen-water"), row("nope"), row("gen-sleep", false)]).map(\.id) == ["gen-water"])
        #expect(seeds([]).isEmpty)
        let created = ["a": "at://x/c/1", "b": "at://x/c/1", "c": "  ", "d": "at://x/c/2"]
        #expect(Areas.templateFolderMembers([row("a"), row("b"), row("c"), row("d", false)], created: created) == ["at://x/c/1"])
    }

    @Test func cyclingMakesAllFour() {
        let items = seeds(Areas.templateDraft(id: "cycling"))
        #expect(items.map { "\($0.id) \($0.substrate.rawValue)" }
            == ["workout-ride dataset", "athlete-rhr number", "gen-sleep number", "cycling-maintenance list"])
        let ride = items[0].fields
        #expect(ride["entryMode"] == "workout" && ride["sport"] == "ride" && ride["inputMethod"] == "form" && ride["name"] == "Cycling")
        #expect(ride["metrics"]?.arrayValue?.count == 4)
        // Its heart rate is off your profile until Public is picked (D-35).
        for item in items {
            let built = Drafts.presetFields(OnboardingPresets.preset(item.id), now: X.now, system: .metric, cal: Self.cal) ?? [:]
            #expect(item.fields == HealthData.withHeartVisibility(built, nil) && (item.fields == built) == (item.id != "workout-ride"))
        }
    }

    /// check-areas.mjs' vectors: what has to be picked first, and where the
    /// answers go (D-35).
    @Test func whoCanSeeThem() throws {
        let draft = Areas.templateDraft(id: "cycling")
        func asks(_ rows: [AreaTemplateRow]) -> [String] { Areas.templatePicks(rows).map(\.name) }
        #expect(asks(draft) == ["Cycling’s heart rate", "Resting heart rate", "Sleep"])
        #expect(asks(Areas.templateDraft(id: "cycling", starts: .unlisted)) == ["Resting heart rate", "Sleep"])
        #expect(asks(draft.map { row in
            var out = row
            out.checked = row.presetId != "gen-sleep"
            return out
        }) == ["Cycling’s heart rate", "Resting heart rate"], "never about one left out")
        let running = [X.tracker(.dataset, "3krun", "Running")]
        #expect(asks(Areas.templateDraft(id: "running", trackers: running)) == ["Resting heart rate", "Sleep"], "nor one you already have")
        let answered = draft.map { row in
            var out = row
            if row.asks.tracker { out.visibility = .unlisted }
            if row.asks.heart { out.heart = .public }
            return out
        }
        #expect(Areas.templatePicks(answered).allSatisfy { $0.value != nil })
        let made = Dictionary(uniqueKeysWithValues: seeds(answered).map { ($0.id, $0.fields) })
        #expect(made["gen-sleep"]?["visibility"] == "unlisted" && made["athlete-rhr"]?["visibility"] == "unlisted")
        let ride = try #require(made["workout-ride"])
        #expect(ride["visibility"] == nil && ride["fields"]?.arrayValue?.contains { $0.objectValue?["visibility"] != nil } == false)
    }

    /// The template's order, your eggs in the farm's Eggs' place.
    @Test func theMadeAreasOrder() {
        let created = Dictionary(uniqueKeysWithValues: seeds(farm).map { ($0.id, X.pub($0.substrate.collection, "3k\($0.id)")) })
        #expect(Areas.templateFolderMembers(farm, created: created) == [
            X.pub(.number, "3kfarmer-chores"), X.pub(.number, "3kfarmer-rain"), X.pub(.number, "3kfarmer-harvest"), X.pub(.number, "3ke"),
            X.pub(.list, "3kfarmer-notes"),
        ])
        #expect(Areas.templateFolderMembers(farm) == [X.pub(.number, "3ke")])
        #expect(Areas.templateFolderMembers([]).isEmpty)
    }

    // MARK: First run

    /// Every chip is a catalogue preset under the chip's own name (D-60).
    @Test func whatTheChipsStandFor() {
        let chips = [
            "idea:running": "fit-run", "idea:water": "gen-water", "idea:mood": "gen-mood", "idea:books": "reader-books",
            "idea:sleep": "gen-sleep", "idea:meditation": "gen-meditate", "idea:strength": "athlete-strength", "idea:steps": "gen-steps",
            "idea:weight": "health-weight", "idea:journal": "mind-journal", "idea:reading": "reader-timer", "idea:films": "film-count",
            "idea:guitar": "musician-timer", "idea:coffee": "coffee-cups", "idea:bluesky": "online-posts",
        ]
        for idea in FirstRunIdeas.ideas {
            #expect(Areas.presetIdOfIdea(idea.id) == chips[idea.id], "\(idea.id)")
            #expect(idea.presetId == chips[idea.id], "\(idea.id)")
        }
        #expect(FirstRunIdeas.ideas.count == chips.count)
        #expect(Areas.presetIdOfIdea("preset:fit-ride") == "fit-ride")
        #expect(Areas.presetIdOfIdea("preset:athlete-run") == "athlete-run" && Areas.presetIdOfIdea("preset:workout-run") == "workout-run")
        for id in ["preset:nope", "preset:", "custom:knitting", "", nil, "gen-water", "constructor", "toString"] {
            #expect(Areas.presetIdOfIdea(id) == nil, "\(String(describing: id))")
        }
        #expect(Areas.presetIdOfIdea(FirstRunIdeas.customIdea("Knitting")?.id) == nil)
    }

    /// More ideas shows a group whole, so a chip's preset is there as the chip
    /// itself: one idea, one pick, wherever it is pressed.
    @Test func moreIdeasOffersAChipAsItself() {
        let groups = FirstRunIdeas.ideaGroups()
        #expect(Set(groups.flatMap { $0.ideas.compactMap { Areas.presetIdOfIdea($0.id) } }).count == 145)
        for idea in FirstRunIdeas.ideas {
            let found = groups.flatMap { $0.ideas.filter { Areas.presetIdOfIdea($0.id) == idea.presetId } }
            #expect(!found.isEmpty && found.allSatisfy { $0 == idea }, "\(idea.id)")
        }
    }

    @Test func theAreasItMakes() {
        func made(_ ids: String...) -> [String] {
            Areas.firstRunAreas(ids).map { "\($0.name): \($0.presetIds.joined(separator: " ")) | \($0.ideaIds.joined(separator: " "))" }
        }
        #expect(made().isEmpty && made("preset:fit-ride").isEmpty && made("preset:fit-ride", "preset:fit-ride").isEmpty)
        // Two of a template's own: an area in its order. Water is no Training preset.
        #expect(Areas.firstRunAreas(["preset:fit-swim", "idea:water", "preset:fit-ride"]) == [
            FirstRunArea(templateId: "athlete", name: "Training", presetIds: ["fit-ride", "fit-swim"],
                         ideaIds: ["preset:fit-ride", "preset:fit-swim"]),
        ])
        // A kept shared preset joins Training, which lists it, and not Family,
        // which doesn't; the Running chip is among the ideas behind them.
        let kept = ["idea:steps", "preset:parent-read", "preset:fit-swim", "preset:parent-dinner", "preset:fit-ride",
                    "idea:running", "custom:knitting"]
        #expect(Areas.firstRunAreas(kept) == [
            FirstRunArea(templateId: "athlete", name: "Training", presetIds: ["fit-run", "gen-steps", "fit-ride", "fit-swim"],
                         ideaIds: ["idea:running", "idea:steps", "preset:fit-ride", "preset:fit-swim"]),
            FirstRunArea(templateId: "parent", name: "Family", presetIds: ["parent-read", "parent-dinner"],
                         ideaIds: ["preset:parent-read", "preset:parent-dinner"]),
        ])
        // Two chips of one group make its area.
        #expect(made("idea:running", "idea:strength") == ["Training: fit-run athlete-strength | idea:running idea:strength"])
        // A shared preset never counts toward two.
        #expect(made("preset:health-energy", "idea:sleep", "idea:water").isEmpty)
        #expect(made("idea:coffee", "preset:wine-journal") == ["Tasting: coffee-cups wine-journal | idea:coffee preset:wine-journal"])
        #expect(made("preset:reader-daily", "preset:reader-pages", "idea:mood")
            == ["Reading: reader-daily reader-pages | preset:reader-daily preset:reader-pages"])
        #expect(made("preset:mind-gratitude", "preset:mind-dreams", "idea:mood")
            == ["Mind: gen-mood mind-gratitude mind-dreams | idea:mood preset:mind-gratitude preset:mind-dreams"])
        // A preset two groups list counts in each.
        #expect(made("preset:money-nospend", "preset:less-sweets", "preset:money-savings") == [
            "Money: money-nospend money-savings | preset:money-nospend preset:money-savings",
            "Cutting back: less-sweets money-nospend | preset:less-sweets preset:money-nospend",
        ])
        // The first idea for a preset stands for it.
        #expect(made("preset:gen-sleep", "idea:sleep", "preset:health-energy", "preset:health-weight")
            == ["Health: gen-sleep health-weight health-energy | preset:gen-sleep preset:health-weight preset:health-energy"])
        // What only New tracker or the Running template offers belongs to no group.
        #expect(made("preset:workout-run", "preset:athlete-rhr", "idea:sleep", "preset:athlete-race").isEmpty)
        #expect(made("preset:athlete-run", "preset:athlete-rhr").isEmpty)
    }

    @Test func whatMakesNone() {
        let essentials = OnboardingPresets.essentials.presetIds.compactMap { preset in
            FirstRunIdeas.ideas.first { Areas.presetIdOfIdea($0.id) == preset }?.id
        }
        #expect(essentials.count == 5 && Areas.firstRunAreas(essentials).isEmpty)
        // Whatever is kept, never the two from no persona.
        let all = Areas.firstRunAreas(OnboardingPresets.order.map { "preset:\($0)" })
        #expect(all.map(\.templateId) == OnboardingPresets.personas.map(\.id))
    }

    private func area(_ name: String, _ ideaIds: [String]) -> FirstRunArea {
        FirstRunArea(templateId: name.lowercased(), name: name, presetIds: ideaIds, ideaIds: ideaIds)
    }

    @Test func itsOneLine() {
        let training = area("Training", ["a", "b"]), reading = area("Reading", ["c", "d"])
        let one = "They go in one area: Training.", two = "Two of them go in one area: Training."
        #expect(Areas.firstRunAreasLine([]) == "" && Areas.firstRunAreasLine([], keptCount: 3) == "")
        #expect(Areas.firstRunAreasLine([training, reading]) == "They go in two areas: Training and Reading.")
        #expect(Areas.firstRunAreasLine([training, reading], kept: ["a", "b", "c", "d"]) == "They go in two areas: Training and Reading.")
        #expect(Areas.firstRunAreasLine([training]) == one)
        #expect(Areas.firstRunAreasLine([training], kept: ["a", "b", "x", "y"]) == two)
        #expect(Areas.firstRunAreasLine([training], keptCount: 5) == two)
        #expect(Areas.firstRunAreasLine([training], kept: ["a", "b", "z"]) == two)
        #expect(Areas.firstRunAreasLine([area("Training", ["a", "s"]), area("Family", ["b", "c", "s"])], keptCount: 4)
            == "They go in two areas: Training and Family.")
        #expect(Areas.firstRunAreasLine([training, area("Family", ["c"]), area("Study", ["d"])])
            == "They go in three areas: Training, Family and Study.")
        #expect(Areas.firstRunAreasLine([area(" Training ", ["a", "b"]), area("  ", ["c"])]) == one)
        #expect(Areas.firstRunAreasLine([training], keptCount: 2) == one && Areas.firstRunAreasLine([training], keptCount: 1) == one)
        #expect(Areas.firstRunAreasLine([training], kept: ["a", "a", "b"]) == one)
        #expect(Areas.firstRunAreasLine([area("Training", [])], keptCount: 3) == one)
    }

    @Test func itsLineCounted() {
        let twelve = (0 ..< 12).map { area("A\($0)", ["i\($0)"]) }
        #expect(Areas.firstRunAreasLine(twelve, keptCount: 13)
            == "12 of them go in 12 areas: A0, A1, A2, A3, A4, A5, A6, A7, A8, A9, A10 and A11.")
        #expect(Areas.firstRunAreasLine([area("T", (0 ..< 11).map(String.init))], keptCount: 12) == "11 of them go in one area: T.")
        #expect(Areas.firstRunAreasLine([area("T", (0 ..< 10).map(String.init))], keptCount: 12) == "Ten of them go in one area: T.")
    }
}
