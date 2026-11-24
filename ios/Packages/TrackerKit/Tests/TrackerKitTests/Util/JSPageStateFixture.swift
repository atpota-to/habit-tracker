import Foundation
import Testing
import TrackerKit

/// Reads the `js-page-state-*.json` fixtures: what the web's own
/// `useGameMatch`, `useCricketTurn`, `GameFoot`, `CricketBoard`,
/// `PhotoViewer`, `useTrackerClock` and `useArmedClock` did, step by step,
/// written by `ios/Tools/trackerkit-data/tracker-page-state.mjs`
/// (Fixtures/README.md). Not a suite; `GameMatchStateTests`,
/// `CricketTurnTests`, `PhotoViewerStateTests` and `ClockWordsTests` run
/// every row, with `Mismatches`.
enum JSPageStateFixture {
    private typealias F = JSAnalyticsFixture

    static let enUS = Locale(identifier: "en_US")

    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`tracker-page-state.mjs#build`).
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_PAGE_STATE_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    /// The fixture `name`, as one JSON object.
    static func load(_ name: String) throws -> JSONObject {
        var url = try #require(
            Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
            "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        if let override {
            let other = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
            if FileManager.default.fileExists(atPath: other.path) { url = other }
        }
        return try F.object(try TrackerJSON.decode(Data(contentsOf: url)))
    }

    /// Says how many rows a suite compared, when the fixtures are a larger
    /// run.
    static func note(_ what: String, _ rows: Mismatches) {
        guard override != nil else { return }
        print("larger run: \(what): \(rows.checked) comparisons")
    }

    // MARK: - Records

    /// A game tracker from `{ k, v }`.
    static func tracker(_ row: JSONValue?) throws -> TrackerRef {
        try JSGamesFixture.tracker(row)
    }

    /// An entry from `{ rkey, value }`; nil for `null`.
    static func entry(_ row: JSONValue?) throws -> EntryRef? {
        guard let row, !row.isNull else { return nil }
        let object = try F.object(row)
        return JSSmallFixture.record(.entry, rkey: try F.string(object["rkey"]), value: try F.object(object["value"]))
    }

    static func entries(_ list: JSONValue?) throws -> [EntryRef] {
        try F.list(list).compactMap { try entry($0) }
    }

    /// A toast as the fixture writes one, `{ message, type, ttl, action }`,
    /// or nil for `null`.
    static func toast(_ value: JSONValue?) throws -> ToastWords? {
        guard let value, !value.isNull else { return nil }
        let object = try F.object(value)
        let kind = try #require(ToastKind(rawValue: try F.string(object["type"])), "a toast type \(String(describing: object["type"]))")
        return ToastWords(try F.string(object["message"]), kind, ttl: .milliseconds(try F.int(object["ttl"])),
                          action: object["action"]?.stringValue)
    }

    /// A toast as one line, to compare with `Mismatches`.
    static func line(_ t: ToastWords?) -> String {
        guard let t else { return "none" }
        return "\(t.message) | \(t.kind.rawValue) | \(t.ttl) | \(t.action ?? "-")"
    }

    /// The JS's `{ ok }` answer: `ok` is false only for `{ ok: false }`.
    static func refused(_ answer: JSONValue?) -> Bool {
        answer?.objectValue?["ok"] == .bool(false)
    }
}
