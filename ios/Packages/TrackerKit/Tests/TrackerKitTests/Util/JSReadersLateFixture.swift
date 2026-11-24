import Foundation
import Testing
import TrackerKit

/// Reads the `js-readers-late-*.json` fixtures: cases and what the web's own
/// trackerSettings.js, exportData.js and homeLetGo.js answered for them,
/// written by `ios/Tools/trackerkit-data/readers-late.mjs`
/// (Fixtures/README.md). Not a suite; TrackerSettingsTests, ExportDataTests
/// and HomeLetGoTests run every row, with `Mismatches`.
enum JSReadersLateFixture {
    private typealias F = JSAnalyticsFixture

    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`readers-late.mjs#build`). The committed files
    /// are a few hundred rows a function; this is how thousands are compared
    /// without committing them.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_READERS_LATE_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    /// Whether the fixtures are the committed ones, whose row counts a suite
    /// pins.
    static var committed: Bool { override == nil }

    static let did = "did:plc:test"
    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London") ?? .gmt)
    static let enUS = Locale(identifier: "en_US")

    /// The fixture `name`, as one JSON object.
    static func load(_ name: String) throws -> JSONObject {
        let url: URL
        if let override {
            url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        } else {
            url = try #require(
                Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
                "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        }
        return try F.object(try TrackerJSON.decode(Data(contentsOf: url)))
    }

    /// A tracker as a row holds it (`{ substrate, uri, rkey, space?, value }`).
    static func tracker(_ json: JSONValue?) throws -> TrackerRef {
        try RepoRecord(persisted: try F.object(json), defaultCollection: TrackerCollection.number.nsid, did: did)
    }

    /// Entries as a row holds them (`{ rkey, value }`), in this account.
    static func entries(_ json: JSONValue?) throws -> [EntryRef] {
        try F.entries(json)
    }

    /// A project's context as a row holds it (`{ trackers, entriesByTracker,
    /// now? }`).
    static func context(_ json: JSONValue?) throws -> ProjectContext? {
        guard let object = json?.objectValue else { return nil }
        let trackers = try F.list(object["trackers"]).map(tracker)
        var byTracker: [String: [EntryRef]] = [:]
        for (uri, list) in try F.object(object["entriesByTracker"]) { byTracker[uri] = try entries(list) }
        let now = try object["now"].map { try F.string($0) }.flatMap { JSDate.parse($0, cal: london) }
        return ProjectContext(trackers: trackers, entriesByTracker: byTracker, now: now)
    }

    /// An ISO instant of a row.
    static func instant(_ json: JSONValue?) throws -> Date {
        try #require(JSDate.parse(try F.string(json), cal: london), "\(String(describing: json)) is no instant")
    }

    /// A number as the fixtures spell it (`F.num`) written for comparing as
    /// text: its bits, or `-` for none.
    static func spelled(_ json: JSONValue?) throws -> String {
        F.text(try F.num(json))
    }

    /// A JSON value as the text it is written as, keys sorted. `JSONValue`'s
    /// `==` is Swift's, which calls two spellings of one character the same
    /// string; the JS tells them apart, and so does this.
    static func written(_ value: JSONValue?) -> String {
        guard let value else { return "undefined" }
        return (try? TrackerJSON.encode(value)).map { String(decoding: $0, as: UTF8.self) } ?? "not JSON: \(value)"
    }
}
