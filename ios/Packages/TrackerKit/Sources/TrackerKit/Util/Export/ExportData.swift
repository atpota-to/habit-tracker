// Your data as files (docs/ios/port/05-utils-trackers.md §2.23, vectors
// §5.11; `src/utils/exportData.js`): one tracker as a spreadsheet or as its
// raw records, and the whole account as one JSON document. The records already
// live on the owner's own PDS; these write down what the store holds.
//
// PRIVACY (D-26, D-27, D-28). A joined row is two records. The JSON files say
// so: an entry is its public record alone, and a private value, a private
// route or an area's whole order is only ever in its own part. The CSV is the
// owner's own table, so a private column's values are in their column there.
//
// A JSON file's keys are in the web's order (C-33): the document's, and each
// record's `uri`, `cid`, `rkey`, `space`, `value`. Inside a `value` they are
// by name, since a `JSONObject` keeps no order.

import Foundation

/// A file ready to share or save.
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

/// What a project's linked steps are worked out from.
public struct ExportContext: Sendable {
    public var trackers: [TrackerRef]
    public var entriesByTracker: [String: [EntryRef]]
    /// The moment linked goals are judged at.
    public var now: Date
    public var partsState: PartsState

    public init(trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], now: Date,
                partsState: PartsState = PartsState()) {
        self.trackers = trackers
        self.entriesByTracker = entriesByTracker
        self.now = now
        self.partsState = partsState
    }
}

/// What the whole-account file can't hold yet, and why.
public struct AccountPartsHold: Sendable, Hashable {
    /// `.loading` (the download waits) or `.unavailable` (it goes without them).
    public var hold: PartsHold
    /// The columns and routes held back, by their tracker: "Ride’s Heart rate".
    public var names: [String]

    public init(hold: PartsHold, names: [String]) {
        self.hold = hold
        self.names = names
    }
}

public enum ExportData {
    // MARK: A spreadsheet

    /// `trackerCsv(tracker, entries, ctx)`: one row per datapoint, its columns
    /// by substrate. A measured figure is in the exporter's unit (their pin,
    /// else their system's), named in its column's head; a free-text one is as
    /// stored. A project has no entries, so its steps are the rows: without
    /// `ctx` a linked step reads as stored, never done.
    public static func trackerCsv(_ t: TrackerRef, _ entries: [EntryRef], ctx: ExportContext? = nil,
                                  viewer: UnitsViewer, cal: JSCalendar) -> String {
        switch t.substrate {
        case .time: timeCsv(entries)
        case .list: listCsv(entries, cal)
        case .dataset: datasetCsv(t, entries, viewer, cal)
        case .game: gameCsv(t, entries)
        case .project: projectCsv(t, ctx, viewer, cal)
        case .number, nil: numberCsv(t, entries, viewer)
        }
    }

    /// `exportTrackerCsv(tracker, entries, ctx)`: "running.csv".
    public static func trackerCsvFile(_ t: TrackerRef, _ entries: [EntryRef], ctx: ExportContext? = nil,
                                      viewer: UnitsViewer, cal: JSCalendar) -> ExportFile {
        ExportFile(name: "\(slug(t)).csv", mime: "text/csv;charset=utf-8",
                   data: Data(trackerCsv(t, entries, ctx: ctx, viewer: viewer, cal: cal).utf8))
    }

    private static func timeCsv(_ entries: [EntryRef]) -> String {
        table(["date", "startedAt", "endedAt", "durationSeconds", "category", "note"], entries) { v in
            [cell(v["date"]), or(v["startedAt"], v["createdAt"]), or(v["endedAt"]), cell(v["value"]), or(v["choice"]),
             or(v["note"])]
        }
    }

    private static func listCsv(_ entries: [EntryRef], _ cal: JSCalendar) -> String {
        table(["date", "time", "title", "text", "choice"], entries) { v in
            [cell(v["date"]), localTime(v["createdAt"], cal), or(v["title"]), or(v["note"]), or(v["choice"])]
        }
    }

    /// One column of a form.
    private struct Column {
        var key: String
        var head: String
        /// Set on a measured one: its figures are in the exporter's unit.
        var measured: FigureOpts?
        var scale: Int
    }

