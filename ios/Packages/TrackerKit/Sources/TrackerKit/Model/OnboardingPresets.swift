// The ideas catalogue (docs/ios/port/05-utils-trackers.md §2.33, §2.34, §3.3;
// `src/constants/onboardingPresets.js`; D-58): 159 ready trackers, the 23
// groups first run and New area offer them by, and the starter five. Read from
// `Resources/onboarding-presets.json`, which
// `ios/Tools/export-trackerkit-data.mjs` writes from the web's module with
// each preset's id and label colour already in.
//
// A preset's figures are REAL numbers in its own unit (a goal's "500 km a
// year", "7 to 9 hrs"), never stored integers; `Drafts.draftFromPreset` scales
// them (`Drafts.presetGoal`). The web's `buildPresetFields` is not ported:
// `Drafts.presetFields` is the one builder.

import Foundation

/// One ready tracker.
public struct OnboardingPreset: Sendable, Hashable, Identifiable {
    /// The catalogue's id (`gen-water`); `""` for a tracker first run words
    /// itself, which has none.
    public let id: String
    public let substrate: Substrate
    /// Every key as the web writes it (`name`, `icon`, `color`,
    /// `inputMethod`, `unit`, `goal`, `fields`, …).
    public let raw: JSONObject

    /// nil where `raw` names no substrate the app knows.
    public init?(raw: JSONObject) {
        guard let substrate = raw["substrate"].flatMap(Substrate.init(json:)) else { return nil }
        self.id = raw["id"]?.stringValue ?? ""
        self.substrate = substrate
        self.raw = raw
    }

    public var name: String { raw["name"]?.stringValue ?? "" }
    /// An emoji: what its glyph is picked from, never drawn.
    public var icon: String? { raw["icon"]?.stringValue }
    /// A label id.
    public var color: String { raw["color"]?.stringValue ?? "" }
    public var inputMethod: InputMethod? { raw["inputMethod"]?.stringValue.flatMap(InputMethod.init(rawValue:)) }
    /// The line under its name where presets are offered.
    public var blurb: String? { raw["blurb"]?.stringValue }
    /// The check-in it joins when both are on: the morning's for what is read
    /// on waking (sleep, a weight), else the evening's.
    public var slot: IdeaSlot { Units.isString(raw["slot"], "morning") ? .morning : .evening }
}

/// A group of the catalogue (Fitness, Health and body, …) and its presets, in
/// the order offered. The type keeps the web's name for it.
public struct Persona: Sendable, Hashable, Identifiable {
    public let id: String
    public let label: String
    public let emoji: String
    public let blurb: String
    /// How many of `presetIds`, from the first, its area template ticks to
    /// begin with (D-58); nil for all of them.
    public let starter: Int?
    public let presetIds: [String]

    public init(id: String, label: String, emoji: String, blurb: String, starter: Int? = nil, presetIds: [String]) {
        self.id = id
        self.label = label
        self.emoji = emoji
        self.blurb = blurb
        self.starter = starter
        self.presetIds = presetIds
    }
}

public enum OnboardingPresets {
    /// `PERSONAS`: the 23 groups, in order.
    public static let personas: [Persona] = data.personas
    /// `ESSENTIALS`: the simple starter set. Not one of `personas`.
    public static let essentials: Persona = data.essentials
    /// `PRESETS`, by id.
    public static let all: [String: OnboardingPreset] = data.presets
    /// The catalogue's order: `PRESETS`' 159 ids.
    public static let order: [String] = data.order
    /// `SEARCH_PRESETS`: the 152 a typed idea searches, in the catalogue's
    /// order. The workout templates and Bike maintenance are found through A
    /// workout and the area templates instead.
    public static let searchPresets: [OnboardingPreset] = data.searchOrder.compactMap { data.presets[$0] }

    /// `getPreset(id)`.
    public static func preset(_ id: String) -> OnboardingPreset? { all[id] }

    /// `getPersona(id)`; `essentials` isn't one.
    public static func persona(_ id: String) -> Persona? { personas.first { $0.id == id } }

    // MARK: Measuring presets

    /// `presetPickedUnit(spec, system)`: the unit a measuring preset (or one
    /// of its columns) is typed in on a system: the unit it names, or its
    /// counterpart on imperial. nil when it measures nothing.
    public static func pickedUnit(_ spec: JSONObject?, system: UnitSystem) -> String? {
        guard let spec, let dimension = MeasureDimension.named(spec["dimension"]?.stringValue) else { return nil }
        let metric = ownUnit(spec, dimension)
        guard system == .imperial else { return metric.rawValue }
        return (dimension.counterpart(metric) ?? dimension.unit(.imperial)).rawValue
    }

    /// `presetBaseStored(real, spec)`: a measuring preset's real figure as
    /// the integer its record stores, in the dimension's base unit. `spec`
    /// must measure; one that doesn't gives 0 (the JS throws).
    public static func baseStored(_ real: Double, spec: JSONObject) -> Int {
        guard let dimension = MeasureDimension.named(spec["dimension"]?.stringValue) else { return 0 }
        return Int(exactly: jsRound(ownUnit(spec, dimension).toBase(real) * Scale.pow10[dimension.scale])) ?? 0
    }

    /// The unit the spec names, else its dimension's metric one.
    private static func ownUnit(_ spec: JSONObject, _ dimension: MeasureDimension) -> MeasureUnit {
        guard let unit = MeasureUnit.named(spec["unit"]?.stringValue), dimension.units.contains(unit) else {
            return dimension.unit(.metric)
        }
        return unit
    }

    // MARK: The resource

    private struct Catalogue: Sendable {
        var personas: [Persona]
        var essentials: Persona
        var presets: [String: OnboardingPreset]
        var order: [String]
        var searchOrder: [String]
    }

    private static let data: Catalogue = {
        let json = TrackerKitResources.json(named: "onboarding-presets")
        func strings(_ v: JSONValue?) -> [String] { (v?.arrayValue ?? []).compactMap(\.stringValue) }
        func persona(_ o: JSONObject) -> Persona {
            Persona(id: o["id"]?.stringValue ?? "", label: o["label"]?.stringValue ?? "", emoji: o["emoji"]?.stringValue ?? "",
                    blurb: o["blurb"]?.stringValue ?? "", starter: o["starter"]?.intValue, presetIds: strings(o["presetIds"]))
        }
        return Catalogue(
            personas: (json["personas"]?.arrayValue ?? []).compactMap(\.objectValue).map(persona),
            essentials: persona(json["essentials"]?.objectValue ?? [:]),
            presets: (json["presets"]?.objectValue ?? [:]).compactMapValues { $0.objectValue.flatMap(OnboardingPreset.init(raw:)) },
            order: strings(json["order"]), searchOrder: strings(json["searchOrder"]))
    }()
}
