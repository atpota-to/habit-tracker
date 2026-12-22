// The kind of mark a preset, or a persona's suggestions, would draw
// (docs/ios/port/05-utils-trackers.md §2.9; `src/utils/presetShape.js`;
// vectors §5.13.5 and the first word of each row in §2.33.4).

import Foundation

public enum PresetShape: String, Sendable, CaseIterable {
    /// An amount (and nothing at all).
    case bars
    /// A count.
    case ticks
    /// A yes or no.
    case yesno
    /// A rating.
    case steps
    /// Time.
    case clips
    /// A journal, and one of fixed choices.
    case notes, choice
    /// A form.
    case rows
    case game, project
}

public enum PresetShapes {
    /// `shapeOf(preset)`.
    public static func shape(of preset: OnboardingPreset?) -> PresetShape {
        guard let preset else { return .bars }
        return shape(substrate: preset.substrate, inputMethod: preset.inputMethod)
    }

    /// The same, for a tracker or a draft: its substrate first, then how it
    /// is logged, whatever the substrate (a bare `toggle` is a yes or no).
    public static func shape(substrate: Substrate?, inputMethod: InputMethod?) -> PresetShape {
        switch substrate {
        case .time: return .clips
        case .dataset: return .rows
        case .game: return .game
        case .project: return .project
        case .list: return inputMethod == .choice ? .choice : .notes
        case .number, nil: break
        }
        switch inputMethod {
        case .toggle: return .yesno
        case .counter: return .ticks
        case .rating: return .steps
        default: return .bars
        }
    }

    /// `personaShape(persona, lookup)`: the first of its suggestions that
    /// isn't a plain yes or no (nearly every persona opens with one), else
    /// the first, else bars. An id `lookup` doesn't know reads as bars.
    public static func personaShape(_ persona: Persona?,
                                    lookup: (String) -> OnboardingPreset? = OnboardingPresets.preset) -> PresetShape {
        let shapes = (persona?.presetIds ?? []).map { shape(of: lookup($0)) }
        return shapes.first { $0 != .yesno } ?? shapes.first ?? .bars
    }
}
