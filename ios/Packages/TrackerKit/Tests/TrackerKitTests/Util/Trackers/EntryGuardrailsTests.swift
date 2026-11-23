import Foundation
import Testing
import TrackerKit

/// `EntryGuardrails` against utils/guardrails.js: 05 §5.17's vectors, then
/// every row of `js-leaves-entries.json`.
@Suite struct EntryGuardrailsTests {
    static let enUS = JSCoreFixture.enUS

    static func config(_ json: JSONValue?) -> EntryConfig? {
        json.flatMap { EntryConfig(json: $0) }
    }

    // MARK: 05 §5.17

    @Test func boundsCompareScaledIntegers() {
        let bounds = EntryConfig(raw: ["min": 400, "max": 1200])
        #expect(EntryGuardrails.check(bounds, finalScaled: 1300, scale: 1, unit: "kg", locale: Self.enUS)
            == GuardrailResult(ok: false, message: "Over the daily cap of 120 kg"))
        #expect(EntryGuardrails.check(bounds, finalScaled: 350, scale: 1, unit: "kg", locale: Self.enUS)
            == GuardrailResult(ok: false, message: "Below the minimum of 40 kg"))
        // At the cap is inside it.
        #expect(EntryGuardrails.check(EntryConfig(raw: ["max": 30]), finalScaled: 30, locale: Self.enUS) == GuardrailResult(ok: true))
        // No unit, no trailing space; the figure is grouped.
        #expect(EntryGuardrails.check(EntryConfig(raw: ["max": 12345]), finalScaled: 20000, scale: 1, locale: Self.enUS)
            == GuardrailResult(ok: false, message: "Over the daily cap of 1,234.5"))
        #expect(EntryGuardrails.check(nil, finalScaled: 5, locale: Self.enUS) == GuardrailResult(ok: true))
        #expect(EntryGuardrails.check(bounds, finalScaled: nil, locale: Self.enUS).ok)
        #expect(GuardrailResult.passed == GuardrailResult(ok: true, message: nil))
    }

    @Test func hasGuardrail() {
        #expect(EntryGuardrails.has(EntryConfig(raw: ["min": 0])))
        #expect(!EntryGuardrails.has(EntryConfig(raw: ["step": 1])))
        #expect(!EntryGuardrails.has(nil))
    }

    @Test func theFigureFollowsTheLocale() {
        // `formatNum` is `toLocaleString(undefined, ...)`: the device's grouping and decimal mark.
        let message = EntryGuardrails.check(EntryConfig(raw: ["max": 12345]), finalScaled: 20000, scale: 1, locale: Locale(identifier: "de_DE")).message
        #expect(message == "Over the daily cap of 1.234,5")
    }

    // MARK: The fixture, row by row

    @Test func everyRow() throws {
        let fixture: JSEntriesFixture = try JSLeavesFixture.load("js-leaves-entries")
        var mismatches = Mismatches()
        for (index, row) in fixture.guardrails.enumerated() {
            let entry = Self.config(row.entry)
            let got = EntryGuardrails.check(entry, finalScaled: row.final, scale: row.scale ?? 0, unit: row.unit ?? "", locale: Self.enUS)
            let what = "row \(index): \(row.entry.map { "\($0)" } ?? "nil"), \(row.final.map { "\($0)" } ?? "nil"), scale \(row.scale ?? 0), unit \"\(row.unit ?? "")\""
            mismatches.check(got.ok, row.ok, "checkGuardrail ok, \(what)")
            mismatches.checkText(got.message, row.message, "checkGuardrail message, \(what)")
            mismatches.check(EntryGuardrails.has(entry), row.has, "hasGuardrail, \(what)")
        }
        mismatches.report("checkGuardrail, hasGuardrail")
    }
}
