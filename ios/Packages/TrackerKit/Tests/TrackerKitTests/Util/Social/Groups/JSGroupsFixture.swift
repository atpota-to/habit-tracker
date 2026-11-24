import Foundation
import Testing
import TrackerKit

/// Reads the `js-groups-*.json` fixtures: inputs and what the web's own
/// groups.js and challengeEdit.js answered for them, written by
/// `ios/Tools/trackerkit-data/groups.mjs` (Fixtures/README.md). Not a suite;
/// `GroupsTests` and `ChallengeEditTests` run every row, with `Mismatches`.
enum JSGroupsFixture {
    typealias F = JSAnalyticsFixture

    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London") ?? .gmt)
    static let auckland = JSCalendar(timeZone: TimeZone(identifier: "Pacific/Auckland") ?? .gmt)
    static let enUS = Locale(identifier: "en_US")
    static let enGB = Locale(identifier: "en_GB")

    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`groups.mjs#build`).
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_GROUPS_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    /// The fixture `name`, from the larger run's folder when it holds the
    /// file, else the committed one.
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

    /// Says how many rows a suite compared, when the fixtures are a larger run.
    static func note(_ what: String, _ rows: Mismatches) {
        guard override != nil else { return }
        print("larger run: \(what): \(rows.checked) comparisons")
    }

    /// A record as the exporter writes one, of the test account.
    static func record(_ value: JSONValue?, collection: String = TrackerCollection.number.nsid) throws -> RepoRecord {
        try RepoRecord(persisted: try F.object(value), defaultCollection: collection, did: "did:plc:alex")
    }

    /// A challenge's value (`null` or left out: none).
    static func challengeValue(_ value: JSONValue?) -> ChallengeValue? {
        value?.objectValue.map(ChallengeValue.init(raw:))
    }

    /// A challenge as `{ uri, value }`.
    static func challenge(_ value: JSONValue?) throws -> ChallengeRef {
        let o = try F.object(value)
        let uri = o["uri"]?.stringValue ?? ""
        return RepoRecord(uri: uri, rkey: SpaceURI.rkeyOf(uri) ?? "", collection: TrackerCollection.challenge.nsid,
                          value: o["value"]?.objectValue ?? [:])
    }

    /// Entries as `[{ value }]`.
    static func entries(_ value: JSONValue?) -> [EntryRef] {
        (value?.arrayValue ?? []).enumerated().map { i, e in
            RepoRecord(uri: "at://did:plc:alex/to.atpota.tracker.entry/e\(i)", rkey: "e\(i)", collection: TrackerCollection.entry.nsid,
                       value: e.objectValue?["value"]?.objectValue ?? [:])
        }
    }

    /// An instant, from whole milliseconds since 1970.
    static func instant(_ value: JSONValue?) throws -> Date {
        JSCoreFixture.date(ms: try F.int(value))
    }

    /// A status as the boards rows write one: `type`, and `current` and
    /// `target` as spelled figures, where a key left out is `undefined`
    /// (NaN to `Number(x)`) and `null` is JS null (nil here).
    static func status(_ value: JSONValue?) throws -> GoalStatus? {
        guard let o = value?.objectValue else { return nil }
        func figure(_ key: String) throws -> Double? {
            guard let x = o[key] else { return .nan }
            return try F.num(x)
        }
        return GoalStatus(type: o["type"]?.stringValue ?? "none", current: try figure("current"), target: try figure("target"),
                          indeterminate: o["indeterminate"]?.boolValue ?? false)
    }

    /// A board row (`{ id, current?, progress?, you?, status?: { current? } }`).
    static func rankedRow(_ value: JSONValue?) throws -> RankedRow {
        let o = try F.object(value)
        return RankedRow(id: try F.string(o["id"]), current: try F.num(o["current"]), progress: try F.num(o["progress"]),
                         you: o["you"]?.boolValue ?? false, statusCurrent: try F.num(o["status"]?.objectValue?["current"]))
    }

    /// A draft as the JS holds one, read the way the screen keeps it:
    /// `scale` through `jsNumber` (NaN as 0), the rest as they are.
    static func draft(_ value: JSONValue?) throws -> ChallengeDraft {
        let o = try F.object(value)
        let scale = jsNumber(o["scale"])
        return ChallengeDraft(
            source: o["source"]?.stringValue.flatMap(DraftSource.init(rawValue:)),
            trackerUri: o["trackerUri"]?.stringValue, kind: o["kind"]?.stringValue, unit: o["unit"]?.stringValue ?? "",
            scale: scale.isNaN ? 0 : scale, win: o["win"]?.stringValue, target: o["target"]?.stringValue ?? "",
            name: o["name"]?.stringValue ?? "", start: o["start"]?.stringValue ?? "", end: o["end"]?.stringValue ?? "",
            where: o["where"]?.stringValue.flatMap(DraftWhere.init(rawValue:)) ?? .public, group: o["group"]?.stringValue,
            groupName: o["groupName"]?.stringValue ?? "",
            invitees: (o["invitees"]?.arrayValue ?? []).map { p in
                Mention(did: p.objectValue?["did"]?.stringValue ?? "", handle: p.objectValue?["handle"]?.stringValue ?? "")
            },
            takePart: o["takePart"]?.boolValue ?? true)
    }

    /// A metric as the start rows write one.
    static func metric(_ value: JSONValue?) throws -> DraftMetric {
        let o = try F.object(value)
        return DraftMetric(substrate: try #require(o["substrate"]?.stringValue.flatMap(Substrate.init(rawValue:))),
                           inputMethod: o["inputMethod"]?.stringValue, unit: o["unit"]?.stringValue ?? "", scale: o["scale"]?.intValue ?? 0,
                           rating: o["rating"]?.objectValue.map(RatingDef.init(raw:)))
    }

    /// `[a, b, c]` as text, for a row compared as one line.
    static func line(_ values: [String?]) -> String {
        values.map { $0 ?? "null" }.joined(separator: " | ")
    }

    /// A JSON value as the text it is written as, keys sorted.
    static func written(_ value: JSONValue?) -> String {
        JSDraftsFixture.written(value)
    }

    /// Words that hold a date, made the same on both sides only where ICU
    /// versions write a date differently (`JSChallengesFixture.dateWords`);
    /// the rest, the code's own punctuation with it, compares exactly.
    static func dateWords(_ words: String) -> String {
        JSChallengesFixture.dateWords(words)
    }

    // MARK: - 06 §5.0's artboard values

    /// check-groups' account and moment: en-GB, London, NOW_FRIENDS.
    static let gb = DateWords(locale: enGB, cal: london)
    static let nowFriends = london.make(2026, 9, 18, 20, 20)
    static let previewDid = "did:plc:preview7harness7fixturez"

    /// A local wall time in London.
    static func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date {
        london.make(y, m - 1, d, h, mi)
    }

    static let autumnValue: JSONObject = [
        "name": "Autumn kilometres", "description": "Most km in October.", "substrate": "number",
        "goal": ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase"],
        "template": ["inputMethod": "value", "unit": "km", "scale": 1],
        "startDate": "2026-10-01T11:00:00.000Z", "endDate": "2026-10-31T12:00:00.000Z", "visibility": "public",
    ]
    static let readingValue: JSONObject = [
        "name": "Read every day", "description": "20 minutes a day in October.", "substrate": "time",
        "goal": ["type": "streak", "cadence": ["frequency": "daily"]],
        "template": ["inputMethod": "clock", "categories": ["Fiction", "Non-fiction"]],
        "startDate": "2026-10-01T11:00:00.000Z", "endDate": "2026-10-31T12:00:00.000Z", "visibility": "public",
    ]
    static let novemberValue: JSONObject = {
        var v = autumnValue
        v["name"] = "100 km in November"
        v["goal"] = ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase", "targetValue": 1000]
        v["startDate"] = "2026-11-01T12:00:00.000Z"
        v["endDate"] = "2026-11-30T12:00:00.000Z"
        return v
    }()

    static let autumn = RepoRecord(uri: "at://\(previewDid)/to.atpota.tracker.challenge/3mwkx7bkl22k2", rkey: "3mwkx7bkl22k2",
                                   collection: TrackerCollection.challenge.nsid, value: autumnValue)
    static let reading = RepoRecord(uri: "at://\(previewDid)/to.atpota.tracker.challenge/3mwigqe3t22k2", rkey: "3mwigqe3t22k2",
                                    collection: TrackerCollection.challenge.nsid, value: readingValue)
    static let november = RepoRecord(uri: "at://did:plc:someone/to.atpota.tracker.challenge/3nov", rkey: "3nov",
                                     collection: TrackerCollection.challenge.nsid, value: novemberValue)

    /// A challenge's value from its parts, for the computed vectors.
    static func value(_ raw: JSONObject) -> ChallengeValue {
        ChallengeValue(raw: raw)
    }

    /// The preview account at NOW_FRIENDS (`buildFixture(PREVIEW_DID, ARTBOARD_NOW)`).
    static func preview() throws -> JSBoardsFixture.Preview {
        try JSBoardsFixture.preview("preview-london-2026-10-18T2020")
    }
}
