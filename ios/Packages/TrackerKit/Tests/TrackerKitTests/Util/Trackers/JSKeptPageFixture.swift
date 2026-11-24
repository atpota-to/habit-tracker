import Foundation
import Testing
import TrackerKit

/// Reads the `js-kept-page-*.json` fixtures: inputs and what the web's own
/// `kept.js`, `ownRecords.js` and the head of `trackerPage.js` answered for
/// them, written by `ios/Tools/trackerkit-data/kept-page.mjs`
/// (Fixtures/README.md). Not a suite; `TrackerPageTests`, `OwnRecordsTests`
/// and `KeptTests` run every row.
enum JSKeptPageFixture {
    typealias F = JSAnalyticsFixture

    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let enUS = Locale(identifier: "en_US")

    /// The fixture `name`, as one JSON value.
    ///
    /// When the environment names a folder in
    /// `TRACKERKIT_KEPT_PAGE_FIXTURES` and that folder holds the file, it is
    /// read from there: a larger run of the same exporter, kept outside the
    /// repository (the README says how one is made).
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
        guard let folder = ProcessInfo.processInfo.environment["TRACKERKIT_KEPT_PAGE_FIXTURES"], !folder.isEmpty else { return nil }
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

    // MARK: - Records

    /// A tracker in the persisted form the fixtures write.
    static func tracker(_ value: JSONValue?) throws -> TrackerRef {
        try RepoRecord(persisted: try F.object(value), defaultCollection: "the.default", did: "did:plc:test")
    }

    /// Entries by tracker URI, each list of `{ rkey, value }`.
    static func entriesByTracker(_ value: JSONValue?) throws -> [String: [EntryRef]] {
        var out: [String: [EntryRef]] = [:]
        for (uri, list) in try F.object(value) { out[uri] = try F.entries(list) }
        return out
    }

    /// A tracker of the test account.
    static func tracker(_ substrate: String, _ rkey: String, _ value: JSONObject) -> TrackerRef {
        let collection = "to.atpota.tracker.\(substrate)"
        var full = value
        full["$type"] = .string(collection)
        return RepoRecord(uri: buildAtUri(did: "did:plc:test", collection: collection, rkey: rkey), rkey: rkey,
                          collection: collection, value: full)
    }

    /// An entry of `t`, as check-tracker-models' `entry(t, v)` makes one.
    static func entry(_ t: TrackerRef, rkey: String, _ value: JSONObject) -> EntryRef {
        var full: JSONObject = ["$type": "to.atpota.tracker.entry", "tracker": .string(t.uri),
                                "trackerKind": .string(t.substrate?.rawValue ?? ""), "visibility": "public"]
        for (key, v) in value { full[key] = v }
        let collection = TrackerCollection.entry.nsid
        return RepoRecord(uri: buildAtUri(did: "did:plc:test", collection: collection, rkey: rkey), rkey: rkey,
                          collection: collection, value: full)
    }

    /// keptOnDate's answer as the fixtures spell it: `1`, `0`, `-` for nil.
    static func mark(_ kept: Bool?) -> Character {
        switch kept {
        case true?: "1"
        case false?: "0"
        case nil: "-"
        }
    }

    /// A zone file's calendar and where this machine's time zone database
    /// differs from the one Node wrote the file with.
    static func zone(_ fixture: JSONObject) throws -> (cal: JSCalendar, zone: ZoneData, tz: String) {
        let identifier = try F.string(fixture["zone"])
        let zone = try #require(TimeZone(identifier: identifier), "no time zone \(identifier)")
        let offsets = try F.object(fixture["offsets"])
        let data = JSDateFixture.Offsets(
            from: try F.int(offsets["from"]), to: try F.int(offsets["to"]), first: try F.int(offsets["first"]),
            changes: try F.lists(offsets["changes"]).map { try $0.map { try F.int($0) } })
        return (JSCalendar(timeZone: zone), ZoneData(data, in: zone), fixture["tz"]?.stringValue ?? "unknown")
    }
}
