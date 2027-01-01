// Preset shapes: `src/utils/presetShape.js`
// (docs/ios/port/05-utils-trackers.md §5.13.5; every preset's own shape is
// F-presets' `shape`, the bracketed first word of §2.33.4).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct PresetShapeTests {
    static func preset(_ substrate: String, _ input: String? = nil) -> OnboardingPreset? {
        var raw: JSONObject = ["substrate": .string(substrate)]
        if let input { raw["inputMethod"] = .string(input) }
        return OnboardingPreset(raw: raw)
    }

    @Test(arguments: [
        ("number", "toggle", .yesno), ("number", "counter", .ticks), ("number", "rating", .steps), ("number", "value", .bars),
        ("number", nil, .bars), ("time", "clock", .clips), ("list", "choice", .choice), ("list", "note", .notes),
        ("list", "composer", .notes), ("dataset", "form", .rows), ("game", nil, .game), ("project", nil, .project),
    ] as [(String, String?, PresetShape)])
    func eachKind(_ substrate: String, _ input: String?, _ shape: PresetShape) {
        #expect(PresetShapes.shape(of: Self.preset(substrate, input)) == shape)
    }

    @Test func nothingIsBars() {
        #expect(PresetShapes.shape(of: nil) == .bars)
        // How it is logged counts without a substrate.
        #expect(PresetShapes.shape(substrate: nil, inputMethod: .toggle) == .yesno)
    }

    @Test func everyPreset() throws {
        let json = try TrackerJSON.decode(Fixtures.data("preset-fields-london-2026-10-18T2020.json"))
        let presets = try #require(json.objectValue?["presets"]?.objectValue)
        #expect(presets.count == 159)
        for (id, row) in presets {
            let shape = try #require(row.objectValue?["shape"]?.stringValue)
            #expect(PresetShapes.shape(of: OnboardingPresets.preset(id)).rawValue == shape, "\(id)")
        }
    }

    @Test func aPersonasShape() {
        let made = ["a": Self.preset("number", "toggle"), "b": Self.preset("time"), "c": Self.preset("number", "toggle")]
        func shape(_ ids: [String]) -> PresetShape {
            PresetShapes.personaShape(Persona(id: "p", label: "P", emoji: "", blurb: "", presetIds: ids)) { made[$0] ?? nil }
        }
        #expect(shape([]) == .bars)
        #expect(PresetShapes.personaShape(nil) == .bars)
        #expect(shape(["a", "b"]) == .clips)
        #expect(shape(["a", "c"]) == .yesno)
        #expect(shape(["a", "gone"]) == .bars)
    }

    /// Node over the catalogue.
    @Test func thePersonasShapes() {
        #expect(OnboardingPresets.personas.map { PresetShapes.personaShape($0).rawValue } == [
            "rows", "bars", "steps", "bars", "bars", "bars", "bars", "clips", "clips", "clips", "clips", "bars", "choice", "bars", "notes",
            "bars", "bars", "ticks", "rows", "rows", "game", "bars", "ticks",
        ])
    }
}
