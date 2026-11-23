// utils/presetShape.js (05 §2.9): the kind of mark a preset, or a persona's
// suggestions, would draw, as one word. The marks themselves are the app's.

/// The mark a preset draws: bars for an amount, ticks for a count, a yes or
/// no, steps for a rating, clips for time, notes or a choice for a list,
/// rows for a dataset, a game or a project.
public enum PresetShape: String, Sendable, CaseIterable {
    case bars, ticks, yesno, steps, clips, notes, choice, rows, game, project
}

public enum PresetShapes {
    /// shapeOf: the shape of a preset, read off its substrate and its input
    /// method. No preset is `bars`.
    public static func shape(of preset: OnboardingPreset?) -> PresetShape {
        guard let preset else { return .bars }
        return shape(substrate: preset.raw["substrate"], inputMethod: preset.raw["inputMethod"])
    }

    /// The rule of shapeOf over the two values it reads: the substrate
    /// first, then the input method, whatever the substrate is (an input
    /// method of `toggle` alone is a yes or no).
    public static func shape(substrate: String?, inputMethod: String?) -> PresetShape {
        shape(substrate: substrate.map(JSONValue.string), inputMethod: inputMethod.map(JSONValue.string))
    }

    /// personaShape: the one shape that tells a persona apart: the first of
    /// its suggestions that is not a plain yes or no (nearly every persona
    /// opens with one), else its first, else bars. `lookup` finds a preset
    /// by its id; an id it does not know draws bars.
    public static func personaShape(_ persona: Persona?, lookup: (String) -> OnboardingPreset? = { OnboardingPresets.preset($0) }) -> PresetShape {
        let shapes = (persona?.presetIds ?? []).map { shape(of: lookup($0)) }
        return shapes.first { $0 != .yesno } ?? shapes.first ?? .bars
    }

    /// The JS compares each value with `===`: a value that is no string
    /// names nothing.
    private static func shape(substrate: JSONValue?, inputMethod: JSONValue?) -> PresetShape {
        switch substrate {
        case .string("time")?: return .clips
        case .string("dataset")?: return .rows
        case .string("game")?: return .game
        case .string("project")?: return .project
        case .string("list")?: return inputMethod == .string("choice") ? .choice : .notes
        default: break
        }
        switch inputMethod {
        case .string("toggle")?: return .yesno
        case .string("counter")?: return .ticks
        case .string("rating")?: return .steps
        default: return .bars
        }
    }
}
