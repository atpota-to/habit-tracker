import Foundation
import Testing
@testable import TrackerKit

/// Reads the `js-checkin-setup*.json` and `js-reminders*.json` fixtures:
/// inputs and what the web's own checkinSetup.js, reminders.js and
/// backend/lib/push-schedule.js answered for them, written by
/// `ios/Tools/trackerkit-data/time-setup-reminders.mjs` (Fixtures/README.md).
/// Not a suite; CheckinSetupTests, RemindersTests and PushScheduleParityTests
/// run every row.
enum JSSetupFixture {
    typealias F = JSAnalyticsFixture

    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)

    /// The fixture `name`. When `TRACKERKIT_SETUP_FIXTURES` names a folder
    /// that holds the file, it is read from there: a larger run of the same
    /// exporter, kept outside the repository (its `build`).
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

    static let larger = ProcessInfo.processInfo.environment["TRACKERKIT_SETUP_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    /// Says how many rows a suite compared, when the fixtures are a larger run.
    static func note(_ what: String, _ rows: Mismatches) {
        guard larger != nil else { return }
        print("larger run: \(what): \(rows.checked) comparisons")
    }

    static func calendar(_ fixture: JSONObject) throws -> JSCalendar {
        try calendar(zone: F.string(fixture["zone"]))
    }

    static func calendar(zone: String) throws -> JSCalendar {
        JSCalendar(timeZone: try #require(TimeZone(identifier: zone), "no time zone \(zone)"))
    }

    static func date(ms value: JSONValue?) throws -> Date {
        JSTime.date(ms: try F.number(value))
    }

    // MARK: - Inputs

    /// A check-in object, or nil for `null` and anything else.
    static func checkin(_ value: JSONValue?) -> CheckinDef? {
        value?.objectValue.map(CheckinDef.init(raw:))
    }

    /// A device's settings, or nil for `null` (the JS's `undefined` too).
    static func device(_ value: JSONValue?) -> CheckinDevice? {
        value.flatMap { CheckinDevice(json: $0) }
    }

    /// `{ substrate, uri, space?, value }` as a tracker.
    static func tracker(_ value: JSONValue?) throws -> TrackerRef {
        let o = try F.object(value)
        let uri = try F.string(o["uri"])
        return TrackerRef(uri: uri, rkey: SpaceURI.rkeyOf(uri) ?? "", collection: "to.atpota.tracker.\(try F.string(o["substrate"]))",
                          space: o["space"]?.stringValue, value: try F.object(o["value"]))
    }

    /// JS `new Map(list.map((t) => [t.uri, t]))`: the last of one URI wins.
    static func byUri(_ list: [TrackerRef]) -> [String: TrackerRef] {
        var out: [String: TrackerRef] = [:]
        for t in list { out[t.uri] = t }
        return out
    }

    /// A JS draft, field by field.
    static func draft(_ value: JSONValue?) throws -> CheckinDraft {
        let o = try F.object(value)
        var prompts: [String: String] = [:]
        for (uri, text) in o["prompts"]?.objectValue ?? [:] { prompts[uri] = try F.string(text) }
        let window = try F.object(o["window"])
        return CheckinDraft(
            name: try F.string(o["name"]), trackers: try strings(o["trackers"]), kind: try F.string(o["kind"]),
            times: try strings(o["times"]), spare: try F.list(o["spare"]).map { try F.bool($0) },
            timesCount: o["timesCount"]?.intValue, days: try F.list(o["days"]).map { try F.int($0) },
            draws: try F.int(o["draws"]), window: CheckinWindow(from: window["from"]?.stringValue, to: window["to"]?.stringValue),
            perPeriod: try F.int(o["perPeriod"]), period: try F.string(o["period"]), paused: try F.bool(o["paused"]),
            prompts: prompts, original: o["original"]?.objectValue.map(CheckinSchedule.init(raw:)))
    }

    static func strings(_ value: JSONValue?) throws -> [String] {
        try F.list(value).map { try F.string($0) }
    }

    /// A text, nil for `null` or a missing key.
    static func text(_ value: JSONValue?) -> String? {
        value?.stringValue
    }

    // MARK: - Outputs as JSON

    static func json(_ patch: DraftSlotPatch?) -> JSONValue {
        guard let patch else { return .null }
        return .object(["times": .array(patch.times.map(JSONValue.string)), "spare": .array(patch.spare.map(JSONValue.bool)),
                        "timesCount": patch.timesCount.map(JSONValue.int) ?? .null])
    }

    /// A draft as the JS's object, every field.
    static func json(_ d: CheckinDraft) -> JSONValue {
        .object([
            "name": .string(d.name), "trackers": .array(d.trackers.map(JSONValue.string)), "kind": .string(d.kind),
            "times": .array(d.times.map(JSONValue.string)), "spare": .array(d.spare.map(JSONValue.bool)),
            "timesCount": d.timesCount.map(JSONValue.int) ?? .null, "days": .array(d.days.map(JSONValue.int)), "draws": .int(d.draws),
            "window": json(d.window), "perPeriod": .int(d.perPeriod), "period": .string(d.period), "paused": .bool(d.paused),
            "prompts": .object(d.prompts.mapValues(JSONValue.string)), "original": d.original.map { .object($0.raw) } ?? .null,
        ])
    }

    static func json(_ device: DeviceFromDraft) -> JSONValue {
        guard device.touches else { return .object([:]) }
        let window = device.window.map { w in
            JSONValue.object(["from": w.from.map(JSONValue.string) ?? .null, "to": w.to.map(JSONValue.string) ?? .null])
        } ?? .null
        return .object(["times": device.times.map { .array($0.map(JSONValue.string)) } ?? .null, "window": window])
    }

    static func json(_ window: CheckinWindow?) -> JSONValue {
        guard let window else { return .null }
        return .object(["from": window.from.map(JSONValue.string) ?? .null, "to": window.to.map(JSONValue.string) ?? .null])
    }

    static func json(_ s: ReminderSchedule?) -> JSONValue {
        guard let s else { return .null }
        return .object([
            "checkinId": .string(s.checkinId), "name": .string(s.name), "kind": .string(s.kind), "count": .int(s.count),
            "days": .array(s.days.map(JSONValue.int)), "times": .array(s.times.map(JSONValue.string)), "window": json(s.window),
            "timezone": .string(s.timezone), "paused": .bool(s.paused), "pausedUntil": s.pausedUntil.map(JSONValue.string) ?? .null,
        ])
    }

    static func json(_ row: ReminderRow) -> JSONValue {
        .object(["state": .string(row.state), "checked": .bool(row.checked), "disabled": .bool(row.disabled),
                 "description": .string(row.description), "showPrivacy": .bool(row.showPrivacy)])
    }

    static func json(_ row: TrackerChoice) -> JSONValue {
        .object(["uri": .string(row.uri), "name": .string(row.name), "color": .string(row.color), "included": .bool(row.included),
                 "blocked": row.blocked.map { .string($0.rawValue) } ?? .null, "archived": .bool(row.archived),
                 "connected": .bool(row.connected), "why": .string(row.why)])
    }

    static func json(_ row: CheckinRow) -> JSONValue {
        .object(["id": row.id.map(JSONValue.string) ?? .null, "title": .string(row.title), "subtitle": .string(row.subtitle),
                 "paused": .bool(row.paused), "count": .int(row.count)])
    }

    static func json(_ phrase: DaysPhrase) -> JSONValue {
        .object(["lead": .string(phrase.lead), "tail": .string(phrase.tail), "every": .bool(phrase.every)])
    }

    /// The JS's answer with a missing key read as `null`, as JSON writes an
    /// `undefined` one (`id: undefined` is left out).
    static func filled(_ value: JSONValue?, _ keys: [String]) -> JSONValue {
        var o = value?.objectValue ?? [:]
        for key in keys where o[key] == nil { o[key] = .null }
        return .object(o)
    }
}