    private static func datasetCsv(_ t: TrackerRef, _ entries: [EntryRef], _ viewer: UnitsViewer,
                                   _ cal: JSCalendar) -> String {
        let holder = FigureHolder(t)
        let fields = (t.value["fields"]?.arrayValue ?? []).compactMap(\.objectValue)
        let columns = fields.map { f in
            let key = cell(f["key"])
            // `Object.fromEntries`: of two columns with one key, the last's scale.
            let scale = Scale.clamp(fields.last { jsString($0["key"]) == jsString(f["key"]) }?["scale"])
            let opts = FigureOpts(field: .column(key))
            guard !Figures.isMeasured(holder, opts) else {
                return Column(key: key, head: "\(key) (\(Figures.figureUnit(holder, opts, viewer: viewer)))",
                              measured: opts, scale: scale)
            }
            let unit = f["unit"]
            let seconds = Workout.isMovingField(t, f) && (!jsTruthy(unit) || Units.isString(unit, "s")) && !jsTruthy(f["scale"])
            return Column(key: key, head: seconds ? "\(key) (seconds)" : key, scale: scale)
        }
        return table(["date", "time"] + columns.map(\.head) + ["note"], entries) { v in
            let held = v["fields"]?.arrayValue ?? []
            let cells = columns.map { c in
                let own = held.last { $0.objectValue?["key"]?.stringValue.map { JSText.utf8Equal($0, c.key) } ?? false }
                guard let fv = own?.objectValue else { return "" }
                guard !Units.isNullish(fv["value"]) else {
                    return cell(Units.isNullish(fv["text"]) ? fv["choice"] : fv["text"])
                }
                guard let opts = c.measured else { return jsNumberString(fromStored(jsNumber(fv["value"]), scale: c.scale)) }
                return figure(Figures.storedToDisplayNumber(holder, fv["value"], opts, viewer: viewer))
            }
            return [cell(v["date"]), localTime(v["createdAt"], cal)] + cells + [or(v["note"])]
        }
    }

    private static func gameCsv(_ t: TrackerRef, _ entries: [EntryRef]) -> String {
        let v = t.value
        let cricket = Units.isString(v["entryMode"], "cricket")
        let versus = !Units.isString(v["format"], "solo")
        let scoring = v["scoring"]?.objectValue
        let counts = Units.isString(scoring?["aggregation"], "count")
        let rule = jsTruthy(scoring?["key"]) || counts ? scoring.map(ScoringRule.init(raw:)) : nil
        // The scored column's own decimals, none for a count of rounds.
        let scored = (v["roundFields"]?.arrayValue ?? []).first { Units.jsSame($0.objectValue?["key"], scoring?["key"]) }
        let scale = !jsTruthy(scoring?["key"]) || counts ? 0 : Scale.clamp(scored?.objectValue?["scale"])
        func real(_ n: Double?) -> String {
            guard let n, n.isFinite else { return "" }
            return jsNumberString(jsNumber(string: jsToFixed(n, scale)))
        }
        return table(["date", "startedAt", "endedAt", "opponent", "result", "score", "opponentScore", "rounds", "note"],
                     entries) { v in
            let match = EntryValue(raw: v)
            var mine: Double?, opponent: Double?
            if cricket {
                let state = Cricket.state(match)
                mine = Double(state.mine.points)
                opponent = Double(state.opp.points)
            } else if let rule {
                mine = GameAnalytics.sessionTotal(match, scoring: rule, side: .mine, scale: scale)
                opponent = GameAnalytics.sessionTotal(match, scoring: rule, side: .opp, scale: scale)
            }
            let rounds = GameAnalytics.length(of: jsTruthy(v["rounds"]) ? v["rounds"] : nil)
            return [cell(v["date"]), or(v["startedAt"], v["createdAt"]), or(v["endedAt"]), or(v["opponent"]),
                    or(v["result"]), real(mine), versus ? real(opponent) : "", rounds.map(jsNumberString) ?? "",
                    or(v["note"])]
        }
    }

    private static func projectCsv(_ t: TrackerRef, _ ctx: ExportContext?, _ viewer: UnitsViewer,
                                   _ cal: JSCalendar) -> String {
        struct Step { var raw: JSONObject; var done: Bool }
        let steps: [Step]
        if let ctx {
            // The rows are read below; a project with linked steps has them here.
            let model = ProjectModel(engine: GoalEngine(cal: cal, viewer: viewer), log: .silent)
            steps = model.resolveMilestones(t, trackers: ctx.trackers, entriesByTracker: ctx.entriesByTracker,
                                            now: ctx.now, partsState: ctx.partsState)
                .map { Step(raw: $0.milestone.raw, done: $0.done) }
        } else {
            steps = (t.value["milestones"]?.arrayValue ?? []).compactMap(\.objectValue)
                .map { Step(raw: $0, done: jsTruthy($0["done"])) }
        }
        let rows = ProjectModel.stepsInOrder(steps) { $0.raw["order"] }
        return lines(["title", "done", "linkedTrackerUri"],
                     rows.map { [or($0.raw["title"]), $0.done ? "true" : "", or($0.raw["trackerUri"])] })
    }

