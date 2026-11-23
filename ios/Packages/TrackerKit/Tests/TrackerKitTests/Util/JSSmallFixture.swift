import Foundation
import Testing
import TrackerKit

/// Reads the `js-small-*.json` fixtures: inputs and what the web's own
/// `dates.js`, `duration.js`, `format.js`, `num.js`, `labels.js` and
/// `schemes.js` answered for them, written by
/// `ios/Tools/trackerkit-data/small.mjs` (Fixtures/README.md). Not a suite;
/// the suites beside it run every row.
enum JSSmallFixture {
    /// The five `js-small-dates-<name>.json` files, one per time zone.
    static let dateZones = ["london", "los-angeles", "santiago", "lord-howe", "apia"]

    /// The fixture `name`, from the test bundle.
    ///
    /// When the environment names a folder in `TRACKERKIT_SMALL_FIXTURES`
    /// and that folder holds the file, it is read from there: a larger run
    /// of the same exporter, kept outside the repository (the README says
    /// how one is made).
    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        if let folder = ProcessInfo.processInfo.environment["TRACKERKIT_SMALL_FIXTURES"], !folder.isEmpty {
            let url = URL(fileURLWithPath: folder).appendingPathComponent("\(name).json")
            if FileManager.default.fileExists(atPath: url.path) {
                return try JSONDecoder().decode(T.self, from: Data(contentsOf: url))
            }
        }
        return try JSCoreFixture.load(name)
    }

    /// A record of the test account holding `value`, for a function that
    /// reads a tracker or an entry.
    static func record(_ collection: TrackerCollection, rkey: String, value: JSONObject) -> RepoRecord {
        RepoRecord(uri: buildAtUri(did: "did:plc:test", collection: collection.nsid, rkey: rkey), rkey: rkey,
                   collection: collection.nsid, value: value)
    }
}

/// `js-small-dates-<zone>.json` (DatesTests, JSFormatTests).
struct JSSmallDates: Decodable {
    var zone: String
    /// The time zone database Node read.
    var tz: String
    var offsets: JSDateFixture.Offsets
    var dayName: [Named]
    var weekdayName: [Named]
    var isoWeek: [Week]
    var weekWindow: [Window]
    var shiftWeek: [Shift]
    var weekDays: [Days]
    var dateToIso: [Typed]
    var isoToDate: [Read]
    var hhmm: [Clock]
    var shortDate: [Short]
    var plusDays: [Plus]
    var groupByDay: [Groups]
    var dayLabel: [DayLabel]
    var relativeTime: [Relative]
    var timeLabel: [TimeLabel]

    /// Of the instant `t`, or of the day `key`. No `s`: the JS answered
    /// `undefined`.
    struct Named: Decodable { var t: Int?; var key: String?; var s: String? }
    struct Week: Decodable { var t: Int; var w: Int }
    /// A column is `key|label|long|short|today|future`.
    struct Window: Decodable { var anchor: Int; var now: Int; var start: Int; var end: Int; var cols: [String] }
    struct Shift: Decodable { var t: Int; var n: Int; var r: Int }
    /// A day is `key|instant|label|today`.
    struct Days: Decodable { var now: Int; var days: [String] }
    /// No `iso`: the JS answered `undefined`.
    struct Typed: Decodable { var s: String?; var iso: String? }
    struct Read: Decodable { var s: String?; var key: String }
    /// Of the instant `t` when the row has one, else of the string `iso`.
    struct Clock: Decodable { var iso: String?; var t: Int?; var s: String }
    struct Short: Decodable { var iso: String?; var s: String }
    struct Plus: Decodable { var n: Int; var t: Int?; var key: String?; var s: String }
    /// `dates`: each entry's `date`, nil for an entry with none. A block
    /// is `date|label|sub|count|the places of its entries`.
    struct Groups: Decodable { var now: Int; var dates: [String?]; var blocks: [String] }
    struct DayLabel: Decodable { var now: Int; var key: String; var s: String }
    struct Relative: Decodable { var now: Int; var iso: String; var s: String }
    struct TimeLabel: Decodable { var iso: String?; var s: String }

    /// Whether a row's text starts with a year before 1582, when ICU's own
    /// Gregorian calendar is still the Julian one. The suites count such
    /// rows, so the London file cannot lose them unnoticed.
    static func isBefore1582(_ text: String?) -> Bool {
        guard let text, text.utf8.count >= 5, text.utf8.dropFirst(4).first == UInt8(ascii: "-"),
              let year = Int(text.prefix(4)) else { return false }
        return year < 1582
    }

    static func load(_ name: String) throws -> (fixture: JSSmallDates, cal: JSCalendar, zone: ZoneData) {
        let fixture: JSSmallDates = try JSSmallFixture.load("js-small-dates-\(name)")
        let zone = try #require(TimeZone(identifier: fixture.zone), "no time zone \(fixture.zone)")
        return (fixture, JSCalendar(timeZone: zone), ZoneData(fixture.offsets, in: zone))
    }
}
