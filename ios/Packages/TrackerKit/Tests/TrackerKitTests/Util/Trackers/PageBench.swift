// What the tracker page's suites share (docs/ios/port/05-utils-trackers.md
// §5.5): `scripts/check-trackers.mjs`'s fixture (`Fixtures/preview-utc-…`,
// Sunday 18 October 2026, 20:20 UTC), its trackers by name, and a reader that
// passes the calendar, the locale and the viewer to each call as the screens
// do. A helper, not a suite.

import Foundation
import Testing
@testable import TrackerKit

/// One variant of the preview account, as the store holds it.
struct PageAccount: Sendable {
    let trackers: [TrackerRef]
    let entriesByTracker: [String: [EntryRef]]
    let checkins: [CheckinDef]
    let config: CheckinsValue?
    let records: [OccurrenceRecord]
    let folders: [FolderRef]
    /// This device's times and reminders, by check-in.
    let devices: [String: CheckinDevice]

    /// check-trackers' `T(name)`.
    func t(_ name: String) throws -> TrackerRef {
        try #require(trackers.first { $0.value["name"] == .string(name) }, "no tracker named \(name)")
    }
    /// check-trackers' `E(name)`.
    func e(_ name: String) throws -> [EntryRef] { try entriesByTracker[t(name).uri] ?? [] }
    /// check-trackers' `ctx`.
    var context: ProjectContext { ProjectContext(trackers: trackers, entriesByTracker: entriesByTracker) }

    static func load(_ variant: String) throws -> PageAccount {
        let file = try #require(Self.file)
        let v = try #require(file["variants"]?.objectValue?[variant]?.objectValue, "no variant \(variant)")
        let snapshot = try #require(v["snapshot"]?.objectValue)
        let did = try #require(v["did"]?.stringValue)
        func records(_ list: JSONValue?, _ collection: String) throws -> [RepoRecord] {
            try (list?.arrayValue ?? []).map {
                try RepoRecord(persisted: $0.objectValue ?? [:], defaultCollection: collection, did: did)
            }
        }
        let config = (snapshot["checkins"]?.objectValue?["value"]?.objectValue).map(CheckinsValue.init(raw:))
        let settings = v["device"]?.objectValue?["settings"]?.objectValue ?? [:]
        return try PageAccount(
            trackers: records(snapshot["trackers"], "to.atpota.tracker.number"),
            entriesByTracker: (snapshot["entriesByTracker"]?.objectValue ?? [:])
                .mapValues { try records($0, "to.atpota.tracker.entry") },
            checkins: config?.checkins ?? [], config: config,
            records: records(snapshot["checkinRecords"], "to.atpota.tracker.checkin").map(OccurrenceRecord.init),
            folders: records(snapshot["folders"], "to.atpota.tracker.folder"),
            devices: settings.mapValues { try JSONDecoder().decode(CheckinDevice.self, from: JSONEncoder().encode($0)) })
    }

    private static let file: JSONObject? = (try? TrackerJSON.decode(Fixtures.data("preview-utc-2026-10-18T2020.json")))?.objectValue
}

/// The page, read on one day by one person.
struct PageBench {
    static let me = "did:plc:me"
    static let en = Locale(identifier: "en_US")
    static let utc = JSCalendar(timeZone: TimeZone(identifier: "UTC")!)
    static let metric = PageBench()
    static let imperial = PageBench(viewer: UnitsViewer(system: .imperial, did: me))
    /// Someone else, on metric.
    static let theirs = PageBench(viewer: UnitsViewer(system: .metric, did: "did:plc:them"))

    var viewer = UnitsViewer(system: .metric, did: me)
    var now = utc.make(2026, 9, 18, 20, 20)
    var cal = utc
    var locale = en

    func at(_ now: Date) -> PageBench {
        var bench = self
        bench.now = now
        return bench
    }

    // MARK: Records

    static func record(_ substrate: String, _ rkey: String, _ value: JSONObject, did: String = "did:plc:x") -> TrackerRef {
        TrackerRef(uri: "at://\(did)/to.atpota.tracker.\(substrate)/\(rkey)", rkey: rkey,
                   collection: "to.atpota.tracker.\(substrate)", value: value)
    }
    static func entry(_ value: JSONObject, rkey: String = "e") -> EntryRef {
        EntryRef(uri: "at://\(me)/to.atpota.tracker.entry/\(rkey)", rkey: rkey, collection: "to.atpota.tracker.entry", value: value)
    }
    static func day(_ date: String, _ value: Int) -> EntryRef { entry(["date": .string(date), "value": .int(value)], rkey: date) }

