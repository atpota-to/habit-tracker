// The ideas catalogue: `src/constants/onboardingPresets.js`
// (docs/ios/port/05-utils-trackers.md §2.33, §2.34, with
// check-tracker-models.mjs', check-presets.mjs' and Node's vectors for the two
// measuring helpers). What it builds is held to the web in
// `IdeasCatalogueTests` and `TrackerDraftTests`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct OnboardingPresetsTests {
    static let workouts = ["workout-run", "workout-ride", "workout-swim", "workout-walk", "workout-hike", "workout-row"]

    @Test func theCatalogue() {
        #expect(OnboardingPresets.order.count == 159)
        #expect(OnboardingPresets.all.count == 159)
        #expect(OnboardingPresets.order.allSatisfy { OnboardingPresets.all[$0]?.id == $0 })
        #expect(Array(OnboardingPresets.order.suffix(7)) == Self.workouts + ["cycling-maintenance"])
        #expect(Array(OnboardingPresets.order.prefix(5)) == ["gen-water", "gen-sleep", "gen-mood", "gen-meditate", "gen-steps"])
        #expect(OnboardingPresets.preset("nope") == nil)
    }

    @Test func aPreset() throws {
        let water = try #require(OnboardingPresets.preset("gen-water"))
        #expect(water.substrate == .number)
        #expect(water.inputMethod == .counter)
        #expect(water.name == "Water" && water.icon == "💧" && water.color == "slate")
        #expect(water.blurb == "Tap a glass each time, eight a day")
        #expect(water.raw["goal"] == ["type": "streak", "frequency": "daily", "timesPerPeriod": 8])
        // A form names no input method: its substrate's default applies.
        #expect(OnboardingPresets.preset("athlete-strength")?.inputMethod == nil)
        // What is read on waking joins the morning's check-in.
        #expect(OnboardingPresets.preset("gen-sleep")?.slot == .morning && water.slot == .evening)
    }

    /// The colours cycle within a group, the first group naming a preset
    /// wins, and one no group names takes its place in the catalogue.
    @Test func theColours() {
        let six = ["brick", "slate", "mustard", "moss", "plum", "kraft"]
        for group in OnboardingPresets.personas.prefix(1) {
            #expect(group.presetIds.prefix(7).map { OnboardingPresets.preset($0)?.color } == six + ["brick"])
        }
        #expect(OnboardingPresets.order.allSatisfy { six.contains(OnboardingPresets.preset($0)?.color ?? "") })
        #expect(OnboardingPresets.preset("cycling-maintenance")?.color == "kraft")
        // In no group: by where it stands among the 159.
        #expect(OnboardingPresets.preset("athlete-run")?.color == "mustard" && OnboardingPresets.preset("engineer-focus")?.color == "mustard")
    }

    @Test func theGroups() {
        #expect(OnboardingPresets.personas.map(\.id) == [
            "athlete", "health", "mind", "reader", "cinephile", "musiclover", "writer", "artist", "musician", "student", "engineer",
            "money", "home", "parent", "gardener", "farmer", "cook", "taster", "outdoors", "pets", "gamer", "online", "less",
        ])
        #expect(OnboardingPresets.persona("cook") == Persona(
            id: "cook", label: "Kitchen", emoji: "🍳", blurb: "Home cooking and the food bill", starter: 3,
            presetIds: ["cook-home", "cook-recipes", "cook-veg", "cook-prep", "cook-bakes", "cook-grocery", "cook-preserve"]))
        // Ten ideas at most, which is every tracker an account may have
        // without supporting the app (D-43), and a few ticked to begin with.
        for group in OnboardingPresets.personas {
            #expect((4 ... 10).contains(group.presetIds.count) && (2 ... 4).contains(group.starter ?? 0), "\(group.id)")
            #expect(Set(group.presetIds).count == group.presetIds.count && !group.label.isEmpty && !group.emoji.isEmpty, "\(group.id)")
        }
        #expect(OnboardingPresets.persona("essentials") == nil)
        #expect(OnboardingPresets.persona("nobody") == nil)
        #expect(OnboardingPresets.essentials == Persona(
            id: "essentials", label: "Essentials", emoji: "✨", blurb: "A simple starter set",
            presetIds: ["gen-water", "gen-sleep", "gen-mood", "gen-meditate", "gen-steps"]))
        for persona in OnboardingPresets.personas + [OnboardingPresets.essentials] {
            #expect(persona.presetIds.allSatisfy { OnboardingPresets.preset($0) != nil }, "\(persona.id)")
        }
    }

    @Test func whatATypedIdeaSearches() {
        let ids = OnboardingPresets.searchPresets.map(\.id)
        #expect(ids.count == 152)
        #expect(ids == OnboardingPresets.order.filter { !$0.hasPrefix("workout-") && $0 != "cycling-maintenance" })
    }

    // MARK: Measuring presets

    @Test(arguments: [("farmer-harvest", "kg", "lb"), ("farmer-rain", "mm", "in"), ("gardener-harvest", "kg", "lb"),
                      ("athlete-run", "km", "mi"), ("health-weight", "kg", "lb"), ("athlete-strength", nil, nil), ("gen-sleep", nil, nil),
                      ("fit-run", nil, nil), ("money-savings", nil, nil)] as [(String, String?, String?)])
    func theUnitAPresetIsTypedIn(_ id: String, _ metric: String?, _ imperial: String?) throws {
        let raw = try #require(OnboardingPresets.preset(id)).raw
        #expect(OnboardingPresets.pickedUnit(raw, system: .metric) == metric)
        #expect(OnboardingPresets.pickedUnit(raw, system: .imperial) == imperial)
    }

    @Test func theUnitOfASpec() {
        #expect(OnboardingPresets.pickedUnit(nil, system: .metric) == nil)
        #expect(OnboardingPresets.pickedUnit(nil, system: .imperial) == nil)
        let furlongs: JSONObject = ["dimension": "distance", "unit": "furlong"]
        #expect(OnboardingPresets.pickedUnit(furlongs, system: .metric) == "km")
        #expect(OnboardingPresets.pickedUnit(furlongs, system: .imperial) == "mi")
        #expect(OnboardingPresets.pickedUnit(["dimension": "age", "unit": "km"], system: .metric) == nil)
    }

    @Test func aRealFigureInItsBase() throws {
        let run = try #require(OnboardingPresets.preset("athlete-run")).raw
        let harvest = try #require(OnboardingPresets.preset("farmer-harvest")).raw
        #expect(OnboardingPresets.baseStored(100, spec: run) == 100_000_000)
        #expect(OnboardingPresets.baseStored(500, spec: harvest) == 5_000_000)
        #expect(OnboardingPresets.baseStored(1, spec: ["dimension": "distance", "unit": "furlong"]) == 1_000_000)
    }

    // MARK: The workout templates

    /// The columns and the metrics in the resource are 09's own, less a
    /// measured column's unit and scale, which are the owner's (C-183).
    @Test func theWorkoutTemplatesAgreeWithTheModel() throws {
        #expect(Workout.sportIds.map { "workout-\($0)" } == Self.workouts)
        for id in Workout.sportIds {
            let preset = try #require(OnboardingPresets.preset("workout-\(id)"))
            let sport = try #require(Workout.getSport(id))
            #expect(preset.substrate == .dataset)
            #expect(preset.raw["entryMode"] == "workout" && preset.raw["sport"]?.stringValue == "\(id)")
            #expect(preset.name == sport.name)
            // A template has no goal; the ideas of the same sport do (fit-run).
            #expect(preset.raw["goal"] == nil)
            let columns = Workout.workoutColumns(sport).map { column -> JSONValue in
                var raw = column
                if raw["dimension"] != nil {
                    raw["unit"] = nil
                    raw["scale"] = nil
                }
                return .object(raw)
            }
            #expect(preset.raw["fields"]?.arrayValue == columns, "\(id)")
            #expect(preset.raw["metrics"]?.arrayValue == Workout.defaultMetrics(sport).map(JSONValue.object), "\(id)")
        }
    }

    @Test(arguments: [
        ("workout-run", "🏃", "brick", "Distance, time and pace for every run"),
        ("workout-ride", "🚴", "mustard", "Bike rides with distance, time and speed"),
        ("workout-swim", "🏊", "slate", "Laps and lengths with distance, time and pace"),
        ("workout-walk", "🚶", "moss", "Distance and time for every walk"),
        ("workout-hike", "🥾", "kraft", "Trails with distance, time and climbing"),
        ("workout-row", "🚣", "plum", "Erg or boat with distance, time and split"),
    ])
    func howAWorkoutLooks(_ id: String, _ icon: String, _ color: String, _ blurb: String) throws {
        let preset = try #require(OnboardingPresets.preset(id))
        #expect(preset.icon == icon && preset.color == color && preset.blurb == blurb)
    }
}
