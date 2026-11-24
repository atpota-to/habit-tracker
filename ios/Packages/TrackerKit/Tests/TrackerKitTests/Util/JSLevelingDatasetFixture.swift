import Foundation
import Testing
import TrackerKit

/// Reads the `js-leveling-*.json`, `js-dataset-*.json` and `js-journal-*.json`
/// fixtures: inputs and what the web's own `leveling.js`, `levelText.js`,
/// `dataset.js` and `journal.js` answered for them, written by
/// `ios/Tools/trackerkit-data/leveling-dataset.mjs` (Fixtures/README.md).
/// Not a suite; `LevelingTests`, `LevelTextTests`, `DatasetTests` and
/// `JournalTests` run every row.
enum JSLevelingDatasetFixture {
    private typealias F = JSAnalyticsFixture

    /// The fixture `name`, as one JSON value.
    ///
    /// When the environment names a folder in
    /// `TRACKERKIT_LEVELING_DATASET_FIXTURES` and that folder holds the
    /// file, it is read from there: a larger run of the same exporter, kept
    /// outside the repository (the README says how one is made).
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
        guard let folder = ProcessInfo.processInfo.environment["TRACKERKIT_LEVELING_DATASET_FIXTURES"], !folder.isEmpty else { return nil }
        return folder
    }

    /// Says how many rows a suite compared, when the fixtures are a larger
    /// run: the count is what such a run is for.
    static func note(_ what: String, _ rows: Mismatches) {
        guard larger != nil else { return }
        print("larger run: \(what): \(rows.checked) comparisons")
    }

    /// A fixture of another exporter, as one JSON value.
    static func other(_ name: String) throws -> JSONObject {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try F.object(try TrackerJSON.decode(Data(contentsOf: url)))
    }

    // MARK: - Zones

    /// The calendar and the locale a file was written in (its `zone` and
    /// `locale`, en_US where it names none), and whether this machine's
    /// time zone database may differ from Node's for the years the file's
    /// rows are in: where it does, a row that differs says nothing about
    /// the code.
    static func setting(_ fixture: JSONObject) throws -> (cal: JSCalendar, locale: Locale, otherZoneData: Bool) {
        let identifier = try F.string(fixture["zone"])
        let zone = try #require(TimeZone(identifier: identifier), "no time zone \(identifier)")
        let locale = Locale(identifier: fixture["locale"]?.stringValue ?? "en_US")
        // The offsets Node had for the zone are in the files of unit 2a.
        let known = ["Europe/London": "london", "America/Santiago": "santiago"]
        var otherZoneData = false
        if let name = known[identifier] {
            let data = try JSSmallDates.load(name).zone
            let from = 1_704_067_200_000                            // 2024-01-01
            let to = 1_830_297_600_000                              // 2028-01-01
            otherZoneData = data.disagreements.contains { $0 >= from && $0 < to }
        }
        return (JSCalendar(timeZone: zone), locale, otherZoneData)
    }

    // MARK: - Records

    /// A tracker of the test account from the fixtures' `{ s, k, v }`: its
    /// substrate, its record key and its value. A substrate this app does
    /// not know (`hologram`) makes a record that is no tracker, as the port
    /// reads it.
    static func tracker(_ row: JSONValue) throws -> TrackerRef {
        let row = try F.object(row)
        return JSGoalsFixture.tracker(try F.string(row["s"]), try F.object(row["v"]), rkey: try F.string(row["k"]))
    }

    /// An entry from `{ rkey, value }`, or a whole record with its `uri`.
    /// The record key may be empty, which the store never writes and the
    /// JS reads all the same. A row without a `uri` gets one that holds its
    /// place in the list, so two entries with one record key are still two
    /// records to `places(of:in:)`.
    static func entry(_ row: JSONValue, place: Int = 0) throws -> EntryRef {
        let row = try F.object(row)
        let rkey = row["rkey"]?.stringValue ?? ""
        let collection = TrackerCollection.entry.nsid
        return RepoRecord(uri: row["uri"]?.stringValue ?? buildAtUri(did: "did:plc:test", collection: collection, rkey: "\(place)-\(rkey)"),
                          rkey: rkey, collection: collection, value: row["value"]?.objectValue ?? [:])
    }

    static func entries(_ list: JSONValue?) throws -> [EntryRef] {
        try F.list(list).enumerated().map { try entry($1, place: $0) }
    }

    /// A whole account of another fixture file: its trackers, and its
    /// entries by tracker URI.
    static func account(_ trackers: JSONValue?, _ entriesByTracker: JSONValue?) throws -> (trackers: [TrackerRef], entries: [String: [EntryRef]]) {
        let trackers = try F.rows(trackers).map { try RepoRecord(persisted: $0, defaultCollection: "the.default", did: "did:plc:test") }
        var entries: [String: [EntryRef]] = [:]
        for (uri, list) in try F.object(entriesByTracker) { entries[uri] = try self.entries(list) }
        return (trackers, entries)
    }

    // MARK: - Comparing

    /// A JSON value as one text, the same for the same value: its keys in a
    /// fixed order. Two answers are compared through it by code unit, so
    /// that "é" and "e" + U+0301 are told apart, and 1 from 1.5.
    static func text(_ value: JSONValue?) -> String {
        guard let value, let data = try? TrackerJSON.encode(value) else { return "nothing" }
        return String(decoding: data, as: UTF8.self)
    }

    /// A number as the exporter's `num` spells one: itself when it is a
    /// whole number JSON holds exactly, else the 16 hex digits of its bits;
    /// `null` for none.
    static func num(_ value: Double?) -> JSONValue {
        guard let value else { return .null }
        if value == value.rounded(), abs(value) <= 9_007_199_254_740_992, !(value == 0 && value.sign == .minus) {
            return .int(Int(value))
        }
        return .string(F.spelled(value))
    }

    /// The places of `found` in `list`, as the exporter writes which
    /// entries an answer holds: each record is found by its URI. -1 for
    /// one that is not in the list.
    static func places(of found: [EntryRef], in list: [EntryRef]) -> [Int] {
        var byURI: [String: Int] = [:]
        for (place, record) in list.enumerated() { byURI[record.uri] = place }
        return found.map { byURI[$0.uri] ?? -1 }
    }
}

extension Mismatches {
    /// Two JSON values compared as their texts, by code unit.
    mutating func checkJSON(_ got: JSONValue?, _ want: JSONValue?, _ row: @autoclosure () -> String,
                            zoneDataDiffers: @autoclosure () -> Bool = false) {
        let (g, w) = (JSLevelingDatasetFixture.text(got), JSLevelingDatasetFixture.text(want))
        check(g.utf8.elementsEqual(w.utf8) ? w : g, w, row(), zoneDataDiffers: zoneDataDiffers())
    }

    /// Date words compared without what ICU versions disagree about
    /// (commas, full stops, the kind of space: 04 §2.0.3).
    mutating func checkWords(_ got: String, _ want: String, _ row: @autoclosure () -> String,
                             zoneDataDiffers: @autoclosure () -> Bool = false) {
        let (g, w) = (JSCoreFixture.loose(got), JSCoreFixture.loose(want))
        check(g.utf8.elementsEqual(w.utf8) ? w : g, w, row(), zoneDataDiffers: zoneDataDiffers())
    }
}