    /// check-trackers' `mRun`: a Run in metres, 20 km a week.
    static func mRun(_ extra: JSONObject = [:]) -> TrackerRef {
        record("number", "run", ([
            "name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3,
            "goal": ["type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase",
                     "targetValue": 20_000_000, "period": "week", "scope": "current", "cadence": ["frequency": "weekly"]],
        ] as JSONObject).merging(extra) { $1 }, did: me)
    }
    /// check-library's `BOOKS` and `FILMS`: a number tracker kept in its app.
    static func library(_ id: String, _ name: String, _ extra: JSONObject = [:]) throws -> TrackerRef {
        var connection = try #require(Library.libraryConnection(id))
        connection["connectedAt"] = "2026-12-01T10:00:00Z"
        return record("number", id, (["name": .string(name), "inputMethod": "value", "connection": .object(connection)] as JSONObject)
            .merging(extra) { $1 }, did: "did:plc:reader")
    }
    /// The fixture's entries with their stored figures `times` larger.
    static func scaled(_ entries: [EntryRef], by times: Int) -> [EntryRef] {
        entries.map { e in
            var e = e
            e.value["value"] = e.value["value"]?.intValue.map { .int($0 * times) }
            return e
        }
    }

    /// check-trackers' `m(basis, aggregation, period, extra)`.
    static func m(_ basis: String, _ aggregation: String, _ period: String, _ extra: JSONObject = [:]) -> MetricDef {
        MetricDef(raw: ([
            "key": .string("\(basis)-\(aggregation)-\(period)"), "label": "A metric", "basis": .string(basis),
            "aggregation": .string(aggregation), "period": .string(period),
        ] as JSONObject).merging(extra) { $1 })
    }

    // MARK: Workouts

    /// check-trackers' `wo(sport, name, extra, cols)`.
    static func workout(_ sport: String = "run", _ name: String = "Running", _ extra: JSONObject = [:],
                        columns: [String]? = nil) -> TrackerRef {
        let s = Workout.sportEntry(sport)
        return record("dataset", sport, ([
            "name": .string(name), "inputMethod": "form", "entryMode": "workout", "sport": .string(sport),
            "visibility": "public", "fields": .array(Workout.workoutColumns(s, keys: columns).map(JSONValue.object)),
            "metrics": .array(Workout.defaultMetrics(s).map(JSONValue.object)),
        ] as JSONObject).merging(extra) { $1 }, did: me)
    }

    /// check-trackers' `row(date, km, secs, more)`, its `n` the row's minute.
    static func row(_ n: Int, _ date: String, _ km: Double?, _ secs: Int?, _ more: KeyValuePairs<String, Int> = [:]) -> EntryRef {
        var fields: [JSONValue] = []
        if let km { fields.append(["key": "distance", "value": .int(Int(jsRound(km * 1_000_000)))]) }
        if let secs { fields.append(["key": "moving", "value": .int(secs)]) }
        for (key, value) in more { fields.append(["key": .string(key), "value": .int(value)]) }
        let minute = n < 10 ? "0\(n)" : "\(n)"
        return entry(["tracker": "x", "trackerKind": "dataset", "date": .string(date),
                      "createdAt": .string("\(date)T07:\(minute):00.000Z"), "fields": .array(fields)], rkey: "w0\(minute)")
    }

