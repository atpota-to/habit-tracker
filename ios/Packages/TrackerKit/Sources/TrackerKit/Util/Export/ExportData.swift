import Foundation

// utils/exportData.js (05 §1.23, §2.23, §3.3): the export. Your records
// already live in your own PDS; these serialize what the store holds into a
// file to keep: one tracker as a spreadsheet or as its raw records, and the
// whole account as one document. `downloadFile` is the app's (a `ShareLink`
// or `.fileExporter` over an `ExportFile`).
//
// A record's values are read raw and written as JS's `String(x)` writes
// them (a number as `jsNumberString`, a list joined by commas), so a cell
// holds what the web's does for the same record. Where this is narrower
// than the JS, on purpose (no record this app writes has any of it):
// - a list that is not a list (`fields`, `milestones`, `rounds`) is none,
//   where the JS throws or reads a string's length (`rounds` is the one the
//   JS reads without throwing: a string's length is kept);
// - a `null` among a project's steps is passed over, where the JS throws,
//   and a `null` among a row's cells is no cell;
// - a game's score is written with `Math.max(0, scale)` decimals as the JS
//   writes it, held to 0...100 (the JS throws a RangeError past 100).
//
// Key order (05 §2.23, 00 §3.1b): the documents are `OrderedJSON`, written
// as `JSON.stringify(doc, null, 2)` writes them. Their own keys are in the
// JS's order; a record is `{ substrate, uri, cid, rkey, space, value }`, the
// envelope the JS store holds (`cid` always, `null` until a load gives one;
// no `collection`, which the JS store does not hold and the URI names), and
// the keys inside a record's value, which the PDS returns in an order no
// Swift `JSONObject` keeps, are written in `OrderedJSON`'s order (sorted by
// code unit), as are the tracker URIs of `entriesByTracker`.
//
// No function here reads the clock (00 C-31): `now` is the caller's. The
// files have `async` forms that run off the caller's actor (`@concurrent`,
// 00 §6.1: export serialization), for the main actor to await: a whole
// account of 200 trackers and 50,000 entries took 2.5 s in a debug build.

/// A file to hand to the share sheet or the file exporter.
public struct ExportFile: Sendable, Hashable {
    public var name: String
    public var mime: String
    public var data: Data

    public init(name: String, mime: String, data: Data) {
        self.name = name
        self.mime = mime
        self.data = data
    }
}

public enum ExportData {
    /// `exportTrackerCsv`'s MIME type.
    public static let csvMime = "text/csv;charset=utf-8"
    /// The JSON downloads' MIME type.
    public static let jsonMime = "application/json"
    /// `exportAllJson`'s file name.
    public static let allFileName = "tracker-data.json"

    // MARK: - One tracker