    private static func numberCsv(_ t: TrackerRef, _ entries: [EntryRef], _ viewer: UnitsViewer) -> String {
        let holder = FigureHolder(t)
        let measured = Figures.isMeasured(holder)
        let unit = measured ? Figures.figureUnit(holder, viewer: viewer) : or(t.value["unit"])
        let scale = Scale.clamp(t.value["scale"])
        return table(["date", measured ? "value (\(unit))" : "value", "unit", "note", "auto", "backfill"], entries) { v in
            let stored = jsTruthy(v["value"]) ? v["value"] : .int(0)
            let value = measured ? figure(Figures.storedToDisplayNumber(holder, stored, viewer: viewer))
                : jsNumberString(fromStored(jsNumber(stored), scale: scale))
            return [cell(v["date"]), value, unit, or(v["note"]), jsTruthy(v["auto"]) ? "true" : "",
                    jsTruthy(v["backfill"]) ? "true" : ""]
        }
    }

    // MARK: Cells

    /// The signs a formula opens with, their wide forms, a tab and the line
    /// breaks.
    private static let formulaMarks: Set<Unicode.Scalar> = ["=", "+", "-", "@", "\t", "\r", "\n", "\u{FF1D}", "\u{FF0B}", "\u{FF0D}", "\u{FF20}"]

    private static func table(_ head: [String], _ entries: [EntryRef], _ row: (JSONObject) -> [String]) -> String {
        lines(head, entries.map { row($0.value) })
    }

    private static func lines(_ head: [String], _ rows: [[String]]) -> String {
        ([head] + rows).map { $0.map(quoted).joined(separator: ",") }.joined(separator: "\n")
    }

    /// `csvCell(v)`: quoted only where a comma, a quote or a line break needs
    /// it. A spreadsheet runs a cell opening with one of `formulaMarks` as a
    /// formula; an apostrophe before it makes it the text it is.
    static func quoted(_ s: String) -> String {
        let runs = s.unicodeScalars.first.map(formulaMarks.contains) == true && s.wholeMatch(of: /[+-]?([0-9]+\.?[0-9]*|\.[0-9]+)([eE][+-]?[0-9]+)?/) == nil
        let s = runs ? "'" + s : s
        // Bytes, not characters: "\r\n" is one `Character`.
        guard s.utf8.contains(where: { $0 == 0x22 || $0 == 0x2C || $0 == 0x0A || $0 == 0x0D }) else { return s }
        var out = "\""
        for u in s.unicodeScalars {
            if u == "\"" { out.unicodeScalars.append(u) }
            out.unicodeScalars.append(u)
        }
        out.unicodeScalars.append("\"")
        return out
    }

    /// `v ?? ''` as a cell prints it.
    private static func cell(_ v: JSONValue?) -> String { Units.isNullish(v) ? "" : jsString(v) }

    /// `a || b || ''` as a cell prints it.
    private static func or(_ a: JSONValue?, _ b: JSONValue? = nil) -> String {
        Analytics.truthyString(a) ?? Analytics.truthyString(b) ?? ""
    }

    /// `csvNum(n)`: a measured figure with its float noise gone (twelve
    /// significant digits), never rounded to the screen's places.
    private static func figure(_ n: Double?) -> String {
        n.map { jsNumberString(jsPrecision($0, 12)) } ?? ""
    }

    /// `localTime(iso)`: the local wall clock, "18:40:00"; "" without a time,
    /// and "Invalid " (`new Date(x).toTimeString().slice(0, 8)`) for one that
    /// isn't a time.
    private static func localTime(_ v: JSONValue?, _ cal: JSCalendar) -> String {
        guard jsTruthy(v) else { return "" }
        let ms: Double? = switch v {
        case .string, .array, .object: JSDate.parseMs(jsString(v), cal: cal)
        default: jsNumber(v)
        }
        guard let ms, abs(ms) <= JSEpoch.maxMs else { return "Invalid " }
        let p = cal.parts(of: JSEpoch.date(ms: Int(ms)))
        return "\(JSEpoch.pad2(p.hour)):\(JSEpoch.pad2(p.minute)):\(JSEpoch.pad2(p.second))"
    }

