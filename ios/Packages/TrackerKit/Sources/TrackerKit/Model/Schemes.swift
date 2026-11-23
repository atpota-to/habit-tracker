// constants/schemes.js (04 §2.14.7): the twelve colour-scheme ids, kept
// because they are in the `preferences` lexicon. The app has only System,
// Light and Dark, so a scheme changes nothing: nothing reads or sets
// `preferences.scheme`, and no screen shows one (D-12, D-23).

/// One of `COLOR_SCHEMES`. `label` names a colour scheme of an earlier
/// design, kept so a stored preference reads back with the name it was
/// chosen by. `unlockLevel` is the level a scheme was once a reward at;
/// `LevelCurve` still reads it, and nothing shows it.
public struct ColorSchemeDef: Sendable, Hashable {
    public let id: PaletteScheme
    public let label: String
    public let unlockLevel: Int?

    public init(id: PaletteScheme, label: String, unlockLevel: Int? = nil) {
        self.id = id
        self.label = label
        self.unlockLevel = unlockLevel
    }
}

public enum ColorSchemes {
    /// `COLOR_SCHEMES`, in the JS's order: the eight free ones, then the
    /// four that were leveling rewards.
    public static let all: [ColorSchemeDef] = [
        ColorSchemeDef(id: .sky, label: "Sky"),
        ColorSchemeDef(id: .indigo, label: "Starlight"),
        ColorSchemeDef(id: .violet, label: "Twilight"),
        ColorSchemeDef(id: .ocean, label: "Moontide"),
        ColorSchemeDef(id: .emerald, label: "Verdant"),
        ColorSchemeDef(id: .rose, label: "Afterglow"),
        ColorSchemeDef(id: .amber, label: "Ember"),
        ColorSchemeDef(id: .slate, label: "Mist"),
        ColorSchemeDef(id: .sunset, label: "Horizon", unlockLevel: 3),
        ColorSchemeDef(id: .nebula, label: "Nebula", unlockLevel: 6),
        ColorSchemeDef(id: .aurora, label: "Aurora", unlockLevel: 10),
        ColorSchemeDef(id: .gold, label: "Solstice", unlockLevel: 16),
    ]

    /// `DEFAULT_SCHEME`.
    public static let defaultScheme: PaletteScheme = .sky

    /// `SCHEME_IDS`.
    public static var ids: [PaletteScheme] {
        all.map(\.id)
    }

    /// `UNLOCKABLE_SCHEMES`: the ones with an unlock level, in table order
    /// (which is unlock order).
    public static var unlockable: [ColorSchemeDef] {
        all.filter { ($0.unlockLevel ?? 0) != 0 }
    }

    /// `isSchemeUnlocked`: false for an id that names no scheme; else true
    /// when the scheme is free, `level` has reached its unlock level, or
    /// `referralPremium` is set. It has no caller now that no screen offers
    /// a scheme.
    public static func isUnlocked(_ id: String, level: Int = 1, referralPremium: Bool = false) -> Bool {
        guard let scheme = all.first(where: { JSText.utf8Equal($0.id.rawValue, id) }) else { return false }
        let unlockLevel = scheme.unlockLevel ?? 0
        return unlockLevel == 0 || level >= unlockLevel || referralPremium
    }
}
