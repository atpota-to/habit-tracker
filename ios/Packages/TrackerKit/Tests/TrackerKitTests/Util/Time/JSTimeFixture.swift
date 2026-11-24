import Foundation
import Testing
import TrackerKit

/// Reads the `js-time-*.json` fixtures: inputs and what the web's own
/// `clock.js`, `timeTracking.js` and `timeEntry.js` answered for them,
/// written by `ios/Tools/trackerkit-data/time-setup-reminders.mjs`
/// (Fixtures/README.md). Not a suite; `TimeTrackingTests` and
/// `TimeEntryTests` run every row.
enum JSTimeFixture {
    typealias F = JSAnalyticsFixture

    /// The fixture `name`, as one JSON value.
    ///
    /// When the environment names a folder in `TRACKERKIT_TIME_FIXTURES` and
    /// that folder holds the file, it is read from there: a larger run of
    /// the same exporter, kept outside the repository (the exporter's
    /// `build` says how one is made).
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
        guard let folder = ProcessInfo.processInfo.environment["TRACKERKIT_TIME_FIXTURES"], !folder.isEmpty else { return nil }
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

    /// The calendar of the zone a fixture was written in.
    static func cal(_ fixture: JSONObject) throws -> JSCalendar {
        let identifier = try F.string(fixture["zone"])
        return JSCalendar(timeZone: try #require(TimeZone(identifier: identifier), "no time zone \(identifier)"))
    }

    // MARK: - Records

    /// `{ rkey, value }` as an entry of the test account. An empty rkey is
    /// kept (the JS's optimistic entries can have one).
    static func entry(_ value: JSONValue?) throws -> EntryRef {
        let row = try F.object(value)
        let rkey = try F.string(row["rkey"])
        let collection = TrackerCollection.entry.nsid
        return RepoRecord(uri: "at://did:plc:test/\(collection)/\(rkey)", rkey: rkey, collection: collection,
                          value: try F.object(row["value"]))
    }

    static func entries(_ value: JSONValue?) throws -> [EntryRef] {
        try F.list(value).map(entry)
    }

    /// `{ substrate, uri, value }` as a tracker. A substrate of null is a
    /// record of no tracker collection.
    static func trackers(_ value: JSONValue?) throws -> [TrackerRef] {
        try F.rows(value).map { row in
            let collection = row["substrate"]?.stringValue.map { "to.atpota.tracker.\($0)" } ?? "the.default"
            let uri = try F.string(row["uri"])
            return RepoRecord(uri: uri, rkey: SpaceURI.rkeyOf(uri) ?? "", collection: collection, value: try F.object(row["value"]))
        }
    }

    /// `{ trackerUri, startedAt, category }`, or nil for null.
    static func running(_ value: JSONValue?) throws -> RunningClock? {
        guard let value, !value.isNull else { return nil }
        let row = try F.object(value)
        return RunningClock(trackerUri: try F.string(row["trackerUri"]), startedAt: try F.string(row["startedAt"]),
                            category: row["category"]?.stringValue)
    }

    /// A string, or nil for null and for a missing key.
    static func text(_ value: JSONValue?) throws -> String? {
        guard let value, !value.isNull else { return nil }
        return try F.string(value)
    }

    /// A list of strings.
    static func texts(_ value: JSONValue?) throws -> [String] {
        try F.list(value).map { try F.string($0) }
    }

    /// An instant of whole milliseconds since 1970.
    static func instant(_ value: JSONValue?) throws -> Date {
        JSCoreFixture.date(ms: try F.int(value))
    }
}
