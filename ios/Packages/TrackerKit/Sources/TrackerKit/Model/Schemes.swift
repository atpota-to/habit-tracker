// `src/constants/schemes.js` (docs/ios/port/04-utils-core.md §1.13, §2.14.7,
// §3.7): the twelve colour-scheme ids, kept because they are in the
// `preferences` lexicon (01's `PaletteScheme`, the same ids in the same
// order). The app has only System, Light and Dark: nothing reads or sets
// `preferences.scheme`, the referral ladder leaves the scheme rung out (D-23),
// and `isSchemeUnlocked` has no caller. The labels are history, kept so a
// stored preference reads back with the name it was chosen by; `unlockLevel`
// is the level a scheme was once a reward at (04's `Leveling` still reads it:
// `schemesUnlockedBetween`, `nextSchemeUnlock`). Never delete an id.

import Foundation

/// One of `COLOR_SCHEMES`: its id, its label and, for the four that were
/// leveling rewards, the level it once unlocked at.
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
    /// `COLOR_SCHEMES`, in order.
    public static let all: [ColorSchemeDef] = [
        ColorSchemeDef(id: .sky, label: "Sky"),
        ColorSchemeDef(id: .indigo, label: "Starlight"),
        ColorSchemeDef(id: .violet, label: "Twilight"),
        ColorSchemeDef(id: .ocean, label: "Moontide"),
        ColorSchemeDef(id: .emerald, label: "Verdant"),
        ColorSchemeDef(id: .rose, label: "Afterglow"),
        ColorSchemeDef(id: .amber, label: "Ember"),
        ColorSchemeDef(id: .slate, label: "Mist"),
        // The four that were leveling rewards.
        ColorSchemeDef(id: .sunset, label: "Horizon", unlockLevel: 3),
        ColorSchemeDef(id: .nebula, label: "Nebula", unlockLevel: 6),
        ColorSchemeDef(id: .aurora, label: "Aurora", unlockLevel: 10),
        ColorSchemeDef(id: .gold, label: "Solstice", unlockLevel: 16),
    ]

    /// `DEFAULT_SCHEME`.
    public static let defaultScheme: PaletteScheme = .sky

    /// `SCHEME_IDS`: every id, in `all`'s order (= `PaletteScheme.allCases`).
    public static var ids: [PaletteScheme] { all.map(\.id) }

    /// `UNLOCKABLE_SCHEMES`: the ones with an `unlockLevel`, in unlock order.
    public static var unlockable: [ColorSchemeDef] { all.filter { $0.unlockLevel != nil } }

    /// `isSchemeUnlocked(scheme, level = 1, referralPremium = false)`: false for
    /// an id that isn't one of the twelve (compared code unit by code unit, as
    /// JS `===`); true for a free scheme, a level at or past its
    /// `unlockLevel`, or `referralPremium`.
    public static func isUnlocked(_ id: String, level: Int = 1, referralPremium: Bool = false) -> Bool {
        guard let scheme = all.first(where: { JSText.utf8Equal($0.id.rawValue, id) }) else { return false }
        guard let unlockLevel = scheme.unlockLevel else { return true }
        return level >= unlockLevel || referralPremium
    }
}