    /// Its eleven runs: nine in October (63.2 km), three this week (27.5 km),
    /// the longest in September, the fastest on the 3rd.
    static let runs: [EntryRef] = [
        row(1, "2026-09-20", 8, 2600), row(2, "2026-09-27", 21.1, 6600, ["hr": 151]), row(3, "2026-10-01", 4, 1320),
        row(4, "2026-10-03", 5, 1460), row(5, "2026-10-05", 12, 3720), row(6, "2026-10-10", 4.6, 1500),
        row(7, "2026-10-10", 3, 1000), row(8, "2026-10-11", 7.1, 2300), row(9, "2026-10-13", 10.2, 3130, ["hr": 148]),
        row(10, "2026-10-15", 7.3, 2190), row(11, "2026-10-17", 10, 3000, ["elevation": 84000]),
    ]
    /// A ride's two rows, and a swim's.
    static let rides = [row(1, "2026-10-13", 31.2, 3600, ["cadence": 88]), row(2, "2026-10-16", 40, 6000)]
    static let swims = [row(1, "2026-10-14", 1.5, 1680), row(2, "2026-10-16", 1, 1200)]
    /// A 40 km weekly distance reach, and 17.3 km toward it.
    static let reach = workout("run", "Running", ["goal": [
        "type": "reach", "basis": "field", "key": "distance", "aggregation": "sum", "direction": "increase",
        "targetValue": 40_000_000, "period": "week", "scope": "current", "cadence": ["frequency": "weekly"],
    ]])
    static let half = [row(1, "2026-10-13", 10, 3000), row(2, "2026-10-15", 7.3, 2190)]
    /// Three runs a week.
    static let three = workout("run", "Running", ["goal": [
        "type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3],
    ]])
    /// The distance column off, and its rows.
    static let timed = workout(columns: ["moving", "hr"])
    /// A private distance: its rows carry none until their parts are read.
    static let priv: TrackerRef = {
        var t = workout()
        t.value["fields"] = .array((t.value["fields"]?.arrayValue ?? []).map { f in
            guard var o = f.objectValue, o["key"] == "distance" else { return f }
            o["visibility"] = "private"
            return .object(o)
        })
        return t
    }()
    static let undistanced = runs.map { e in
        var e = e
        e.value["fields"] = .array((e.value["fields"]?.arrayValue ?? []).filter { $0.objectValue?["key"] != "distance" })
        return e
    }
    /// A row joined to its part, which holds `fields` (and a route).
    static func joined(_ e: EntryRef, part: JSONObject) -> EntryRef {
        var e = e
        e.part = JoinedPart(uri: "at://\(me)/space/to.atpota.tracker.personal/self/\(me)/to.atpota.tracker.entryPart/\(e.rkey)",
                            rkey: e.rkey, space: nil, value: part, entryFields: e.value["fields"]?.arrayValue)
        return e
    }
    /// The parts read this session.
    static let read = ProjectContext(trackers: [], entriesByTracker: [:], partsState: PartsState(read: true, reachable: true))

    // MARK: The page

    func week(_ t: TrackerRef, _ entries: [EntryRef], offset: Int = 0, _ context: ProjectContext? = nil) -> WorkoutWeek? {
        TrackerPage.workoutWeek(t, entries, now: now, cal: cal, locale: locale, weekOffset: offset, context: context, viewer: viewer)
    }
    func rowWords(_ t: TrackerRef, _ entries: [EntryRef], _ context: ProjectContext? = nil) -> String? {
        TrackerPage.workoutRowWords(t, entries, now: now, cal: cal, locale: locale, context: context, viewer: viewer)
    }
    func spec(_ t: TrackerRef, _ entries: [EntryRef]?, _ place: FigureWhere = .head, running: RunningClock? = nil,
              _ context: ProjectContext? = nil) -> [FigureSpec]? {
        TrackerPage.figureSpec(t, entries, now: now, cal: cal, locale: locale, where: place, running: running,
                               context: context, viewer: viewer)
    }
    func tiles(_ t: TrackerRef, _ entries: [EntryRef]?, live: LiveSession? = nil, skip: [FigureSpec]? = nil,
               hide: ((MetricDef) -> Bool)? = nil, wait: ((MetricDef) -> Bool)? = nil,
               unavailable: ((MetricDef) -> Bool)? = nil) -> [MetricTile] {
        TrackerPage.metricTiles(t, entries, now: now, cal: cal, locale: locale, live: live, skip: skip, hide: hide, wait: wait,
                                unavailable: unavailable, viewer: viewer)
    }
    /// The page's own: less what the head prints.
    func pageTiles(_ t: TrackerRef, _ entries: [EntryRef]) -> [MetricTile] { tiles(t, entries, skip: spec(t, entries)) }
    func best(_ t: TrackerRef, _ entries: [EntryRef], _ tiles: [MetricTile] = [], _ context: ProjectContext? = nil) -> String {
        TrackerPage.workoutBestRows(t, entries, tiles: tiles, context: context, cal: cal, locale: locale, viewer: viewer)
            .map { "\($0.label) \($0.value) (\($0.meta))" }.joined(separator: " / ")
    }
    func formBests(_ t: TrackerRef, _ entries: [EntryRef], _ tiles: [MetricTile] = []) -> [String] {
        TrackerPage.formBests(t, entries, tiles, cal: cal, locale: locale, viewer: viewer)
    }
    func hero(_ t: TrackerRef, _ entries: [EntryRef], _ context: ProjectContext? = nil, live: Int = 0) -> HeroModel {
        TrackerPage.heroModel(t, entries, now: now, cal: cal, locale: locale, context: context, liveSeconds: live, viewer: viewer)
    }
    /// The head as the bench prints it: `label|value|unit|note`, "null" for no
    /// figure.
    func head(_ t: TrackerRef, _ entries: [EntryRef], _ context: ProjectContext? = nil) -> String {
        let h = hero(t, entries, context)
        return [h.label, h.value ?? "null", h.unit, h.note].joined(separator: "|")
    }
    func month(_ t: TrackerRef, _ entries: [EntryRef], _ anchor: Date? = nil, withoutTotal: Bool = false,
               context: ProjectContext? = nil) -> MonthModel {
        TrackerPage.monthModel(t, entries, anchor: anchor ?? now, now: now, cal: cal, locale: locale,
                               withoutTotal: withoutTotal, context: context, viewer: viewer)
    }
    func stats(_ t: TrackerRef, _ entries: [EntryRef]) -> [StatRow] {
        TrackerPage.weekStats(t, entries, now: now, cal: cal, locale: locale, viewer: viewer)
    }
    func history(_ t: TrackerRef, _ entries: [EntryRef], _ limit: Int = .max) -> [HistoryItem] {
        TrackerPage.historyItems(t, entries, now: now, limit: limit, cal: cal, locale: locale, viewer: viewer)
    }
    func latest(_ t: TrackerRef, _ entries: [EntryRef]) -> LatestRoute? {
        TrackerPage.latestRoute(t, entries, now: now, cal: cal, locale: locale, viewer: viewer)
    }
    func foot(_ t: TrackerRef, _ entries: [EntryRef], running: RunningClock? = nil, _ context: ProjectContext? = nil,
              device: HealthDeviceEntry? = nil) -> PageFoot {
        TrackerPage.mainAction(t, entries, running: running, device: device, now: now, cal: cal, locale: locale,
                               context: context, viewer: viewer)
    }

