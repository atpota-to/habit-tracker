import Foundation
import Testing
@testable import TrackerKit

/// `PresetShapes` against utils/presetShape.js: 05 §5.13.5's vectors
/// (check-social-models' "shapes"), the shape of every preset (05 §2.33.4),
/// then `js-catalogues-presets.json`.
@Suite struct PresetShapeTests {
    // MARK: 05 §3.4

    @Test func theTenShapes() {
        #expect(PresetShape.allCases.map(\.rawValue) == ["bars", "ticks", "yesno", "steps", "clips", "notes", "choice", "rows", "game", "project"])
    }

    // MARK: 05 §5.13.5

    @Test func shapeOf() throws {
        #expect(PresetShapes.shape(of: nil) == .bars)
        #expect(PresetShapes.shape(of: OnboardingPreset(raw: ["substrate": "number", "inputMethod": "toggle"])) == .yesno)
        #expect(PresetShapes.shape(of: OnboardingPreset(raw: ["substrate": "list", "inputMethod": "choice"])) == .choice)
        // 05 §2.9 and §3.4: the substrate first, then the input method.
        #expect(PresetShapes.shape(substrate: "time", inputMethod: nil) == .clips)
        #expect(PresetShapes.shape(substrate: "dataset", inputMethod: nil) == .rows)
        #expect(PresetShapes.shape(substrate: "game", inputMethod: nil) == .game)
        #expect(PresetShapes.shape(substrate: "project", inputMethod: nil) == .project)
        #expect(PresetShapes.shape(substrate: "list", inputMethod: "note") == .notes)
        #expect(PresetShapes.shape(substrate: "list", inputMethod: nil) == .notes)
        #expect(PresetShapes.shape(substrate: "number", inputMethod: "counter") == .ticks)
        #expect(PresetShapes.shape(substrate: "number", inputMethod: "rating") == .steps)
        #expect(PresetShapes.shape(substrate: "number", inputMethod: "value") == .bars)
        #expect(PresetShapes.shape(substrate: "number", inputMethod: nil) == .bars)
        // The input method is read whatever the substrate: a toggle alone is a yes or no,
        // and a time tracker that says toggle is still clips.
        #expect(PresetShapes.shape(substrate: nil, inputMethod: "toggle") == .yesno)
        #expect(PresetShapes.shape(substrate: "mystery", inputMethod: "rating") == .steps)
        #expect(PresetShapes.shape(substrate: "time", inputMethod: "toggle") == .clips)
        #expect(PresetShapes.shape(substrate: nil, inputMethod: nil) == .bars)
    }

    @Test func personaShape() throws {
        // An empty persona.
        #expect(PresetShapes.personaShape(Persona(id: "p", label: "", emoji: "", blurb: "", presetIds: [])) == .bars)
        #expect(PresetShapes.personaShape(nil) == .bars)
        // The first shape that isn't yes/no.
        let toggle = try #require(OnboardingPreset(raw: ["substrate": "number", "inputMethod": "toggle"]))
        let time = try #require(OnboardingPreset(raw: ["substrate": "time"]))
        let two = Persona(id: "p", label: "", emoji: "", blurb: "", presetIds: ["a", "b"])
        #expect(PresetShapes.personaShape(two, lookup: { $0 == "a" ? toggle : time }) == .clips)
        // All yes/no reads yes/no.
        let one = Persona(id: "p", label: "", emoji: "", blurb: "", presetIds: ["a"])
        #expect(PresetShapes.personaShape(one, lookup: { _ in toggle }) == .yesno)
        // An id that is no preset draws bars, which is not a yes or no.
        #expect(PresetShapes.personaShape(two, lookup: { $0 == "a" ? toggle : nil }) == .bars)
        // The catalogue is the usual lookup.
        #expect(PresetShapes.personaShape(OnboardingPresets.persona("athlete")) == .clips)
        #expect(PresetShapes.personaShape(OnboardingPresets.persona("writer")) == .notes)
        #expect(PresetShapes.personaShape(OnboardingPresets.persona("gamer")) == .rows)
        #expect(PresetShapes.personaShape(OnboardingPresets.essentials) == .ticks)
    }

    /// "The shape of every preset is the bracketed first word in section
    /// 2.33.4", which is also `preset-fields.json`'s `shape`.
    @Test func theShapeOfEveryPreset() throws {
        #expect(SpecPresetTable.rows.map(\.id) == OnboardingPresets.order)
        for row in SpecPresetTable.rows {
            #expect(PresetShapes.shape(of: OnboardingPresets.preset(row.id)).rawValue == row.shape, "\(row.id)")
        }
        let fixture = try JSPresetFieldsFixture.load()
        #expect(fixture.presets.map(\.id) == OnboardingPresets.order)
        for row in fixture.presets {
            #expect(PresetShapes.shape(of: OnboardingPresets.preset(row.id)).rawValue == row.shape, "\(row.id)")
        }
        // Every shape but `choice` is some preset's: the catalogue has no list of choices.
        #expect(Set(SpecPresetTable.rows.map(\.shape)) == ["bars", "ticks", "yesno", "steps", "clips", "notes", "rows", "game", "project"])
    }

    // MARK: The fixture

    @Test func shapesAsTheJSAnswers() throws {
        let fixture: JSPresetsFixture = try JSCataloguesFixture.load("js-catalogues-presets")
        var rows = Mismatches()
        for row in fixture.shapes {
            if row.none == true {
                rows.check(PresetShapes.shape(of: nil).rawValue, row.r, "shapeOf(null)")
                continue
            }
            rows.check(PresetShapes.shape(substrate: row.substrate, inputMethod: row.inputMethod).rawValue, row.r,
                       "shapeOf({ substrate: \(row.substrate ?? "-"), inputMethod: \(row.inputMethod ?? "-") })")
            // The same through a preset, where the substrate is one a preset can have.
            var raw: JSONObject = [:]
            if let substrate = row.substrate { raw["substrate"] = .string(substrate) }
            if let inputMethod = row.inputMethod { raw["inputMethod"] = .string(inputMethod) }
            if let preset = OnboardingPreset(raw: raw) {
                rows.check(PresetShapes.shape(of: preset).rawValue, row.r, "shapeOf(\(JSONValue.object(raw)))")
            }
        }
        for row in fixture.catalogueShapes {
            rows.check(PresetShapes.shape(of: OnboardingPresets.preset(row.id)).rawValue, row.r, "shapeOf(PRESETS[\(row.id)])")
        }
        for row in fixture.personaShapes {
            let persona = row.id == "essentials" ? OnboardingPresets.essentials : try #require(OnboardingPresets.persona(row.id), "\(row.id)")
            rows.check(PresetShapes.personaShape(persona).rawValue, row.r, "personaShape(\(row.id))")
        }
        for row in fixture.drawnShapes {
            let persona = row.none == true ? nil : Persona(id: "drawn", label: "", emoji: "", blurb: "", presetIds: row.presetIds ?? [])
            rows.check(PresetShapes.personaShape(persona).rawValue, row.r, "personaShape(\(row.presetIds ?? []))")
        }
        #expect(fixture.catalogueShapes.count == 70)
        #expect(fixture.personaShapes.count == 16)
        rows.report("presetShape.js")
    }
}
