import Foundation
import Testing
import TrackerKit

/// Reads `js-model-records.json`: a whole record for each record lexicon,
/// made from the lexicon files, and the web's own readings of the keys a
/// record lens reads with a default, written by
/// `ios/Tools/trackerkit-data/records.mjs` (Fixtures/README.md). Not a
/// suite; `RecordLensTests`, `LensRoundTripTests` and `LexiconFixtureTests`
/// read it.
struct JSRecordsFixture: Decodable {
    var records: [Whole]
    var templateKeys: [String]
    var quickLog: [Layout]
    var quickLogWholes: [Layout]
    var quickLogCoerced: [Layout]
    var widgetConfigs: [WidgetConfigRow]
    var templates: [TemplateRow]
    var engagement: [Mode]
    var resultMode: [Mode]
    var resultModeCoerced: [Coerced]
    var schedules: [ScheduleRow]
    var preferences: [PreferencesRow]
    var entrySubstrate: [SubstrateRow]
    var entrySubstrateCoerced: [Coerced]

    /// A record with every key its lexicon declares, and the keys the web
    /// writes beyond the lexicon, as paths (`share.trigger`).
    struct Whole: Decodable {
        var id: String
        var beyond: [String]
        var record: JSONObject
    }

    /// `normalizeQuickLog(stored)`.
    struct Layout: Decodable {
        var stored: JSONValue
        var items: [JSONValue]
        var removed: [JSONValue]
    }

    /// `charts.js#widgetConfig(args)`.
    struct WidgetConfigRow: Decodable {
        var args: JSONObject
        var config: JSONObject
    }

    /// `challenge.js#buildTemplate({ tracker: { value } })`.
    struct TemplateRow: Decodable {
        var value: JSONObject
        var template: JSONObject
    }

    /// A reading of a record's `value` that is one of an enum's strings.
    struct Mode: Decodable {
        var value: JSONObject
        var mode: String
    }

    /// A reading where the JS handed back something that is none of the
    /// enum's strings (`js`).
    struct Coerced: Decodable {
        var value: JSONObject
        var js: JSONValue
    }

    /// `checkin.js#normalizeSchedule(schedule)`. No `schedule` is the call
    /// with `undefined`, or with `null`.
    struct ScheduleRow: Decodable {
        var schedule: JSONValue?
        var kind: String
        var count: Int
        var period: String
        var days: [Int]
    }

    /// The web's readings of a preferences record's `value`.
    struct PreferencesRow: Decodable {
        var value: JSONObject
        var defaultVisibility: String
        var defaultEngagement: String
        var showStreak: Bool
        var haptics: Bool
        var autoShare: Bool
        var theme: String
    }

    /// `ev.trackerKind || 'number'` of an entry's `value`.
    struct SubstrateRow: Decodable {
        var value: JSONObject
        var substrate: String
    }

    static func load() throws -> JSRecordsFixture {
        try JSCoreFixture.load("js-model-records")
    }

    /// The whole record of a collection.
    func whole(_ collection: TrackerCollection) throws -> Whole {
        try #require(records.first { $0.id == collection.nsid }, "js-model-records.json has no record of \(collection.nsid)")
    }
}