    /// `trackerCsv`: one tracker as CSV, its columns shaped by substrate.
    ///
    /// Number is one row a day of real (unscaled) values; Time one row a
    /// session (whole seconds, as stored); List a text timeline; Dataset
    /// spreads its fields into a column each (each unscaled by its own
    /// field's scale); Game one row a match (who against, the result, both
    /// scores as real values from the rounds, the round count); Project
    /// lists its steps in the order they are drawn, a linked step's `done`
    /// derived from its tracker's goal (never stored) when `ctx` is given,
    /// judged at `ctx.now`, else at `now`. The `time` columns are the local
    /// clock time of `createdAt` in `cal`'s zone; the session columns are
    /// the stored strings as they are.
    ///
    /// A cell with `"`, `,` or a line feed is quoted, its `"` doubled.
    /// Lines are joined by `\n`, with none at the end.
    public static func trackerCsv(_ t: TrackerRef, _ entries: [EntryRef], ctx: ProjectContext? = nil, cal: JSCalendar,
                                  now: Date) -> String {
        let v = t.value
        var head: [JSONValue?]
        var rows: [[JSONValue?]]

        switch t.substrate {
        case .time?:
            head = ["date", "startedAt", "endedAt", "durationSeconds", "category", "note"]
            rows = entries.map { e in
                let ev = e.value
                return [ev["date"], or(ev["startedAt"], ev["createdAt"]), or(ev["endedAt"]), nullish(ev["value"]),
                        or(ev["choice"]), or(ev["note"])]
            }
        case .list?:
            head = ["date", "time", "title", "text", "choice"]
            rows = entries.map { e in
                let ev = e.value
                return [ev["date"], .string(localTime(ev["createdAt"], cal: cal)), or(ev["title"]), or(ev["note"]), or(ev["choice"])]
            }
        case .dataset?:
            let fields = (v["fields"]?.arrayValue ?? []).compactMap(\.objectValue)
            let keys = fields.map { $0["key"] }
            // Object.fromEntries(fields.map((f) => [f.key, f.scale || 0])): by
            // the key's text, a later field winning.
            var scaleByKey = JSStringMap<Int>()
            for f in fields { scaleByKey.set(jsString(f["key"]), Scale.clamp(f["scale"])) }
            head = [.string("date"), .string("time")] + keys + [.string("note")]
            rows = entries.map { e in
                let ev = e.value
                var byKey = JSStringMap<JSONObject>()
                for fv in (ev["fields"]?.arrayValue ?? []).compactMap(\.objectValue) { byKey.set(jsString(fv["key"]), fv) }
                let cells: [JSONValue?] = keys.map { k in
                    let name = jsString(k)
                    guard let fv = byKey[name] else { return .string("") }
                    if let value = fv["value"], !value.isNull {
                        return .double(fromStored(jsNumber(value), scale: scaleByKey[name] ?? 0))
                    }
                    return nullish(fv["text"], else: nullish(fv["choice"]))
                }
                return [ev["date"], .string(localTime(ev["createdAt"], cal: cal))] + cells + [or(ev["note"])]
            }
        case .game?:
            let cricket = v["entryMode"] == "cricket"
            let scoring = v["scoring"]?.objectValue
            let rule = scoring.map(ScoringRule.init(raw:))
            let scale = GameModel.scoreScale(t)
            let digits = scoreDigits(v)
            let versus = v["format"] != "solo"
            let counts = jsTruthy(scoring?["key"]) || scoring?["aggregation"] == "count"
            func real(_ n: Double?) -> JSONValue {
                // n == null || !Number.isFinite(n) ? '' : Number(n.toFixed(Math.max(0, scale)))
                guard let n, n.isFinite else { return .string("") }
                return .double(jsStringToNumber(jsToFixed(n, digits)))
            }
            head = ["date", "startedAt", "endedAt", "opponent", "result", "score", "opponentScore", "rounds", "note"]
            rows = entries.map { e in
                let ev = e.value
                var mine: Double?
                var opp: Double?
                if cricket {
                    let cs = Cricket.state(e.entry)
                    mine = cs.mine.points
                    opp = versus ? cs.opp.points : nil
                } else if counts {
                    mine = GameAnalytics.sessionTotal(e.entry, scoring: rule, side: .mine, scale: scale)
                    opp = versus ? GameAnalytics.sessionTotal(e.entry, scoring: rule, side: .opp, scale: scale) : nil
                }
                return [ev["date"], or(ev["startedAt"], ev["createdAt"]), or(ev["endedAt"]), or(ev["opponent"]), or(ev["result"]),
                        real(mine), real(opp), roundCount(ev["rounds"]), or(ev["note"])]
            }
        case .project?:
            head = ["title", "done", "linkedTrackerUri"]
            // A linked step stores no `done` (the store strips it): read it as the page does.
            if let ctx {
                let steps = ProjectModel(cal: cal).resolveMilestones(t, trackers: ctx.trackers, entriesByTracker: ctx.entriesByTracker,
                                                                     now: ctx.now ?? now)
                rows = ProjectModel.stepsInOrder(steps).map { m in
                    [or(m.milestone.raw["title"]), .string(m.done ? "true" : ""), or(m.milestone.raw["trackerUri"])]
                }
            } else {
                rows = ProjectModel.stepsInOrder(ProjectModel.steps(of: t)).map { m in
                    [or(m.raw["title"]), .string(jsTruthy(m.raw["done"]) ? "true" : ""), or(m.raw["trackerUri"])]
                }
            }
        case .number?, nil:
            let scale = Scale.clamp(v["scale"])
            head = ["date", "value", "unit", "note", "auto", "backfill"]
            rows = entries.map { e in
                let ev = e.value
                // fromStored(ev.value || 0, scale)
                let stored = jsTruthy(ev["value"]) ? jsNumber(ev["value"]) : 0
                return [ev["date"], .double(fromStored(stored, scale: scale)), or(v["unit"]), or(ev["note"]),
                        .string(jsTruthy(ev["auto"]) ? "true" : ""), .string(jsTruthy(ev["backfill"]) ? "true" : "")]
            }
        }

        return ([head] + rows).map { $0.map(csvCell).joined(separator: ",") }.joined(separator: "\n")
    }

