import Foundation
import Testing
import TrackerKit

/// constants/schemes.js (04 §2.14.7): the table, the `isSchemeUnlocked` row
/// of 04 §5.13, then `js-small-schemes.json`, which holds the JS module
/// whole.
@Suite struct SchemesTests {
    // MARK: 04 §2.14.7

    @Test func theTableIsTheTwelve() {
        let rows: [(PaletteScheme, String, Int?)] = [
            (.sky, "Sky", nil), (.indigo, "Starlight", nil), (.violet, "Twilight", nil), (.ocean, "Moontide", nil),
            (.emerald, "Verdant", nil), (.rose, "Afterglow", nil), (.amber, "Ember", nil), (.slate, "Mist", nil),
            (.sunset, "Horizon", 3), (.nebula, "Nebula", 6), (.aurora, "Aurora", 10), (.gold, "Solstice", 16),
        ]
        #expect(ColorSchemes.all.count == 12)
        for (scheme, (id, label, unlockLevel)) in zip(ColorSchemes.all, rows) {
            #expect(scheme == ColorSchemeDef(id: id, label: label, unlockLevel: unlockLevel))
        }
        #expect(ColorSchemes.defaultScheme == .sky)
        // The ids are the lexicon's, in the lexicon's order (01 `PaletteScheme`).
        #expect(ColorSchemes.ids == PaletteScheme.allCases)
        #expect(ColorSchemes.unlockable.map(\.id) == [.sunset, .nebula, .aurora, .gold])
        #expect(ColorSchemes.unlockable.map(\.unlockLevel) == [3, 6, 10, 16])
    }

    // MARK: 04 §5.13

    @Test func isSchemeUnlockedVectors() {
        #expect(ColorSchemes.isUnlocked("sky"))
        #expect(!ColorSchemes.isUnlocked("sunset", level: 2))
        #expect(ColorSchemes.isUnlocked("sunset", level: 3))
        #expect(ColorSchemes.isUnlocked("gold", level: 1, referralPremium: true))
        #expect(!ColorSchemes.isUnlocked("nope", level: 99))
        // An id that names no scheme stays locked whatever else is true.
        #expect(!ColorSchemes.isUnlocked("nope", level: 99, referralPremium: true))
        #expect(!ColorSchemes.isUnlocked("Sky"))
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var schemes: [Scheme]
        var defaultScheme: String
        var ids: [String]
        var unlockable: [String]
        var unlocked: [Unlocked]
        struct Scheme: Decodable { var id: String; var label: String; var unlockLevel: Int? }
        /// A row that leaves `level` or `premium` out leaves it to its default.
        struct Unlocked: Decodable { var id: String; var level: Int?; var premium: Bool?; var r: Bool }
    }

    @Test func theModuleMatchesJS() throws {
        let fixture: Fixture = try JSSmallFixture.load("js-small-schemes")
        #expect(fixture.schemes.map(\.id) == ColorSchemes.all.map(\.id.rawValue))
        #expect(fixture.schemes.map(\.label) == ColorSchemes.all.map(\.label))
        #expect(fixture.schemes.map(\.unlockLevel) == ColorSchemes.all.map(\.unlockLevel))
        #expect(fixture.defaultScheme == ColorSchemes.defaultScheme.rawValue)
        #expect(fixture.ids == ColorSchemes.ids.map(\.rawValue))
        #expect(fixture.unlockable == ColorSchemes.unlockable.map(\.id.rawValue))

        var rows = Mismatches()
        for row in fixture.unlocked {
            let got: Bool
            switch (row.level, row.premium) {
            case let (level?, premium?): got = ColorSchemes.isUnlocked(row.id, level: level, referralPremium: premium)
            case let (level?, nil): got = ColorSchemes.isUnlocked(row.id, level: level)
            case (nil, _): got = ColorSchemes.isUnlocked(row.id)
            }
            rows.check(got, row.r, "isSchemeUnlocked(\(row.id), \(row.level.map(String.init) ?? "-"), \(row.premium.map(String.init) ?? "-"))")
        }
        #expect(fixture.unlocked.count >= 300)
        rows.report("ColorSchemes.isUnlocked")
    }
}