    /// `slug(name)`: a file's name, "tracker" for one of symbols alone.
    private static func slug(_ t: TrackerRef) -> String {
        let name = GoalText.jsLowerCase(Analytics.truthyString(t.value["name"]) ?? "tracker")
        let kept = name.utf8.split { !(0x61...0x7A).contains($0) && !(0x30...0x39).contains($0) }
        let slug = String(kept.map { String(decoding: $0, as: UTF8.self) }.joined(separator: "-").prefix(60))
        return slug.isEmpty ? "tracker" : slug
    }

    // MARK: One tracker's records

    /// `trackerJsonDocument(tracker, entries, now)`: the tracker and its
    /// entries as they live on the PDS. A form row with a private part is two
    /// records: its entry is the public one alone, and the part is in `parts`
    /// by the same rkey. `parts` is there only when some row has one.
    public static func trackerJsonDocument(_ t: TrackerRef, _ entries: [EntryRef], now: Date) -> OrderedJSON {
        func row(_ rkey: String, _ value: JSONObject) -> OrderedJSON {
            .object([.init("rkey", .string(rkey)), .init("value", OrderedJSON(.object(value)))])
        }
        let parts = entries.compactMap { e in
            e.part.map { row($0.rkey.isEmpty ? e.rkey : $0.rkey, $0.value) }
        }
        return .object([
            .init("exportedAt", .string(ISOTime.string(now))),
            .init("tracker", .object([.init("uri", .string(t.uri)), .init("value", OrderedJSON(.object(t.value)))])),
            .init("entries", .array(entries.map { row($0.rkey, FieldPrivacy.publicValue(of: $0) ?? [:]) })),
        ] + (parts.isEmpty ? [] : [.init("parts", .array(parts))]))
    }

    /// `exportTrackerJson(tracker, entries)`: "running.json".
    public static func trackerJsonFile(_ t: TrackerRef, _ entries: [EntryRef], now: Date) -> ExportFile {
        jsonFile("\(slug(t)).json", trackerJsonDocument(t, entries, now: now))
    }

    // MARK: The whole account