    /// `exportTrackerCsv`'s file: `<slug>.csv`, `text/csv;charset=utf-8`.
    public static func trackerCsvFile(_ t: TrackerRef, _ entries: [EntryRef], ctx: ProjectContext? = nil, cal: JSCalendar,
                                      now: Date) -> ExportFile {
        csvFile(t, entries, ctx: ctx, cal: cal, now: now)
    }

    /// `trackerCsvFile`, off the caller's actor (00 §6.1).
    @concurrent
    public static func trackerCsvFile(_ t: TrackerRef, _ entries: [EntryRef], ctx: ProjectContext? = nil, cal: JSCalendar,
                                      now: Date) async -> ExportFile {
        csvFile(t, entries, ctx: ctx, cal: cal, now: now)
    }

    private static func csvFile(_ t: TrackerRef, _ entries: [EntryRef], ctx: ProjectContext?, cal: JSCalendar, now: Date) -> ExportFile {
        ExportFile(name: "\(slug(t.value["name"])).csv", mime: csvMime,
                   data: Data(trackerCsv(t, entries, ctx: ctx, cal: cal, now: now).utf8))
    }

    /// `exportTrackerJson`'s document: the raw records (tracker and
    /// entries) as they live in the PDS, `{ exportedAt, tracker: { uri,
    /// value }, entries: [{ rkey, value }] }`. The app takes the file
    /// (`trackerJsonFile`, 00 §5).
    static func trackerJson(_ t: TrackerRef, _ entries: [EntryRef], now: Date) -> OrderedJSON {
        .object([
            .init("exportedAt", .string(ISOTime.string(now))),
            .init("tracker", .object([.init("uri", .string(t.uri)), .init("value", OrderedJSON(.object(t.value)))])),
            .init("entries", .array(entries.map { e in
                .object([.init("rkey", .string(e.rkey)), .init("value", OrderedJSON(.object(e.value)))])
            })),
        ])
    }

    /// `exportTrackerJson`'s file: `<slug>.json`, `application/json`, with a
    /// 2-space indent.
    public static func trackerJsonFile(_ t: TrackerRef, _ entries: [EntryRef], now: Date) -> ExportFile {
        jsonFile(t, entries, now: now)
    }

    /// `trackerJsonFile`, off the caller's actor (00 §6.1).
    @concurrent
    public static func trackerJsonFile(_ t: TrackerRef, _ entries: [EntryRef], now: Date) async -> ExportFile {
        jsonFile(t, entries, now: now)
    }

    private static func jsonFile(_ t: TrackerRef, _ entries: [EntryRef], now: Date) -> ExportFile {
        ExportFile(name: "\(slug(t.value["name"])).json", mime: jsonMime,
                   data: Data(trackerJson(t, entries, now: now).stringify(indent: 2).utf8))
    }

    // MARK: - The whole account

