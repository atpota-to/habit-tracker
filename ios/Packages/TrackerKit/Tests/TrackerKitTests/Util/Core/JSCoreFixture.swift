import Foundation
import Testing
import TrackerKit

/// Reads the `js-core-*.json` fixtures: cases and what JavaScript itself
/// answered for them, written by `ios/Tools/trackerkit-data/core.mjs`
/// (Fixtures/README.md). Not a suite; the suites beside it run every row.
enum JSCoreFixture {
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let enUS = Locale(identifier: "en_US")

    /// The seven `js-core-date-<name>.json` files, one per time zone.
    static let dateZones = ["london", "los-angeles", "santiago", "lord-howe", "st-johns", "chatham", "apia"]

    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        let url = try #require(
            Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
            "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
    }

    /// A double from the 16 hex digits of its bits, the way the fixtures
    /// spell one: exact, and able to be NaN, an infinity or -0.
    static func double(_ bits: String) throws -> Double {
        Double(bitPattern: try #require(UInt64(bits, radix: 16), "\(bits) is not 16 hex digits"))
    }

    static func date(ms: Int) -> Date {
        Date(timeIntervalSince1970: Double(ms) / 1000)
    }

    /// Whole milliseconds since 1970 of a date made from whole milliseconds.
    static func ms(_ date: Date) -> Int {
        Int((date.timeIntervalSince1970 * 1000).rounded())
    }

    /// Date words without what ICU versions disagree about: commas, full
    /// stops and the kind of space (04 §2.0.3).
    static func loose(_ words: String) -> String {
        var out = ""
        for scalar in words.unicodeScalars {
            switch scalar.value {
            case 0x2C, 0x2E: continue
            case 0xA0, 0x202F, 0x2009: out.unicodeScalars.append(" ")
            default: out.unicodeScalars.append(scalar)
            }
        }
        return out.split(separator: " ").joined(separator: " ")
    }
}

/// Collects the rows of a fixture that differ, so a helper that is wrong
/// reports once, with a few examples, and not once per row.
struct Mismatches {
    private(set) var checked = 0
    private var found: [String] = []

    mutating func check<T: Equatable>(_ got: T, _ want: T, _ row: @autoclosure () -> String) {
        checked += 1
        if got != want { found.append("\(row()): got \(got), JS \(want)") }
    }

    /// Strings compared as JS compares them, by code unit: Swift's `==`
    /// would call "é" and "e" + U+0301 the same.
    mutating func checkText(_ got: String?, _ want: String?, _ row: @autoclosure () -> String) {
        checked += 1
        let same: Bool
        switch (got, want) {
        case (nil, nil): same = true
        case let (got?, want?): same = got.utf8.elementsEqual(want.utf8)
        default: same = false
        }
        if !same {
            found.append("\(row()): got \(got.map { "\"\($0)\"" } ?? "nil"), JS \(want.map { "\"\($0)\"" } ?? "null")")
        }
    }

    /// Fails when a row differed, or when no row was read at all.
    func report(_ what: String, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(checked > 0, "\(what): the fixture has no rows", sourceLocation: sourceLocation)
        #expect(found.isEmpty,
                "\(what): \(found.count) of \(checked) rows differ from JS.\n\(found.prefix(12).joined(separator: "\n"))",
                sourceLocation: sourceLocation)
    }
}

/// `js-core-date-<zone>.json` (JSCalendarTests, JSDateTests, JSFormatTests).
struct JSDateFixture: Decodable {
    var zone: String
    var make: [Make]
    var parts: [Parts]
    var arith: [Arith]
    var parseLocal: [ParseLocal]
    var parse: [Parse]
    var words: [Words]

    struct Make: Decodable { var a: [Int]; var t: Int? }
    struct Parts: Decodable { var t: Int; var p: [Int]; var key: String; var iso: String }
    struct Arith: Decodable { var t: Int; var op: String; var n: Int; var r: Int? }
    struct ParseLocal: Decodable { var key: String; var h: Int; var mi: Int; var t: Int? }
    struct Parse: Decodable { var s: String; var t: Int? }
    struct Words: Decodable { var t: Int; var template: String; var s: String }

    static func load(_ name: String) throws -> (fixture: JSDateFixture, cal: JSCalendar) {
        let fixture: JSDateFixture = try JSCoreFixture.load("js-core-date-\(name)")
        let zone = try #require(TimeZone(identifier: fixture.zone), "no time zone \(fixture.zone)")
        return (fixture, JSCalendar(timeZone: zone))
    }
}
