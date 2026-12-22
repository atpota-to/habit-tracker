// The preset catalogue: `src/constants/onboardingPresets.js`
// (docs/ios/port/05-utils-trackers.md §2.33, with check-tracker-models.mjs'
// and Node's vectors for the two measuring helpers).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct OnboardingPresetsTests {
    static let workouts = ["workout-run", "workout-ride", "workout-swim", "workout-walk", "workout-hike", "workout-row"]

    @Test func theCatalogue() {
        #expect(OnboardingPresets.order.count == 77)
        #expect(OnboardingPresets.all.count == 77)
        #expect(OnboardingPresets.order.allSatisfy { OnboardingPresets.all[$0]?.id == $0 })
        #expect(Array(OnboardingPresets.order.suffix(7)) == Self.workouts + ["cycling-maintenance"])
        #expect(Array(OnboardingPresets.order.prefix(5)) == ["gen-water", "gen-sleep", "gen-mood", "gen-meditate", "gen-steps"])
        #expect(OnboardingPresets.preset("nope") == nil)
    }

    @Test func aPreset() throws {
        let water = try #require(OnboardingPresets.preset("gen-water"))
        #expect(water.substrate == .number)
        #expect(water.inputMethod == .counter)
        #expect(water.name == "Water" && water.icon == "💧" && water.color == "plum")
        #expect(water.blurb == "Tap a glass each time; aim for 8 a day")
        #expect(water.raw["goal"] == ["type": "streak", "frequency": "daily", "timesPerPeriod": 8])
        // A form names no input method: its substrate's default applies.
        #expect(OnboardingPresets.preset("athlete-strength")?.inputMethod == nil)
    }

    /// The colours cycle within a persona, the first persona naming a preset
    /// wins, and one no persona names has none.
    @Test func theColours() {
        for persona in OnboardingPresets.personas.prefix(1) {
            #expect(persona.presetIds.prefix(6).map { OnboardingPresets.preset($0)?.color }
                == ["brick", "slate", "mustard", "moss", "plum", "kraft"])
        }
        #expect(OnboardingPresets.order.filter { OnboardingPresets.preset($0)?.color == "" } == ["engineer-focus", "musician-minutes"])
        #expect(OnboardingPresets.preset("cycling-maintenance")?.color == "kraft")
    }

    @Test func thePersonas() {
        #expect(OnboardingPresets.personas.map(\.id) == [
            "athlete", "writer", "artist", "engineer", "parent", "student", "gardener", "farmer", "cook", "musician",
            "reader", "cinephile", "musiclover", "taster", "gamer",
        ])
        #expect(OnboardingPresets.persona("cook")?.label == "Cook / homesteader")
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
        #expect(ids.count == 70)
        #expect(ids == OnboardingPresets.order.filter { !$0.hasPrefix("workout-") && $0 != "cycling-maintenance" })
    }

    // MARK: Measuring presets

    @Test(arguments: [("farmer-harvest", "kg", "lb"), ("farmer-rain", "mm", "in"), ("gardener-harvest", "kg", "lb"),
                      ("athlete-run", "km", "mi"), ("athlete-strength", nil, nil), ("gen-sleep", nil, nil)] as [(String, String?, String?)])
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