    /// `exportDocument`: everything the store holds about the account, as
    /// one document, its 18 keys in the JS's order: `exportedAt`, the
    /// lists (an empty one for a slice the snapshot lacks), the singletons
    /// and the running clock (`null` for none; the clock with all four of
    /// its keys), the check-in setup and every occurrence record. This
    /// device's check-in times, windows and Later are not account data and
    /// are not in it (D-1), and neither is the snapshot's `known`.
    public static func exportDocument(_ state: StoreSnapshot, now: Date) -> OrderedJSON {
        func list(_ rows: [RepoRecord]?) -> OrderedJSON {
            .array((rows ?? []).map(record))
        }
        func one(_ row: RepoRecord?) -> OrderedJSON {
            row.map(record) ?? .null
        }
        // The tracker URIs in OrderedJSON's order (by code unit), each list as `record` writes it.
        let lists = state.entriesByTracker ?? [:]
        let byTracker = OrderedJSON.object(lists.keys.sorted(by: OrderedJSON.keyPrecedes).map { .init($0, list(lists[$0])) })
        return .object([
            .init("exportedAt", .string(ISOTime.string(now))),
            .init("trackers", list(state.trackers)),
            .init("entriesByTracker", byTracker),
            .init("folders", list(state.folders)),
            .init("challenges", list(state.challenges)),
            .init("participations", list(state.participations)),
            .init("follows", list(state.follows)),
            .init("likes", list(state.likes)),
            .init("blocks", list(state.blocks)),
            .init("dashboards", list(state.dashboards)),
            .init("widgets", list(state.widgets)),
            .init("preferences", one(state.preferences)),
            .init("profile", one(state.profile)),
            .init("progress", one(state.progress)),
            .init("referral", one(state.referral)),
            .init("runningTimer", state.runningTimer.map(clock) ?? .null),
            .init("checkins", one(state.checkins)),
            .init("checkinRecords", list(state.checkinRecords)),
        ])
    }

    /// `exportAllJson`'s file: `tracker-data.json`, `application/json`, the
    /// document with a 2-space indent.
    public static func exportAllFile(_ state: StoreSnapshot, now: Date) -> ExportFile {
        allFile(state, now: now)
    }

    /// `exportAllFile`, off the caller's actor (00 §6.1): Your data and the
    /// export intent await this one.
    @concurrent
    public static func exportAllFile(_ state: StoreSnapshot, now: Date) async -> ExportFile {
        allFile(state, now: now)
    }

    private static func allFile(_ state: StoreSnapshot, now: Date) -> ExportFile {
        ExportFile(name: allFileName, mime: jsonMime, data: Data(exportDocument(state, now: now).stringify(indent: 2).utf8))
    }

    // MARK: - Pieces

    /// A record as the JS store holds it (trackerService.js's loads,
    /// spaceService.js's, the store's optimistic records), its keys in that
    /// order: `substrate` (a tracker's), `uri`, `cid` (`null` until a load
    /// gives one: the JS store writes the key on every record), `rkey`,
    /// `space` (when it is in one), `value`. The collection `RepoRecord`
    /// keeps is not written: the JS store holds none (the URI names it).
    static func record(_ r: RepoRecord) -> OrderedJSON {
        var members: [OrderedJSON.Member] = []
        if let substrate = r.substrate { members.append(.init("substrate", .string(substrate.rawValue))) }
        members.append(.init("uri", .string(r.uri)))
        members.append(.init("cid", r.cid.map { .string($0) } ?? .null))
        members.append(.init("rkey", .string(r.rkey)))
        if let space = r.space { members.append(.init("space", .string(space))) }
        members.append(.init("value", OrderedJSON(.object(r.value))))
        return .object(members)
    }

    /// The running clock as the store holds it: `{ trackerUri, startedAt,
    /// category, note }`, a nil as `null` (`RunningClock.json`, in order).
    static func clock(_ c: RunningClock) -> OrderedJSON {
        let json = c.json
        return .object(["trackerUri", "startedAt", "category", "note"].map { .init($0, OrderedJSON(json[$0] ?? .null)) })
    }