    /// `exportDocument(state, now)`: everything the store holds. Each entry is
    /// its public record; the private parts are in `entryParts`, an area's
    /// whole order in `folderParts`. A check-in's times, windows and Later
    /// stay on this device, so they aren't in it.
    public static func exportDocument(_ state: StoreSnapshot, now: Date) -> OrderedJSON {
        func list(_ records: [RepoRecord]?) -> OrderedJSON { .array((records ?? []).map(record)) }
        func one(_ record: RepoRecord?) -> OrderedJSON { record.map(Self.record) ?? .null }
        return .object([
            .init("exportedAt", .string(ISOTime.string(now))),
            .init("trackers", .array((state.trackers ?? []).map { t in
                var members = members(t)
                if let substrate = t.substrate { members.insert(.init("substrate", .string(substrate.rawValue)), at: 0) }
                return .object(members)
            })),
            .init("entriesByTracker", entriesByTracker(state)),
            .init("entryParts", list(state.entryParts)),
            .init("folderParts", list(state.folderParts)),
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

    /// `exportAllJson(state)`: "tracker-data.json".
    public static func exportAllFile(_ state: StoreSnapshot, now: Date) -> ExportFile {
        jsonFile("tracker-data.json", exportDocument(state, now: now))
    }

    /// `publicEntries(entriesByTracker)`: the trackers in the store's order,
    /// then any list whose tracker is gone.
    private static func entriesByTracker(_ state: StoreSnapshot) -> OrderedJSON {
        let held = state.entriesByTracker ?? [:]
        var order: [String] = []
        var seen: Set<String> = []
        for uri in (state.trackers ?? []).map(\.uri) + held.keys.sorted(by: Analytics.precedes)
        where held[uri] != nil && seen.insert(uri).inserted {
            order.append(uri)
        }
        return .object(order.map { uri in
            .init(uri, .array((held[uri] ?? []).map { record(FieldPrivacy.publicRow($0) ?? $0) }))
        })
    }

    private static func record(_ r: RepoRecord) -> OrderedJSON { .object(members(r)) }

    /// A record as the web's store holds it, a `cid` it has yet to be given
    /// left out.
    private static func members(_ r: RepoRecord) -> [OrderedJSON.Member] {
        var out: [OrderedJSON.Member] = [.init("uri", .string(r.uri))]
        if let cid = r.cid { out.append(.init("cid", .string(cid))) }
        out.append(.init("rkey", .string(r.rkey)))
        if let space = r.space { out.append(.init("space", .string(space))) }
        out.append(.init("value", OrderedJSON(.object(r.value))))
        return out
    }

    private static func clock(_ c: RunningClock) -> OrderedJSON {
        .object([
            .init("trackerUri", .string(c.trackerUri)),
            .init("startedAt", .string(c.startedAt)),
            .init("category", c.category.map(OrderedJSON.string) ?? .null),
            .init("note", c.note.map(OrderedJSON.string) ?? .null),
        ])
    }

    private static func jsonFile(_ name: String, _ document: OrderedJSON) -> ExportFile {
        ExportFile(name: name, mime: "application/json", data: Data(document.stringify(indent: 2).utf8))
    }

    // MARK: What the file can't hold yet

    /// `accountPartsHold(state, partsState)`: whether the whole-account file
    /// would hold every private value. nil when nothing waits: no form outside
    /// a space with a private column and rows, no workout with private routes
    /// and an imported row (only an import carries a route), or the parts are
    /// read. `.loading` wins over `.unavailable`.
    public static func accountPartsHold(_ state: StoreSnapshot, partsState: PartsState = PartsState()) -> AccountPartsHold? {
        var hold: PartsHold?
        var names: [String] = []
        func held(_ h: PartsHold) { if hold != .loading { hold = h } }
        for t in state.trackers ?? [] {
            guard let entries = state.entriesByTracker?[t.uri], !entries.isEmpty else { continue }
            let own = JSText.trim(Analytics.truthyString(t.value["name"]) ?? "")
            let name = own.isEmpty ? "Untitled" : own
            if let h = FieldPrivacy.privatePartsHold(t, entries: entries, state: partsState) {
                held(h)
                let fields = (t.value["fields"]?.arrayValue ?? []).compactMap(\.objectValue)
                for key in FieldPrivacy.privateFieldKeys(t) {
                    let field = fields.first { $0["key"]?.stringValue.map { JSText.utf8Equal($0, key) } ?? false }
                    let label = JSText.trim(Analytics.truthyString(field?["label"]) ?? "")
                    names.append("\(name)’s \(label.isEmpty ? key : label)")
                }
            }
            if entries.contains(where: { jsTruthy($0.value["auto"]) }),
               let h = FieldPrivacy.routeHold(t, entries: entries, state: partsState) {
                held(h)
                names.append("\(name)’s routes")
            }
        }
        guard let hold, !names.isEmpty else { return nil }
        return AccountPartsHold(hold: hold, names: names)
    }

    private static let countWords = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

    /// `accountExportNote(held)`: "The file waits for Ride’s Heart rate: it’s
    /// kept in your private space, which hasn’t loaded yet." Past three names
    /// the columns are counted and the routes named apart; "" with none.
    public static func accountExportNote(_ held: AccountPartsHold?) -> String {
        guard let held, !held.names.isEmpty else { return "" }
        let many = held.names.count > 3
        func count(_ n: Int) -> String { n < countWords.count ? countWords[n] : String(n) }
        func isRoutes(_ name: String) -> Bool { name.hasSuffix("’s routes") }
        var columns = held.names.filter { !isRoutes($0) }
        var routes = held.names.filter(isRoutes)
        // One column is "it"; a workout's routes are "they".
        let they = held.names.count == 1 && routes.isEmpty ? "it’s" : "they’re"
        if many && columns.count > 1 { columns = ["\(count(columns.count)) columns"] }
        if many && routes.count > 2 { routes = ["the routes of \(count(routes.count)) workouts"] }
        let list = andNames(columns + routes)
        return held.hold == .loading
            ? "The file waits for \(list): \(they) kept in your private space, which hasn’t loaded yet."
            : "The file won’t have \(list): \(they) kept in your private space, which isn’t available here."
    }

    /// "a, b and c".
    private static func andNames(_ names: [String]) -> String {
        guard names.count > 1 else { return names.first ?? "" }
        return "\(names.dropLast().joined(separator: ", ")) and \(names[names.count - 1])"
    }
}
