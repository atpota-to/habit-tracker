// An area from a template and first run's areas: `src/utils/areas.js`
// (docs/ios/port/08-utils-privacy-areas.md §2.4.9, §2.4.10, §3.5, vectors
// §5.4.12) and `scripts/check-areas.mjs`'s groups on them, computed by Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AreasTemplateTests {
    typealias X = AreasFixture
    private static let cal = StoreVectors.london

    /// The farm's Water by another case, its harvest as a journal, its chores
    /// archived and its rain in the private space.
    private static let mine = [
        X.tracker(.number, "3kw", "water"),
        X.tracker(.list, "3kh", "Harvest 500 kg"),
        X.tracker(.number, "3kc", "Morning livestock check", ["archivedAt": "2026-10-01T00:00:00Z"]),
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

    @Test func aTrackerYouHaveJoins() {
        let draft = Areas.templateDraft(id: "farmer", trackers: Self.mine)
        #expect(rows(draft) == [
            "farmer-chores, Morning livestock check, number, nil, true, nil",
            "farmer-harvest, Harvest 500 kg, number, nil, true, nil",
            "farmer-rain, Rainfall, number, nil, true, nil",
            "farmer-planting, Spring planting, project, nil, true, nil",
            "gen-water, Water, number, 3kw, true, You have water: it joins the area.",
        ])
        #expect(Areas.templateDraft(AreaTemplates.template("farmer"), trackers: Self.mine) == draft)
        #expect(draft.map(\.id) == draft.map(\.presetId))
    }

    @Test func aChecklistsRows() {
        #expect(Areas.templateDraft(id: nil).isEmpty && Areas.templateDraft(id: "nope").isEmpty && Areas.templateDraft(nil).isEmpty)
        let odd = Areas.templateDraft(template(["gen-water", "gen-water", "nope", "gen-sleep"]))
        #expect(odd.map(\.presetId) == ["gen-water", "gen-sleep"])
        #expect(rows(Areas.templateDraft(id: "reader")) == [
            "reader-daily, Read 20 minutes, number, nil, true, nil", "reader-shelf, Bookshelf, dataset, nil, true, nil",
            "reader-progress, Reading progress, dataset, nil, true, nil",
            "reader-books, Read 24 books in a year, number, nil, true, nil",
            "reader-timer, Reading time, time, nil, true, nil", "reader-pages, Pages per day, number, nil, true, nil",
        ])
    }

    @Test func theTrackerYouHave() {
        func found(_ name: String?, _ substrate: Substrate? = .number, _ trackers: [TrackerRef] = Self.mine) -> String? {
            Areas.existingForPreset(name: name, substrate: substrate, trackers: trackers)?.rkey
        }
        #expect(found("  WATER ") == "3kw")
        #expect(found("Water", .time) == nil && found(nil) == nil && found("  ") == nil && found("Water", nil) == nil)
        // Only the archived one, and only the one in a space.
        #expect(found("Morning   livestock\tcheck") == nil && found("Rainfall") == nil)
        #expect(found("Morning  livestock   check", .number, [X.tracker(.number, "3kz", " morning livestock\tCHECK ")]) == "3kz")
        #expect(found("Water", .number, [X.tracker(.number, "a", "Water"), X.tracker(.number, "b", "water")]) == "a")
        #expect(Areas.existingForPreset(OnboardingPresets.preset("gen-water"), trackers: Self.mine)?.rkey == "3kw")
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

    private var farm: [AreaTemplateRow] {
        Areas.templateDraft(id: "farmer", trackers: Self.mine).map { row in
            var out = row
            if row.presetId == "farmer-planting" { out.checked = false }
            return out
        }
    }

    @Test func theTrackersToMake() {
        let items = seeds(farm)
        #expect(items.map(\.id) == ["farmer-chores", "farmer-harvest", "farmer-rain"])
        #expect(items.allSatisfy { $0.substrate == .number })
        for system in UnitSystem.allCases {
            for item in seeds(farm, system) {
                let preset = OnboardingPresets.preset(item.id)
                #expect(item.fields == Drafts.presetFields(preset, now: X.now, system: system, cal: Self.cal))
            }
        }
        let rain: JSONObject = [
            "name": "Rainfall", "icon": "🌧️", "color": "mustard", "inputMethod": "value", "dimension": "length", "unit": "m", "scale": 4,
        ]
        #expect(items[2].fields == rain.merging(["unitOverride": "mm"]) { $1 })
        #expect(seeds(farm, .imperial)[2].fields == rain)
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
        // Its heart rate is off your profile until Public is picked (D-34).
        for item in items {
            let built = Drafts.presetFields(OnboardingPresets.preset(item.id), now: X.now, system: .metric, cal: Self.cal) ?? [:]
            #expect(item.fields == HealthData.withHeartVisibility(built, nil) && (item.fields == built) == (item.id != "workout-ride"))
        }
    }

    /// check-areas.mjs' vectors: what has to be picked first, and where the
    /// answers go (D-34).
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

    /// The template's order, your water in gen-water's place.
    @Test func theMadeAreasOrder() {
        let created = Dictionary(uniqueKeysWithValues: seeds(farm).map { ($0.id, X.pub($0.substrate.collection, "3k\($0.id)")) })
        #expect(Areas.templateFolderMembers(farm, created: created) == [
            X.pub(.number, "3kfarmer-chores"), X.pub(.number, "3kfarmer-harvest"), X.pub(.number, "3kfarmer-rain"), X.pub(.number, "3kw"),
        ])
        #expect(Areas.templateFolderMembers(farm) == [X.pub(.number, "3kw")])
        #expect(Areas.templateFolderMembers([]).isEmpty)
    }

    // MARK: First run

    @Test func whatTheChipsStandFor() {
        let chips = [
            "idea:water": "gen-water", "idea:sleep": "gen-sleep", "idea:mood": "gen-mood", "idea:meditation": "gen-meditate",
            "idea:steps": "gen-steps", "idea:coffee": "coffee-cups",
        ]
        for idea in FirstRunIdeas.ideas { #expect(Areas.presetIdOfIdea(idea.id) == chips[idea.id], "\(idea.id)") }
        #expect(FirstRunIdeas.ideas.count { chips[$0.id] != nil } == chips.count)
        #expect(Areas.presetIdOfIdea("preset:athlete-run") == "athlete-run" && Areas.presetIdOfIdea("preset:workout-run") == "workout-run")
        for id in ["preset:nope", "preset:", "custom:knitting", "", nil, "gen-water", "constructor", "toString"] {
            #expect(Areas.presetIdOfIdea(id) == nil, "\(String(describing: id))")
        }
        #expect(Areas.presetIdOfIdea(FirstRunIdeas.customIdea("Knitting")?.id) == nil)
    }

    /// More ideas never offers what a chip stands for.
    @Test func moreIdeasLeavesThemOut() {
        let more = Set(FirstRunIdeas.ideaGroups().flatMap { $0.ideas.compactMap { Areas.presetIdOfIdea($0.id) } })
        #expect(more.count > 50)
        for idea in FirstRunIdeas.ideas { if let preset = Areas.presetIdOfIdea(idea.id) { #expect(!more.contains(preset), "\(preset)") } }
    }

    @Test func theAreasItMakes() {
        func made(_ ids: String...) -> [String] {
            Areas.firstRunAreas(ids).map { "\($0.name): \($0.presetIds.joined(separator: " ")) | \($0.ideaIds.joined(separator: " "))" }
        }
        #expect(made().isEmpty && made("preset:athlete-run").isEmpty && made("preset:athlete-run", "preset:athlete-run").isEmpty)
        #expect(Areas.firstRunAreas(["preset:athlete-run", "idea:water", "preset:athlete-rhr"]) == [
            FirstRunArea(templateId: "athlete", name: "Training", presetIds: ["athlete-run", "athlete-rhr"],
                         ideaIds: ["preset:athlete-run", "preset:athlete-rhr"]),
        ])
        let kept = ["idea:sleep", "preset:parent-read", "preset:athlete-rhr", "preset:parent-dinner", "preset:athlete-run",
                    "idea:running", "custom:knitting"]
        #expect(Areas.firstRunAreas(kept) == [
            FirstRunArea(templateId: "athlete", name: "Training", presetIds: ["athlete-run", "athlete-rhr", "gen-sleep"],
                         ideaIds: ["preset:athlete-run", "preset:athlete-rhr", "idea:sleep"]),
            FirstRunArea(templateId: "parent", name: "Family", presetIds: ["parent-read", "parent-dinner", "gen-sleep"],
                         ideaIds: ["preset:parent-read", "preset:parent-dinner", "idea:sleep"]),
        ])
        #expect(made("preset:student-study", "idea:sleep", "idea:water").isEmpty)
        #expect(made("idea:coffee", "preset:wine-journal") == ["Tasting: wine-journal coffee-cups | preset:wine-journal idea:coffee"])
        #expect(made("preset:reader-daily", "preset:reader-pages", "idea:mood")
            == ["Reading: reader-daily reader-pages | preset:reader-daily preset:reader-pages"])
        #expect(made("preset:artist-sketch", "preset:artist-hours", "idea:mood")
            == ["Art: artist-sketch artist-hours gen-mood | preset:artist-sketch preset:artist-hours idea:mood"])
        // The first idea for a preset stands for it.
        #expect(made("preset:gen-sleep", "idea:sleep", "preset:athlete-run", "preset:athlete-rhr")
            == ["Training: athlete-run athlete-rhr gen-sleep | preset:athlete-run preset:athlete-rhr preset:gen-sleep"])
        #expect(made("preset:workout-run", "preset:athlete-rhr", "idea:sleep", "preset:athlete-race")
            == ["Training: athlete-rhr gen-sleep athlete-race | preset:athlete-rhr idea:sleep preset:athlete-race"])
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
