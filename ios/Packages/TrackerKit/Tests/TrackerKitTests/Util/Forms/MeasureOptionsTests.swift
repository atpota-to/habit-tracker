// The Measures and Unit selects: `FieldsEditor.jsx#MEASURE_OPTIONS`,
// `measureOfferWords` and the duration column's units
// (docs/ios/port/12-screens-trackers.md §10.5, §13.1).

import Testing
@testable import TrackerKit

@Suite struct MeasureOptionsTests {
    /// 07's order and labels, "Something else" first.
    @Test func measures() {
        #expect(MeasureOptions.all.map(\.label) == ["Something else", "Distance", "Weight", "Volume", "Length", "Elevation", "Temperature", "Speed"])
        #expect(MeasureOptions.all.map(\.value) == ["", "distance", "mass", "volume", "length", "elevation", "temperature", "speed"])
        #expect(MeasureOptions.fixedNote == "fixed once you log")
    }

    @Test func offers() {
        #expect(MeasureOptions.offerWords(.distance) == "Measure as distance")
        #expect(MeasureOptions.offerWords(.mass) == "Measure as weight")
    }

    @Test func units() {
        #expect(MeasureOptions.units("distance").map(\.value) == Units.unitsForDimension("distance").map(\.rawValue))
        #expect(MeasureOptions.units("mass").map(\.label).contains("lb"))
        #expect(MeasureOptions.units("steps").isEmpty && MeasureOptions.units(nil).isEmpty)
    }

    /// A column made elsewhere keeps the unit it holds, first.
    @Test func durationUnits() {
        #expect(MeasureOptions.durationUnits(holding: "h").map(\.value) == ["min", "h", "s"])
        #expect(MeasureOptions.durationUnits(holding: "mins").map(\.label) == ["mins", "min", "h", "s"])
        #expect(MeasureOptions.durationUnits(holding: "").first == SelectOption("", "None"))
        #expect(MeasureOptions.defaultDurationUnit == "min")
    }
}