    // MARK: The log sheet

    func plan(_ t: TrackerRef, _ entries: [EntryRef], _ date: String? = "2026-10-18", edit: Bool = false) -> AmountPlan {
        TrackerPageLog.amountPlan(t, entries, date: date, now: now, edit: edit, cal: cal, locale: locale, viewer: viewer)
    }
    func write(_ t: TrackerRef, _ plan: AmountPlan, _ real: Double, _ date: String = "2026-10-18", note: String = "",
               seededNote: Bool = false) -> TrackerPageLog.Write? {
        TrackerPageLog.numberWrite(t, plan, date: date, real: real, note: note, seededNote: seededNote, viewer: viewer)
    }
    func label(_ kind: LogKind, _ args: LogLabelArgs) -> String {
        TrackerPageLog.logLabel(kind, args, locale: locale, viewer: viewer)
    }
    func sheet(_ t: TrackerRef, _ entries: [EntryRef], edit: Bool = false, _ context: ProjectContext? = nil)
        -> (title: String, description: String) {
        TrackerPageLog.sheetHeading(t, entries, now: now, edit: edit, cal: cal, locale: locale, context: context, viewer: viewer)
    }
    /// The picks as the bench prints them: "5 km, 5.9 km (reaches 20), 10 km".
    static func said(_ picks: [AmountPick]) -> String {
        picks.map { $0.label + ($0.sub.map { " (\($0))" } ?? "") }.joined(separator: ", ")
    }
}

// MARK: - The board's tiles and rows (05 §5.9)

extension PageBench {
    func tile(_ t: TrackerRef, _ entries: [EntryRef], week: Int = 0, _ context: ProjectContext? = nil, live: Int? = nil,
              device: HealthDeviceEntry? = nil) -> TileModel {
        BoardTiles.tileModel(t, entries, now: now, weekOffset: week, ctx: context, liveSeconds: live, device: device, viewer: viewer,
                             cal: cal, locale: locale)
    }
    func row(_ t: TrackerRef, _ entries: [EntryRef], _ context: ProjectContext? = nil, running: RunningClock? = nil, live: Int? = nil,
             device: HealthDeviceEntry? = nil) -> String {
        BoardTiles.rowReading(t, entries, now: now, ctx: context, running: running, liveSeconds: live, device: device, viewer: viewer,
                              cal: cal, locale: locale)
    }
    func lines(_ t: TrackerRef, _ entries: [EntryRef]?, running: RunningClock? = nil, live: Int = 0, max: Int = 3,
               wait: ((MetricDef) -> Bool)? = nil) -> TrackerRowDetails? {
        BoardTiles.metricLines(t, entries, now: now, cal: cal, locale: locale, running: running, liveSeconds: live, max: max, wait: wait,
                               viewer: viewer)
    }
}

extension TileModel {
    /// "14.1 of 20 km".
    var figure: String { "\(value) \(unit)" }
    var bars: TileBars? { if case .bars(let bars)? = chart { bars } else { nil } }
    /// The last day's rows: when, the rows, their route.
    var session: (when: String, rows: [String], route: RouteDrawing?)? {
        if case .session(let when, let rows, let route)? = chart { (when, rows, route) } else { nil }
    }
}
