import Foundation

// utils/guardrails.js (05 §2.20): the bounds a number tracker's `entry`
// config puts on a day's final value. A hard stop for a slipped finger,
// and for a tracker whose day is a running total, a daily cap. The store
// applies it in `logNumber` and `editDay`, so every way of logging is held
// to it.
//
// Named `EntryGuardrails`, not `Guardrails`: FoundationModels has a
// `Guardrails` the app target uses unqualified (00 C-58).

/// `checkGuardrail`'s answer: `ok`, or not with the words that say which
/// bound was passed.
public struct GuardrailResult: Sendable, Hashable {
    public var ok: Bool
    /// nil when `ok`.
    public var message: String?

    public init(ok: Bool, message: String? = nil) {
        self.ok = ok
        self.message = message
    }

    public static let passed = GuardrailResult(ok: true)
}

public enum EntryGuardrails {
    /// checkGuardrail: a day's final value against the tracker's `entry`
    /// bounds. Both are scaled integers, compared as they are stored; the
    /// words show the real figure, grouped, with the unit when there is one:
    /// "Over the daily cap of 120 kg", "Below the minimum of 1,234.5".
    ///
    /// No config or no value passes. `min` is checked before `max`. A bound
    /// that is not a number is read as JS `<` reads it (`"400"` is 400;
    /// text that is no number bounds nothing).
    public static func check(_ entry: EntryConfig?, finalScaled: Int?, scale: Int = 0, unit: String = "", locale: Locale)
        -> GuardrailResult {
        guard let entry, let finalScaled else { return .passed }
        let final = Double(finalScaled)
        let suffix = unit.isEmpty ? "" : " " + unit
        if let min = bound(entry, "min"), final < min {
            return GuardrailResult(ok: false, message: "Below the minimum of " + real(min, scale, locale) + suffix)
        }
        if let max = bound(entry, "max"), final > max {
            return GuardrailResult(ok: false, message: "Over the daily cap of " + real(max, scale, locale) + suffix)
        }
        return .passed
    }

    /// hasGuardrail: does the config set a bound at all? True for `min: 0`.
    public static func has(_ entry: EntryConfig?) -> Bool {
        guard let entry else { return false }
        return present(entry, "min") || present(entry, "max")
    }

    // MARK: Private

    /// `entry[key] != null`.
    private static func present(_ entry: EntryConfig, _ key: String) -> Bool {
        guard let value = entry.raw[key] else { return false }
        return !value.isNull
    }

    /// The bound as the number JS compares with, or nil when there is none.
    /// NaN (text that is no number) compares false both ways.
    private static func bound(_ entry: EntryConfig, _ key: String) -> Double? {
        present(entry, key) ? jsNumber(entry.raw[key]) : nil
    }

    /// `formatNum(fromStored(bound, scale))`.
    private static func real(_ bound: Double, _ scale: Int, _ locale: Locale) -> String {
        JSFormat.formatNum(fromStored(bound, scale: scale), locale: locale)
    }
}
