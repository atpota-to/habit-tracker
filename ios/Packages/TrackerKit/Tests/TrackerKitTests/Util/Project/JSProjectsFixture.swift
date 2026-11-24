import Foundation
import Synchronization
import Testing
import TrackerKit

/// Reads the `js-projects-*.json` fixtures: inputs and what the web's own
/// `project.js`, `completions.js` and the number voices of `readings.js`
/// answered for them, written by `ios/Tools/trackerkit-data/projects.mjs`
/// (Fixtures/README.md). Not a suite; `ProjectTests`, `CompletionsTests`
/// and `ReadingsTests` run every row.
enum JSProjectsFixture {
    typealias F = JSAnalyticsFixture

    /// The fixture `name`, as one JSON value.
    ///
    /// When the environment names a folder in `TRACKERKIT_PROJECTS_FIXTURES`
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
        guard let folder = ProcessInfo.processInfo.environment["TRACKERKIT_PROJECTS_FIXTURES"], !folder.isEmpty else { return nil }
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

    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)

    // MARK: - Records

    /// A tracker of the test account.
    static func tracker(_ substrate: String, _ rkey: String, _ value: JSONObject) -> TrackerRef {
        let collection = "to.atpota.tracker.\(substrate)"
        return RepoRecord(uri: buildAtUri(did: "did:plc:test", collection: collection, rkey: rkey), rkey: rkey,
                          collection: collection, value: value)
    }

    /// A project of the test account holding `value`.
    static func project(_ value: JSONObject, rkey: String = "p0") -> TrackerRef {
        tracker("project", rkey, value)
    }

    /// Records in the persisted form (`RepoRecord(persisted:)`).
    static func records(_ value: JSONValue?) throws -> [TrackerRef] {
        try F.rows(value).map { try RepoRecord(persisted: $0, defaultCollection: "the.default", did: "did:plc:test") }
    }

    /// Entries by tracker URI, each list of `{ rkey, value }`.
    static func entriesByTracker(_ value: JSONValue?) throws -> [String: [EntryRef]] {
        var out: [String: [EntryRef]] = [:]
        for (uri, list) in try F.object(value) { out[uri] = try F.entries(list) }
        return out
    }

    /// check-tracker-models' account (`models-fixture.json`): its trackers,
    /// their entries, and its NOW (Saturday 19 September 2026, 14:32).
    static func models() throws -> (trackers: [TrackerRef], entries: [String: [EntryRef]], now: Date) {
        let models = try JSGoalsFixture.other("models-fixture")
        let (trackers, entries) = try JSGoalsFixture.account(models["trackers"], models["entriesByTracker"])
        let now = try #require(JSDate.parse(try F.string(models["now"]), cal: london))
        return (trackers, entries, now)
    }

    // MARK: - Logs

    /// The lines a `LogSink` was handed, for a test to read.
    final class Lines: Sendable {
        private let held = Mutex<[String]>([])

        var sink: LogSink {
            LogSink { [self] level, message in held.withLock { $0.append("\(level.rawValue): \(message)") } }
        }

        var all: [String] {
            held.withLock { $0 }
        }
    }
}
