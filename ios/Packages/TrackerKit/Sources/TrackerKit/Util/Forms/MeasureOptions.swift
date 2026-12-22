// What a figure can measure, as its two selects offer it
// (docs/ios/port/12-screens-trackers.md §10.5, §13.1;
// `src/screens/tracker/settings/FieldsEditor.jsx#MEASURE_OPTIONS`): an
// amount's or a form column's Measures and its Unit, and a duration column's
// Unit. Start something together offers the same ones.

import Foundation

/// One option of a select. `value` is `""` for the one that means nothing picked.
public struct SelectOption: Sendable, Hashable, Identifiable {
    public var value: String
    public var label: String
    /// Shown, and never offered.
    public var disabled: Bool
    public var id: String { value }

    public init(_ value: String, _ label: String, disabled: Bool = false) {
        self.value = value
        self.label = label
        self.disabled = disabled
    }
}

public enum MeasureOptions {
    /// `MEASURE_OPTIONS`: "Something else" (a unit typed freely), then every
    /// dimension.
    public static let all = [SelectOption("", "Something else")] + MeasureDimension.pickerOrder.map { SelectOption($0.rawValue, $0.label) }

    /// `MEASURE_FIXED_NOTE`: beside the label while a measure is chosen and open.
    public static let fixedNote = "fixed once you log"

    /// `measureOfferWords`: "Measure as distance", for a typed unit the app
    /// knows (a mass reads "weight"). Never taken by itself.
    public static func offerWords(_ dimension: MeasureDimension) -> String {
        "Measure as \(GoalText.jsLowerCase(dimension.label))"
    }

    /// `unitOptions`: a dimension's units, each its own word.
    public static func units(_ dimension: String?) -> [SelectOption] {
        Units.unitsForDimension(dimension).map { SelectOption($0.rawValue, $0.rawValue) }
    }

    /// `DURATION_UNITS`: a form's duration column's.
    public static let durationUnits = ["min", "h", "s"].map { SelectOption($0, $0) }
    /// What a new duration column counts until its owner picks another.
    public static let defaultDurationUnit = "min"

    /// The units offered, and the one a column holds when it isn't one of them
    /// (a record made elsewhere: "mins", or none at all), first.
    public static func durationUnits(holding unit: String) -> [SelectOption] {
        durationUnits.contains { JSText.utf8Equal($0.value, unit) } ? durationUnits
            : [SelectOption(unit, unit.isEmpty ? "None" : unit)] + durationUnits
    }
}
