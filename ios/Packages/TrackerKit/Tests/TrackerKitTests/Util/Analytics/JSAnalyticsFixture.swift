import Foundation
import Testing
import TrackerKit

/// Reads the `js-analytics-*.json` fixtures: inputs and what the web's own
/// `metrics.js` and `analytics.js` answered for them, written by
/// `ios/Tools/trackerkit-data/analytics.mjs` (Fixtures/README.md). Not a
/// suite; `MetricsTests`, `AnalyticsTests`, `RollupTests` and
/// `GameAnalyticsTests` run every row.
enum JSAnalyticsFixture {
    /// The zones of `js-analytics-metrics-<name>.json` and
    /// `js-analytics-charts-<name>.json`.
    static let zones = ["london", "santiago", "apia"]

    /// The fixture `name`, as one JSON value.
    ///
    /// When the environment names a folder in `TRACKERKIT_ANALYTICS_FIXTURES`
    /// and that folder holds the file, it is read from there: a larger run
    /// of the same exporter, kept outside the repository (the README says
    /// how one is made).
    static func load(_ name: String) throws -> JSONObject {
        var url = try #require(
            Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
            "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        if let folder = ProcessInfo.processInfo.environment["TRACKERKIT_ANALYTICS_FIXTURES"], !folder.isEmpty {
            let other = URL(fileURLWithPath: folder).appendingPathComponent("\(name).json")
            if FileManager.default.fileExists(atPath: other.path) { url = other }
        }
        return try object(try TrackerJSON.decode(Data(contentsOf: url)))
    }

    /// Says how many rows a suite compared, when the fixtures are a larger
    /// run: the count is what such a run is for.
    static func note(_ what: String, _ rows: Mismatches) {
        guard let folder = ProcessInfo.processInfo.environment["TRACKERKIT_ANALYTICS_FIXTURES"], !folder.isEmpty else { return }
        print("larger run: \(what): \(rows.checked) comparisons")
    }

    /// A zone file: its rows, its calendar, and where this machine's time
    /// zone database differs from the one Node wrote the file with.
    static func loadZone(_ name: String) throws -> (cases: [JSONObject], cal: JSCalendar, zone: ZoneData, tz: String) {
        let fixture = try load(name)
        let identifier = try string(fixture["zone"])
        let zone = try #require(TimeZone(identifier: identifier), "no time zone \(identifier)")
        let offsets = try object(fixture["offsets"])
        let data = JSDateFixture.Offsets(
            from: try int(offsets["from"]), to: try int(offsets["to"]), first: try int(offsets["first"]),
            changes: try lists(offsets["changes"]).map { try $0.map { try int($0) } })
        return (try rows(fixture["cases"]), JSCalendar(timeZone: zone), ZoneData(data, in: zone), fixture["tz"]?.stringValue ?? "unknown")
    }

    // MARK: - Reading a row

    /// A value of a row that is not what the suite reads there.
    struct Problem: Error, CustomStringConvertible {
        let description: String
    }

    private static func problem(_ value: JSONValue?, _ kind: String) -> Problem {
        Problem(description: "the fixture holds \(value.map { String(describing: $0) } ?? "nothing") where \(kind) is read")
    }

    // Plain functions, not `#require`: a suite reads several of these in
    // one expression, and a macro cannot be expanded inside another.

    static func string(_ value: JSONValue?) throws -> String {
        guard let text = value?.stringValue else { throw problem(value, "a string") }
        return text
    }

    static func int(_ value: JSONValue?) throws -> Int {
        guard let whole = value?.intValue else { throw problem(value, "a whole number") }
        return whole
    }

    static func bool(_ value: JSONValue?) throws -> Bool {
        guard let flag = value?.boolValue else { throw problem(value, "true or false") }
        return flag
    }

    static func list(_ value: JSONValue?) throws -> [JSONValue] {
        guard let items = value?.arrayValue else { throw problem(value, "a list") }
        return items
    }

    static func object(_ value: JSONValue?) throws -> JSONObject {
        guard let object = value?.objectValue else { throw problem(value, "an object") }
        return object
    }

    /// A number that has to be there (`num` reads one that may be null).
    static func number(_ value: JSONValue?) throws -> Double {
        guard let number = try num(value) else { throw problem(value, "a number") }
        return number
    }

    /// A list of objects.
    static func rows(_ value: JSONValue?) throws -> [JSONObject] {
        try list(value).map { try object($0) }
    }

    /// A list of lists.
    static func lists(_ value: JSONValue?) throws -> [[JSONValue]] {
        try list(value).map { try list($0) }
    }

    /// A number as the fixtures spell it: itself when it is whole, else the
    /// 16 hex digits of its bits. nil for `null` and for a missing key.
    static func num(_ value: JSONValue?) throws -> Double? {
        switch value {
        case nil, .null?: return nil
        case .int(let whole)?: return Double(whole)
        case .string(let bits)?: return try JSCoreFixture.double(bits)
        default:
            Issue.record("\(String(describing: value)) is not a number of the fixture")
            return nil
        }
    }

    /// A list of [date, value] pairs as `DayValue`s.
    static func dayValues(_ value: JSONValue?) throws -> [DayValue] {
        try lists(value).map { DayValue(date: $0[0].stringValue, value: try num($0[1])) }
    }

    /// An instant: whole milliseconds since 1970, nil for an Invalid Date.
    static func instant(_ value: JSONValue?) -> Date? {
        value?.intValue.map(JSCoreFixture.date(ms:))
    }

    static func ms(_ date: Date?) -> Int? {
        date.map(JSCoreFixture.ms)
    }

    /// A list of `{ rkey, value }` (or of whole records) as entries of the
    /// test account.
    static func entries(_ value: JSONValue?) throws -> [EntryRef] {
        try rows(value).map {
            try RepoRecord(persisted: $0, defaultCollection: TrackerCollection.entry.nsid, did: "did:plc:test")
        }
    }

    /// A tracker record of the test account holding `value`.
    static func tracker(value: JSONObject) -> TrackerRef {
        JSSmallFixture.record(.number, rkey: "t", value: value)
    }

    // MARK: - Writing an answer the way a row holds it

    /// Two doubles as the JS would tell them apart: by their bits, with
    /// every NaN the same.
    static func same(_ a: Double?, _ b: Double?) -> Bool {
        switch (a, b) {
        case (nil, nil): true
        case let (a?, b?): a.bitPattern == b.bitPattern || (a.isNaN && b.isNaN)
        default: false
        }
    }

    /// A number for a message, and for comparing as text: its bits, or `-`.
    static func text(_ value: Double?) -> String {
        guard let value else { return "-" }
        return value.isNaN ? "NaN" : String(value.bitPattern, radix: 16)
    }

    /// A number as the exporter's `num` writes one inside a string: the
    /// digits of a whole number JSON holds exactly, else the 16 hex digits
    /// of its bits.
    static func spelled(_ value: Double) -> String {
        if value.isNaN { return "7ff8000000000000" }
        if value == value.rounded(), abs(value) <= 9_007_199_254_740_992, !(value == 0 && value.sign == .minus) {
            return String(Int64(value))
        }
        let bits = String(value.bitPattern, radix: 16)
        return String(repeating: "0", count: 16 - bits.count) + bits
    }

    /// [date, value] pairs as one string each.
    static func pairs(_ values: [DayValue]) -> [String] {
        values.map { "\($0.date ?? "null")=\(text($0.value))" }
    }

    /// The fixture's [date, value] pairs the same way.
    static func pairs(_ value: JSONValue?) throws -> [String] {
        try lists(value).map { "\($0[0].stringValue ?? "null")=\(text(try num($0[1])))" }
    }
}

extension Mismatches {
    /// Two lists of strings compared by code unit, a row at a time.
    mutating func checkLines(_ got: [String], _ want: [String], _ row: @autoclosure () -> String,
                             zoneDataDiffers: @autoclosure () -> Bool = false) {
        let same = got.count == want.count && zip(got, want).allSatisfy { $0.utf8.elementsEqual($1.utf8) }
        check(same ? want : got, want, row(), zoneDataDiffers: zoneDataDiffers())
    }

    /// Two numbers compared by their bits.
    mutating func checkNumber(_ got: Double?, _ want: Double?, _ row: @autoclosure () -> String,
                              zoneDataDiffers: @autoclosure () -> Bool = false) {
        check(JSAnalyticsFixture.text(got), JSAnalyticsFixture.text(want), row(), zoneDataDiffers: zoneDataDiffers())
    }
}
