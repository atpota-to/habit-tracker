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
    /// Rows that differ where this machine's time zone database is not the
    /// one the fixture was written with: no rule of ours can be judged there.
    private(set) var otherZoneData: [String] = []

    /// `zoneDataDiffers` is asked only when the row differs: true puts the
    /// row down to the time zone database, not to the code under test.
    mutating func check<T: Equatable>(_ got: T, _ want: T, _ row: @autoclosure () -> String,
                                      zoneDataDiffers: @autoclosure () -> Bool = false) {
        checked += 1
        guard got != want else { return }
        if zoneDataDiffers() {
            otherZoneData.append("\(row()): got \(got), JS \(want)")
        } else {
            found.append("\(row()): got \(got), JS \(want)")
        }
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

    /// Fails when a row differed, or when no row was read at all. Rows put
    /// down to the time zone database are a warning, not a failure: they say
    /// the fixture and the machine disagree about a zone, which is the
    /// machine's data (or Node's) and nothing this package decides.
    func report(_ what: String, tz: String? = nil, sourceLocation: SourceLocation = #_sourceLocation) {
        #expect(checked > 0, "\(what): the fixture has no rows", sourceLocation: sourceLocation)
        #expect(found.isEmpty,
                "\(what): \(found.count) of \(checked) rows differ from JS.\n\(found.prefix(12).joined(separator: "\n"))",
                sourceLocation: sourceLocation)
        if !otherZoneData.isEmpty {
            Issue.record(
                """
                \(what): \(otherZoneData.count) of \(checked) rows were not compared, because this machine's time zone \
                database (\(TimeZone.timeZoneDataVersion)) differs from the fixture's (\(tz ?? "unknown")) at those dates. \
                Not a fault in the code.
                \(otherZoneData.prefix(6).joined(separator: "\n"))
                """,
                severity: .warning, sourceLocation: sourceLocation)
        }
    }
}

/// `js-core-date-<zone>.json` (JSCalendarTests, JSDateTests, JSFormatTests).
struct JSDateFixture: Decodable {
    var zone: String
    /// The time zone database Node read (`process.versions.tz`).
    var tz: String
    var offsets: Offsets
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
    /// `l` is the locale, en_US where the row names none.
    struct Words: Decodable { var t: Int; var template: String; var l: String?; var s: String }

    /// The zone's offset from UTC as Node has it: `first` minutes at `from`,
    /// then the minutes after each change, until `to`.
    struct Offsets: Decodable {
        var from: Int
        var to: Int
        var first: Int
        var changes: [[Int]]
    }

    static func load(_ name: String) throws -> (fixture: JSDateFixture, cal: JSCalendar) {
        let fixture: JSDateFixture = try JSCoreFixture.load("js-core-date-\(name)")
        let zone = try #require(TimeZone(identifier: fixture.zone), "no time zone \(fixture.zone)")
        return (fixture, JSCalendar(timeZone: zone))
    }

    /// Where `zone`'s rules on this machine are not the fixture's.
    func zoneData(_ zone: TimeZone) -> ZoneData {
        ZoneData(offsets, in: zone)
    }
}

/// The one thing `JSCalendar` takes from the platform is a zone's offset at
/// an instant, and the platform reads it from its own time zone database
/// (on Linux the toolchain's ICU, on Apple platforms the operating
/// system's), which is not the one Node wrote the fixture with. Where the
/// two disagree about a zone, a row near that date can differ with every
/// rule right. This finds those dates, so such a row is reported as what it
/// is and a row anywhere else still has to match.
struct ZoneData {
    /// Instants (ms) at which the machine's offset is not the fixture's.
    let disagreements: [Int]
    private let from: Int
    private let to: Int

    init(_ offsets: JSDateFixture.Offsets, in zone: TimeZone) {
        from = offsets.from
        to = offsets.to
        func minutes(at ms: Int) -> Int {
            zone.secondsFromGMT(for: Date(timeIntervalSince1970: Double(ms) / 1000)) / 60
        }
        var found: [Int] = []
        var expected = offsets.first
        var changes = offsets.changes.makeIterator()
        var next = changes.next()
        // Once a week from end to end, and on both sides of every change.
        let week = 7 * 86_400_000
        var sample = offsets.from
        while sample < offsets.to {
            while let change = next, change.count == 2, change[0] <= sample {
                if minutes(at: change[0] - 1) != expected { found.append(change[0] - 1) }
                expected = change[1]
                if minutes(at: change[0]) != expected { found.append(change[0]) }
                next = changes.next()
            }
            if minutes(at: sample) != expected { found.append(sample) }
            sample += week
        }
        disagreements = found.sorted()
    }

    /// Whether the machine and the fixture disagree within eight days of
    /// `ms`: a week between two samples, and the day each way that the
    /// local-to-UTC rule looks. An instant outside the years the fixture
    /// lists cannot be judged and counts as agreed.
    func differs(near ms: Int?) -> Bool {
        guard let ms, ms >= from, ms < to, !disagreements.isEmpty else { return false }
        let reach = 8 * 86_400_000
        // The first disagreement at or after ms - reach.
        var low = 0
        var high = disagreements.count
        while low < high {
            let middle = (low + high) / 2
            if disagreements[middle] < ms - reach { low = middle + 1 } else { high = middle }
        }
        return low < disagreements.count && disagreements[low] <= ms + reach
    }
}
