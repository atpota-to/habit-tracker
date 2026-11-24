import Foundation
import Testing
import TrackerKit

/// Reads the `js-readings-*.json` fixtures: inputs and what the web's own
/// `readings.js` answered for them, written by
/// `ios/Tools/trackerkit-data/readings.mjs` (Fixtures/README.md). Not a
/// suite; `ReadingsTests` runs every row.
enum JSReadingsFixture {
    typealias F = JSAnalyticsFixture

    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let enUS = Locale(identifier: "en_US")

    /// The fixture `name`, as one JSON value.
    ///
    /// When the environment names a folder in `TRACKERKIT_READINGS_FIXTURES`
    /// and that folder holds the file, it is read from there: a larger run
    /// of the same exporter, kept outside the repository (the README says
    /// how one is made).
    static func load(_ name: String) throws -> JSONObject {
        var url = try #require(
            Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
            "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        if let folder = larger {
            let other = URL(fileURLWithPath: folder).appendingPathComponent("\(name).json")
            if FileManager.default.fileExists(atPath: other.path) { url = other }
        }
        return try F.object(try TrackerJSON.decode(Data(contentsOf: url)))
    }

    private static var larger: String? {
        guard let folder = ProcessInfo.processInfo.environment["TRACKERKIT_READINGS_FIXTURES"], !folder.isEmpty else { return nil }
        return folder
    }

    /// Says how many rows a suite compared, when the fixtures are a larger
    /// run: the count is what such a run is for.
    static func note(_ what: String, _ rows: Mismatches) {
        guard larger != nil else { return }
        print("larger run: \(what): \(rows.checked) comparisons")
    }

    /// Whether the fixtures are the committed ones, whose row counts a
    /// suite pins.
    static var committed: Bool { larger == nil }

    // MARK: - Answers as the fixtures spell them

    /// `quickInputFor`'s answer as the Swift gives it: the JS hands on an
    /// input that is none of the four (`clock`, `5`, `["toggle"]`, which the
    /// fixtures spell as its JSON), which `QuickInput` reads as `.value`
    /// (Readings.swift's header).
    static func quick(_ js: String?) -> String? {
        guard let js else { return nil }
        return QuickInput(rawValue: js)?.rawValue ?? QuickInput.value.rawValue
    }

    /// A picker's bounds as one line, each figure by its bits.
    static func bounds(_ b: PickerBounds?) -> String {
        guard let b else { return "null" }
        return [b.input.rawValue, F.text(b.value), "\(b.logged)", F.text(b.min), F.text(b.max), F.text(b.step), F.text(b.target), "\(b.scale)"]
            .joined(separator: " ")
    }

    /// The fixture's `[input, value, logged, min, max, step, target, scale]` the same way.
    static func bounds(_ js: JSONValue?) throws -> String {
        guard let list = js?.arrayValue else { return "null" }
        return [quick(list[0].stringValue) ?? "?", F.text(try F.num(list[1])), "\(try F.bool(list[2]))", F.text(try F.num(list[3])),
                F.text(try F.num(list[4])), F.text(try F.num(list[5])), F.text(try F.num(list[6])), "\(try F.int(list[7]))"]
            .joined(separator: " ")
    }

    /// A head figure as the fixtures spell it: `[fig, sub]`, or `null`.
    static func solo(_ s: SoloFigure?) -> JSONValue {
        s.map { .array([.string($0.fig), .string($0.sub)]) } ?? .null
    }

    /// A week's figures as `[kept, short, days, total, best, mean, unit]`.
    static func figures(_ f: WeekNumberFigures) -> JSONValue {
        func optional(_ s: String?) -> JSONValue { s.map(JSONValue.string) ?? .null }
        return .array([f.kept.map(JSONValue.int) ?? .null, f.short.map(JSONValue.int) ?? .null, .int(f.days), .string(f.total),
                       optional(f.best), optional(f.mean), .string(f.unit)])
    }

    /// A write as one line: the value by its bits and the op.
    static func write(_ w: NumberWrite) -> String {
        "\(F.text(w.value)) \(w.op.rawValue)"
    }

    static func write(_ js: [JSONValue]) throws -> String {
        "\(F.text(try F.num(js[0]))) \(try F.string(js[1]))"
    }

    /// A feed row as `FeedItem(row:)` reads it.
    static func item(_ value: JSONValue?) throws -> FeedItem {
        try #require(FeedItem(row: try F.object(value)), "\(String(describing: value)) is no feed row")
    }
}
