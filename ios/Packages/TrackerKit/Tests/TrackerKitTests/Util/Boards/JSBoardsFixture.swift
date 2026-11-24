import Foundation
import Testing
import TrackerKit

/// Reads the `js-boards-*.json` fixtures (cases and what the web's own
/// boardGroups.js and dashboard.js answered for them, written by
/// `ios/Tools/trackerkit-data/boards.mjs`) and the preview account's files.
/// Not a suite; BoardGroupsTests and DashboardTests run every row, with
/// `Mismatches`.
enum JSBoardsFixture {
    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`boards.mjs#build`). The committed files are a
    /// few hundred rows a function; this is how thousands are compared
    /// without committing them.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_BOARDS_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static let did = "did:plc:test"
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London") ?? .gmt)
    static let utc = JSCalendar(timeZone: TimeZone(identifier: "UTC") ?? .gmt)
    static let locale = Locale(identifier: "en_US")

    /// A `js-boards-*` file (from the override folder when there is one), or
    /// any other fixture, as JSON.
    static func load(_ name: String) throws -> JSONObject {
        let url: URL
        if let override, name.hasPrefix("js-boards-") {
            url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        } else {
            url = try #require(
                Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
                "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        }
        return try #require(try TrackerJSON.decode(Data(contentsOf: url)).objectValue, "\(name).json is no object")
    }

    /// A record as a row holds it (`{ substrate?, uri?, rkey, space?, value }`).
    /// An empty `uri` (the JS's "no uri") is kept empty, where `RepoRecord`'s
    /// reading would build one; a missing one is built from the DID.
    static func record(_ json: JSONValue?, collection: String) throws -> RepoRecord {
        let object = try #require(json?.objectValue, "a record row is no object")
        let record = try RepoRecord(persisted: object, defaultCollection: collection, did: did)
        guard object["uri"]?.stringValue == "" else { return record }
        return RepoRecord(uri: "", rkey: record.rkey, collection: record.collection, space: record.space, value: record.value)
    }

    static func tracker(_ json: JSONValue?) throws -> TrackerRef? {
        guard let json, !json.isNull else { return nil }
        return try record(json, collection: TrackerCollection.number.nsid)
    }

    static func records(_ json: JSONValue?, collection: String) throws -> [RepoRecord] {
        try (json?.arrayValue ?? []).map { try record($0, collection: collection) }
    }

    static func entries(_ json: JSONValue?) throws -> [EntryRef] {
        try records(json, collection: TrackerCollection.entry.nsid)
    }

    static func moment(_ json: JSONValue?) throws -> Date {
        try #require(JSDate.parse(json?.stringValue, cal: london), "no moment: \(String(describing: json))")
    }

    static func strings(_ json: JSONValue?) -> [String] {
        (json?.arrayValue ?? []).compactMap(\.stringValue)
    }

    /// A JSON number as a `Double`, nil for `null` or none.
    static func number(_ json: JSONValue?) -> Double? {
        json?.doubleValue
    }

    // MARK: The preview account

    /// One variant of a `preview-*` file: its snapshot, the device's
    /// settings of each check-in, and its moment.
    struct Preview {
        var snapshot: StoreSnapshot
        var device: [String: CheckinDevice]
        var now: Date

        var trackers: [TrackerRef] { snapshot.trackers ?? [] }
        var entriesByTracker: [String: [EntryRef]] { snapshot.entriesByTracker ?? [:] }

        func tracker(_ name: String) throws -> TrackerRef {
            try #require(trackers.first { $0.tracker.name == name }, "no tracker \(name)")
        }

        func entries(_ name: String) throws -> [EntryRef] {
            entriesByTracker[try tracker(name).uri] ?? []
        }
    }

    static func preview(_ file: String, variant: String = "artboard") throws -> Preview {
        let root = try load(file)
        let held = try #require(root["variants"]?.objectValue?[variant]?.objectValue, "\(file) has no \(variant)")
        let account = try #require(held["did"]?.stringValue)
        let decoder = JSONDecoder()
        decoder.userInfo[.trackerDid] = account
        let snapshot = try decoder.decode(StoreSnapshot.self, from: try TrackerJSON.encode(held["snapshot"] ?? .object([:])))
        var device: [String: CheckinDevice] = [:]
        for (id, settings) in held["device"]?.objectValue?["settings"]?.objectValue ?? [:] {
            device[id] = CheckinDevice(json: settings)
        }
        let now = try #require(JSDate.parse(held["now"]?.stringValue, cal: utc))
        return Preview(snapshot: snapshot, device: device, now: now)
    }
}
