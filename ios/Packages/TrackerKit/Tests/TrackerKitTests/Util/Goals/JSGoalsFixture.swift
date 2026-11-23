import Foundation
import Testing
import TrackerKit

/// Reads the `js-goals-*.json` fixtures: inputs and what the web's own
/// `goals.js`, `goalText.js`, `goalForm.js` and `pace.js` answered for
/// them, written by `ios/Tools/trackerkit-data/goals.mjs`
/// (Fixtures/README.md). Not a suite; `GoalEngineTests`, `GoalTextTests`,
/// `GoalFormTests` and `PaceTests` run every row.
enum JSGoalsFixture {
    private typealias F = JSAnalyticsFixture

    /// The zones of `js-goals-status-<name>.json` and `js-goals-pace-<name>.json`.
    static let zones = ["london", "santiago", "apia"]

    /// The fixture `name`, as one JSON value.
    ///
    /// When the environment names a folder in `TRACKERKIT_GOALS_FIXTURES`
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
        guard let folder = ProcessInfo.processInfo.environment["TRACKERKIT_GOALS_FIXTURES"], !folder.isEmpty else { return nil }
        return folder
    }

    /// Says how many rows a suite compared, when the fixtures are a larger
    /// run: the count is what such a run is for.
    static func note(_ what: String, _ rows: Mismatches) {
        guard larger != nil else { return }
        print("larger run: \(what): \(rows.checked) comparisons")
    }

    /// A zone file: its calendar, and where this machine's time zone
    /// database differs from the one Node wrote the file with.
    static func loadZone(_ name: String) throws -> (fixture: JSONObject, cal: JSCalendar, zone: ZoneData, tz: String) {
        let fixture = try load(name)
        let identifier = try F.string(fixture["zone"])
        let zone = try #require(TimeZone(identifier: identifier), "no time zone \(identifier)")
        let offsets = try F.object(fixture["offsets"])
        let data = JSDateFixture.Offsets(
            from: try F.int(offsets["from"]), to: try F.int(offsets["to"]), first: try F.int(offsets["first"]),
            changes: try F.lists(offsets["changes"]).map { try $0.map { try F.int($0) } })
        return (fixture, JSCalendar(timeZone: zone), ZoneData(data, in: zone), fixture["tz"]?.stringValue ?? "unknown")
    }

    /// A whole account of another fixture file: its trackers, and its
    /// entries by tracker URI.
    static func account(_ trackers: JSONValue?, _ entriesByTracker: JSONValue?) throws -> (trackers: [TrackerRef], entries: [String: [EntryRef]]) {
        let trackers = try F.rows(trackers).map { try RepoRecord(persisted: $0, defaultCollection: "the.default", did: "did:plc:test") }
        var entries: [String: [EntryRef]] = [:]
        for (uri, list) in try F.object(entriesByTracker) { entries[uri] = try F.entries(list) }
        return (trackers, entries)
    }

    /// A fixture of another exporter, as one JSON value.
    static func other(_ name: String) throws -> JSONObject {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try F.object(try TrackerJSON.decode(Data(contentsOf: url)))
    }

    // MARK: - Records

    /// A tracker of the test account. `substrate` is the JS's string: one
    /// this app does not know (`hologram`) makes a record that is no
    /// tracker, as the port reads it.
    static func tracker(_ substrate: String, _ value: JSONObject, rkey: String = "t0") -> TrackerRef {
        let collection = "to.atpota.tracker.\(substrate)"
        return RepoRecord(uri: buildAtUri(did: "did:plc:test", collection: collection, rkey: rkey), rkey: rkey,
                          collection: collection, value: value)
    }

    /// Entries of the test account, each from its record value.
    static func entries(_ values: [JSONObject]) -> [EntryRef] {
        values.enumerated().map { index, value in
            JSSmallFixture.record(.entry, rkey: "e\(index)", value: value)
        }
    }

    // MARK: - A status

    /// A status as one line: every field, a number by its bits.
    static func line(_ s: GoalStatus) -> String {
        [
            s.type, flag(s.met), F.text(s.progress), F.text(s.current), F.text(s.target), F.text(s.min), F.text(s.max), s.unit,
            s.direction ?? "-", s.label ?? "-", flag(s.indeterminate),
        ].joined(separator: " | ")
    }

    /// The eleven cells of a fixture's status the same way: type, met,
    /// progress, current, target, min, max, unit, direction, label,
    /// indeterminate.
    static func line(_ cells: ArraySlice<JSONValue>) throws -> String {
        let c = Array(cells)
        guard c.count == 11 else { throw JSAnalyticsFixture.Problem(description: "a status of \(c.count) cells") }
        return [
            try F.string(c[0]), flag(c[1].boolValue), F.text(try F.num(c[2])), F.text(try F.num(c[3])), F.text(try F.num(c[4])),
            F.text(try F.num(c[5])), F.text(try F.num(c[6])), try F.string(c[7]), c[8].stringValue ?? "-", c[9].stringValue ?? "-",
            flag(try F.bool(c[10])),
        ].joined(separator: " | ")
    }

    static func flag(_ value: Bool?) -> String {
        value.map { $0 ? "true" : "false" } ?? "-"
    }

    /// The six cells of a target pace the same way.
    static func line(_ p: TargetPace) -> String {
        [flag(p.hasPace), flag(p.onPace), F.text(p.expectedToday), F.text(p.requiredRate), F.text(p.projectedFinishValue),
         F.text(p.deltaFromExpected)].joined(separator: " | ")
    }

    static func paceLine(_ value: JSONValue?) throws -> String {
        let c = try F.list(value)
        guard c.count == 6 else { throw JSAnalyticsFixture.Problem(description: "a pace of \(c.count) cells") }
        return [flag(try F.bool(c[0])), flag(c[1].boolValue), F.text(try F.num(c[2])), F.text(try F.num(c[3])), F.text(try F.num(c[4])),
                F.text(try F.num(c[5]))].joined(separator: " | ")
    }
}