    /// `slug`: a file name from a tracker's name. Lowered, every run of
    /// anything but ASCII letters and digits a `-`, none at either end, at
    /// most 60 characters; `tracker` for a blank or symbol-only name.
    static func slug(_ name: JSONValue?) -> String {
        let lowered = JSText.lowercased(jsTruthyText(name) ?? "tracker")
        var out = ""
        var dash = false
        for unit in lowered.utf16 {
            if (unit >= 0x61 && unit <= 0x7A) || (unit >= 0x30 && unit <= 0x39) {
                if dash, !out.isEmpty { out.append("-") }
                dash = false
                out.unicodeScalars.append(Unicode.Scalar(UInt8(unit)))
            } else {
                dash = true
            }
        }
        // .replace(/^-+|-+$/g, '') is done above (no dash is written before the
        // first letter or after the last); then .slice(0, 60) || 'tracker'.
        let cut = String(out.prefix(60))
        return cut.isEmpty ? "tracker" : cut
    }

    /// `csvCell`: a value as `String(v)` writes it (nothing for none or a
    /// JSON `null`), quoted when it holds `"`, `,` or a line feed (not a
    /// carriage return), its `"` doubled.
    static func csvCell(_ v: JSONValue?) -> String {
        guard let v, !v.isNull else { return "" }
        let s = jsString(v)
        guard s.utf8.contains(where: { $0 == UInt8(ascii: "\"") || $0 == UInt8(ascii: ",") || $0 == UInt8(ascii: "\n") }) else {
            return s
        }
        // s.replace(/"/g, '""'), scalar by scalar: Foundation's search would
        // not see a `"` that a combining mark follows.
        var out = String.UnicodeScalarView()
        out.append("\"")
        for scalar in s.unicodeScalars {
            out.append(scalar)
            if scalar == "\"" { out.append("\"") }
        }
        out.append("\"")
        return String(out)
    }

    /// `localTime`: the local wall-clock time (`HH:mm:ss`, in `cal`'s zone)
    /// of a stored timestamp, as `new Date(iso).toTimeString().slice(0, 8)`
    /// writes it: `Invalid ` for one the JS cannot read, and nothing for a
    /// falsy value.
    static func localTime(_ iso: JSONValue?, cal: JSCalendar) -> String {
        guard jsTruthy(iso) else { return "" }
        guard let date = TrackerSettings.instant(iso, cal: cal) else { return "Invalid " }
        let p = cal.parts(of: date)
        return pad2(p.hour) + ":" + pad2(p.minute) + ":" + pad2(p.second)
    }

    private static func pad2(_ n: Int) -> String {
        n < 10 ? "0\(n)" : "\(n)"
    }

    /// JS `a || b || ''`: the first truthy value, else `''`.
    private static func or(_ a: JSONValue?, _ b: JSONValue? = nil) -> JSONValue {
        if jsTruthy(a), let a { return a }
        if jsTruthy(b), let b { return b }
        return .string("")
    }

    /// JS `a ?? fallback`: `a` unless it is missing or `null`.
    private static func nullish(_ a: JSONValue?, else fallback: JSONValue = .string("")) -> JSONValue {
        guard let a, !a.isNull else { return fallback }
        return a
    }

    /// `(ev.rounds || []).length`: a list's count, a string's UTF-16 length,
    /// and nothing for anything else (whose `length` is undefined).
    private static func roundCount(_ rounds: JSONValue?) -> JSONValue {
        guard jsTruthy(rounds), let rounds else { return .int(0) }
        switch rounds {
        case .array(let items): return .int(items.count)
        case .string(let text): return .int(text.utf16.count)
        default: return .null
        }
    }

    /// The decimals a game's scores are written with: `Math.max(0, scale)`
    /// of exportData.js#gameScale's answer, the scored round field's own
    /// `scale || 0` as stored (0 for a count of rounds, or with no scoring
    /// key), as `toFixed` reads it (NaN is 0).
    private static func scoreDigits(_ v: JSONObject) -> Int {
        let scoring = v["scoring"]?.objectValue
        guard jsTruthy(scoring?["key"]), scoring?["aggregation"] != "count" else { return 0 }
        let field = (v["roundFields"]?.arrayValue ?? []).first { jsStrictEquals($0.objectValue?["key"], scoring?["key"]) }
        let scale = field?.objectValue?["scale"]
        let n = jsMathMax(0, jsTruthy(scale) ? jsNumber(scale) : 0)
        return n.isNaN ? 0 : Int(min(100, n.rounded(.towardZero)))
    }
}
