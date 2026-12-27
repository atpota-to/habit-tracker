// A number tracker's bounds (docs/ios/port/05-utils-trackers.md §2.20;
// `src/utils/guardrails.js`; vectors §2.20 and §5.17): the `entry` config's
// optional min and max on a day's final figure. A hard stop, asked by the
// store before every number write, that catches a mistyped figure and, where
// a day's figure is a running total, caps the day.
//
// Not named `Guardrails`: FoundationModels has a type of that name.

import Foundation

/// `checkGuardrail`'s answer.
public enum GuardrailResult: Sendable, Hashable {
    case ok
    /// Why it can't be saved, in words.
    case refused(String)

    public var isOK: Bool { self == .ok }
    /// The words of a refusal.
    public var message: String? {
        if case .refused(let words) = self { return words }
        return nil
    }
}

public enum EntryGuardrails {
    /// `checkGuardrail(entry, finalScaled, scale, unit, tracker)`: the
    /// figures compare as stored, in the tracker's scale and base unit; only
    /// the message converts. `tracker` lets a measured one say its bound in
    /// the reader's unit ("Over the daily cap of 31.07 mi"); without it the
    /// bound prints at `scale` with `unit`.
    public static func check(_ entry: EntryConfig?, finalScaled: Double?, scale: Int? = 0, unit: String? = "",
                             tracker: TrackerRef? = nil, viewer: UnitsViewer, locale: Locale) -> GuardrailResult {
        guard let entry, let finalScaled else { return .ok }
        func bound(_ stored: Double) -> String {
            if let measured = Figures.measuredFigureStored(tracker.map(FigureHolder.init), stored, FigureOpts(trim: true), viewer: viewer) {
                return measured
            }
            let figure = JSFormat.formatNum(fromStored(stored, scale: scale), locale: locale)
            return unit.flatMap { $0.isEmpty ? nil : "\(figure) \($0)" } ?? figure
        }
        if let min = entry.raw["min"]?.doubleValue, finalScaled < min {
            return .refused("Below the minimum of \(bound(min))")
        }
        if let max = entry.raw["max"]?.doubleValue, finalScaled > max {
            return .refused("Over the daily cap of \(bound(max))")
        }
        return .ok
    }

    /// The same for a stored integer.
    public static func check(_ entry: EntryConfig?, finalScaled: Int, scale: Int? = 0, unit: String? = "",
                             tracker: TrackerRef? = nil, viewer: UnitsViewer, locale: Locale) -> GuardrailResult {
        check(entry, finalScaled: Double(finalScaled), scale: scale, unit: unit, tracker: tracker, viewer: viewer, locale: locale)
    }

    /// `hasGuardrail(entry)`: whether it bounds anything.
    public static func has(_ entry: EntryConfig?) -> Bool {
        entry?.raw["min"]?.doubleValue != nil || entry?.raw["max"]?.doubleValue != nil
    }
}
