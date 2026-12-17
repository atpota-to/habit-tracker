// ColorSchemes: `src/constants/schemes.js` (docs/ios/port/04-utils-core.md
// §1.13, §2.14.7, §3.7, vectors §5.13). The ids are 01's `PaletteScheme`.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SchemesTests {
    @Test func isUnlockedRows() {
        #expect(ColorSchemes.isUnlocked("sky"))
        #expect(!ColorSchemes.isUnlocked("sunset", level: 2))
        #expect(ColorSchemes.isUnlocked("sunset", level: 3))
        #expect(ColorSchemes.isUnlocked("gold", level: 1, referralPremium: true))
        #expect(!ColorSchemes.isUnlocked("nope", level: 99))
        // An unknown id stays locked whatever the premium; ids match exactly.
        #expect(!ColorSchemes.isUnlocked("nope", level: 99, referralPremium: true))
        #expect(!ColorSchemes.isUnlocked("Sky"))
        #expect(!ColorSchemes.isUnlocked(" sky"))
        #expect(!ColorSchemes.isUnlocked(""))
        #expect(!ColorSchemes.isUnlocked("gold", level: 15))
        #expect(ColorSchemes.isUnlocked("gold", level: 16))
        #expect(ColorSchemes.isUnlocked("slate", level: 0))
    }

    @Test func theTable() {
        #expect(ColorSchemes.all.count == 12)
        #expect(ColorSchemes.ids == PaletteScheme.allCases)
        #expect(ColorSchemes.ids.map(\.rawValue) == [
            "sky", "indigo", "violet", "ocean", "emerald", "rose", "amber", "slate", "sunset", "nebula", "aurora", "gold",
        ])
        #expect(ColorSchemes.all.map(\.label) == [
            "Sky", "Starlight", "Twilight", "Moontide", "Verdant", "Afterglow", "Ember", "Mist", "Horizon", "Nebula",
            "Aurora", "Solstice",
        ])
        #expect(ColorSchemes.defaultScheme == .sky)
        #expect(ColorSchemes.unlockable.map(\.id) == [.sunset, .nebula, .aurora, .gold])
        #expect(ColorSchemes.unlockable.map(\.unlockLevel) == [3, 6, 10, 16])
        #expect(ColorSchemes.all.prefix(8).allSatisfy { $0.unlockLevel == nil })
    }
}
