// Tracker settings' readers (docs/ios/port/05-utils-trackers.md §2.4;
// `src/utils/trackerSettings.js`; vectors §5.6): the summary line, why a
// setting is fixed, what a goal measures and how it did over its last
// periods, whether an edited goal differs from the stored one, and the words
// a form column's, a total's and a category's rows print.
//
// Units (D-24): a measured figure reads in `viewer`'s unit ("km", "mi"),
// never its base unit; a goal's bars keep record numbers and print through
// `ChartFormat`.
//
// `goalPeriods` reads its window as of `now`. The JS's bars read the real
// clock there (05 open question 5, C-32), which is the same whenever `now` is
// the present.

import Foundation

/// What a goal measures: a series of days in record numbers, and how its
/// figures print.
public struct GoalMeasure: Sendable, Hashable {
    public var points: [DayValue]
    /// The scale the points' values are stored at.
    public var scale: Int
    /// The reader's unit for a measured one, else the record's.
    public var unit: String
    public var fmt: ChartFormat
    /// What a measured one prints with; nil for free text and counts.
    public var figure: FigureOpts?
    public var measured: Bool { figure != nil }

    public init(points: [DayValue], scale: Int = 0, unit: String = "", fmt: ChartFormat, figure: FigureOpts? = nil) {
        self.points = points
        self.scale = scale
        self.unit = unit
        self.fmt = fmt
        self.figure = figure
    }
}

/// One period of `goalPeriods`: its first day, its label, its figure and
/// whether the goal was met in it.
public struct GoalPeriodBar: Sendable, Hashable, Identifiable {
    public var key: String
    public var label: String
    public var value: Double
    public var met: Bool
    public var id: String { key }

    public init(key: String, label: String, value: Double, met: Bool) {
        self.key = key
        self.label = label
        self.value = value
        self.met = met
    }
}

/// How a goal did over its last periods ("Met 3 of the last 4 days").
public struct GoalPeriodSummary: Sendable, Hashable {
    public var bars: [GoalPeriodBar]
    /// In real units; nil without a goal.
    public var target: Double?
    public var unit: String
    public var fmt: ChartFormat
    public var met: Int
    public var of: Int
    public var period: BucketPeriod
    /// "days", "weeks", "months", "years".
    public var periodWord: String
    /// The window ends with the period under way.
    public var current: Bool

    public init(bars: [GoalPeriodBar], target: Double?, unit: String, fmt: ChartFormat, met: Int, of: Int,
                period: BucketPeriod, periodWord: String, current: Bool) {
        self.bars = bars
        self.target = target
        self.unit = unit
        self.fmt = fmt
        self.met = met
        self.of = of
        self.period = period
        self.periodWord = periodWord
        self.current = current
    }
}

/// One category of a time tracker: its sessions in all, its seconds over the
/// last seven days and their share, 0…1.
public struct CategoryRow: Sendable, Hashable, Identifiable {
    public var label: String
    public var sessions: Int
    public var seconds: Double
    public var pct: Double
    public var id: String { label }

    public init(label: String, sessions: Int, seconds: Double, pct: Double) {
        self.label = label
        self.sessions = sessions
        self.seconds = seconds
        self.pct = pct
    }
}

/// A time tracker's categories, and what has none. Sessions of a category
/// since removed are in `weekTotal` and in no row.
public struct CategoryRows: Sendable, Hashable {
    public var rows: [CategoryRow]
    public var weekTotal: Double
    public var uncategorised: Int
    public var uncategorisedSeconds: Double

    public init(rows: [CategoryRow], weekTotal: Double, uncategorised: Int, uncategorisedSeconds: Double) {
        self.rows = rows
        self.weekTotal = weekTotal
        self.uncategorised = uncategorised
        self.uncategorisedSeconds = uncategorisedSeconds
    }
}

/// What a tracker is, in up to three clauses ("Number", "Value", "km"), and a
/// project's progress ("3 of 5 done").
public struct ConfigLine: Sendable, Hashable {
    public var config: [String]
    public var status: [String]

    public init(config: [String], status: [String] = []) {
        self.config = config
        self.status = status
    }
}

public enum TrackerSettings {
    // MARK: Words

    /// `plural(n, one, many)`: "2 entries", "1,200 entries".
    public static func plural(_ n: Int, _ one: String, _ many: String, locale: Locale) -> String {
        "\(JSFormat.formatNum(Double(n), locale: locale)) \(n == 1 ? one : many)"
    }

    /// `firstEntryDay(entries)`: the oldest entry's local day ("Jun 2"), or
    /// nil.
    public static func firstEntryDay(_ entries: [EntryRef]?, cal: JSCalendar, locale: Locale) -> String? {
        var first: String?
        for e in entries ?? [] {
            guard let d = e.value["date"]?.stringValue, !d.isEmpty else { continue }
            if first.map({ Analytics.precedes(d, $0) }) ?? true { first = d }
        }
        guard let first, let day = cal.parseLocal(day: first) else { return nil }
        return DateWords(locale: locale, cal: cal).string(day, .monthDayShort)
    }

    /// `visibilityWords(tracker)`: who sees it, in the spec's three words.
    public static func visibilityWords(_ t: TrackerRef?) -> String {
        if let t, !(t.space ?? "").isEmpty { return "a private space" }
        return Units.isString(t?.value["visibility"], "public") ? "public" : "off your profile"
    }

    /// `settingsSummary(tracker, entries)`: the line under a tracker's name in
    /// its settings: "Number · km · 71 entries since Jun 2 · public".
    public static func settingsSummary(_ t: TrackerRef?, _ entries: [EntryRef]?, viewer: UnitsViewer, cal: JSCalendar,
                                       locale: Locale) -> String {
        var out: [String] = []
        if let meta = t?.substrate.flatMap({ Kinds.substrateMeta[$0] }) { out.append(meta.label) }
        let v = t?.value ?? [:]
        func count(_ key: String) -> Int { v[key]?.arrayValue?.count ?? 0 }
        if let unit = readersUnit(t, viewer: viewer) {
            out.append(unit)
        } else if count("categories") > 0 {
            out.append(plural(count("categories"), "category", "categories", locale: locale))
        } else if count("fields") > 0 {
            out.append(plural(count("fields"), "field", "fields", locale: locale))
        } else if count("milestones") > 0 {
            out.append(plural(count("milestones"), "step", "steps", locale: locale))
        }
        if let n = entries?.count, n > 0 {
            let held = plural(n, "entry", "entries", locale: locale)
            out.append(firstEntryDay(entries, cal: cal, locale: locale).map { "\(held) since \($0)" } ?? held)
        } else {
            out.append("nothing logged yet")
        }
        out.append(visibilityWords(t))
        return out.joined(separator: " · ")
    }

    /// A measured tracker's unit as its reader reads it, else its own unit;
    /// nil without one.
    static func readersUnit(_ t: TrackerRef?, viewer: UnitsViewer) -> String? {
        guard let t else { return nil }
        let holder = FigureHolder(t)
        if Figures.isMeasured(holder) { return Figures.figureUnit(holder, viewer: viewer) }
        return Analytics.truthyString(t.value["unit"])
    }

    /// `lockNote(count)`: why a setting is fixed, with the count that fixes
    /// it: changing it would re-read figures already written.
    public static func lockNote(_ count: Int, locale: Locale) -> String {
        "Fixed once you log: \(plural(count, "entry", "entries", locale: locale)) already use it. Duplicate the tracker to start fresh."
    }

    // MARK: What a goal measures

    /// `goalScaleOf(v, goal)`: the scale a goal's figures are stored at
    /// (`GoalText.goalScaleOf`, 04 §2.10.5).
    public static func goalScaleOf(_ v: TrackerValue, _ goal: Goal?) -> Int { GoalText.goalScaleOf(v, goal) }

    /// `goalMeasure(tracker, entries, goal)`: the days a goal reads, as
    /// `GoalEngine` reads them, and how their figures print. It never decides
    /// whether a goal is met.
    public static func goalMeasure(_ t: TrackerRef, _ entries: [EntryRef], goal: Goal?,
                                   viewer: UnitsViewer) -> GoalMeasure {
        let v = t.value
        let unit = GoalText.goalUnit(t, goal, viewer: viewer)
        let rounded = ChartFormat.rounded(places: 2)
        // `read(base, figure)`: a measured one prints in its reader's unit.
        func read(_ points: [DayValue], scale: Int = 0, _ fmt: ChartFormat, _ figure: FigureOpts?) -> GoalMeasure {
            let measured = ChartFormat.measured(t, figure, bare: true)
            return GoalMeasure(points: points, scale: scale, unit: unit, fmt: measured ?? fmt,
                               figure: measured == nil ? nil : figure)
        }
        switch t.substrate {
        case .time?:
            return read(Analytics.dailyDurationTotals(entries), .durationSeconds(perSecond: 1), nil)
        case .list?, .game?:
            return read(Analytics.dailyItemCounts(entries), rounded, nil)
        case .dataset?:
            let basis = goal?.raw["basis"]
            let key = goal?.raw["key"]?.stringValue ?? ""
            if Units.isString(basis, "field") {
                guard let f = Units.findByKey(v["fields"], key) else { return read([], rounded, nil) }
                return read(Analytics.fieldSeries(entries, fieldKey: key, scale: Scale.clamp(f["scale"])), rounded,
                            FigureOpts(field: .column(key)))
            }
            if Units.isString(basis, "rollup") {
                guard let r = Units.findByKey(v["rollups"], key) else { return read([], rounded, nil) }
                return read(Analytics.rollupSeries(entries, rollup: RollupDef(raw: r),
                                                   fieldScales: ChartModels.fieldScales(v)), rounded,
                            FigureOpts(field: .rollup(key)))
            }
            return read(Analytics.dailyItemCounts(entries), rounded, nil)
        case .number?, .project?, nil:
            let scale = Scale.clamp(v["scale"])
            return read(entries.map(\.dayValue), scale: scale, .stored(scale: scale), FigureOpts())
        }
    }

    /// `goalPeriod(goal)`: the period a goal is read in: a streak's or a
    /// limit's cadence, else its period, else its cadence ("8 glasses a day"),
    /// else the week. A period no version writes reads as the week.
    public static func goalPeriod(_ goal: Goal?) -> BucketPeriod {
        guard let g = goal?.raw else { return .week }
        let frequency = g["cadence"]?.objectValue?["frequency"]
        let named: [String: BucketPeriod] = ["daily": .day, "weekly": .week, "monthly": .month, "yearly": .year]
        let cadence = frequency?.stringValue.flatMap { named[$0] }
        if Units.isString(g["type"], "streak") || Units.isString(g["type"], "limit") { return cadence ?? .day }
        if Units.isString(g["period"], "rolling") { return .week }
        if jsTruthy(g["period"]) { return g["period"]?.stringValue.flatMap(BucketPeriod.init(rawValue:)) ?? .week }
        return cadence ?? .week
    }

    /// `goalPeriods(tracker, entries, goal, n, { now })`: the last `n` periods
    /// read against a goal.
    ///
    /// Only periods the tracker existed in are read. The one under way never
    /// reads as a miss: it counts once it is met in a way more logging can't
    /// undo (a streak, or a reach that grows); otherwise the window is the `n`
    /// periods before it.
    public static func goalPeriods(_ t: TrackerRef, _ entries: [EntryRef], goal: Goal?, n: Int = 4,
                                   viewer: UnitsViewer, now: Date, cal: JSCalendar, locale: Locale) -> GoalPeriodSummary {
        let g = goal?.raw ?? [:]
        func isType(_ name: String) -> Bool { Units.isString(g["type"], name) }
        func adds(_ name: String) -> Bool { Units.isString(g["aggregation"], name) }
        let period = goalPeriod(goal)
        let measure = goalMeasure(t, entries, goal: goal, viewer: viewer)
        let aggregation: BucketAggregation = isType("streak") ? .count : adds("mean") ? .mean : adds("latest") ? .last : .sum
        // One period more than asked, so the window still holds `n` once the
        // one under way is set aside.
        let analytics = Analytics(cal: cal, words: DateWords(locale: locale, cal: cal))
        let days: Int = switch period {
        case .day: 1
        case .week: 7
        case .month: 31
        case .year: 366
        }
        let all = analytics.buckets(measure.points, period: period, aggregation: aggregation, rangeDays: days * (n + 1),
                                    scale: measure.scale, fill: true, now: now)

        let scale = goalScaleOf(TrackerValue(raw: t.value), goal)
        func figure(_ key: String) -> Double { fromStored(Analytics.numberOr0(g[key]), scale: scale) }
        let target: Double?
        if isType("reach") || isType("limit") {
            target = figure("targetValue")
        } else if isType("range") {
            target = figure("max")
        } else if isType("streak") {
            let times = Analytics.numberOr0(g["cadence"]?.objectValue?["timesPerPeriod"])
            target = max(1, times == 0 ? 1 : times)
        } else {
            target = nil
        }
        let falls = Units.isString(g["direction"], "decrease")
        func hit(_ value: Double) -> Bool {
            if isType("limit") { return value <= (target ?? 0) }
            if isType("range") { return value >= figure("min") && value <= (target ?? 0) }
            guard let target else { return false }
            return falls ? value <= target : value >= target
        }

        let born = bornAt(t, entries, cal: cal)
        let marked = all.compactMap { b -> (bar: GoalPeriodBar, ends: Date)? in
            guard let date = b.date, date <= now else { return nil }
            let ends = nextPeriod(date, period, cal: cal)
            if let born, ends <= born { return nil }
            let value = b.value ?? 0
            return (GoalPeriodBar(key: b.key, label: b.label, value: value, met: goal != nil && hit(value)), ends)
        }
        let underWay = marked.last.map { now < $0.ends } ?? false
        // Met so far, for good: a streak's count or a growing reach only rises.
        let settled = isType("streak") || (isType("reach") && !falls && !adds("mean"))
        let current = underWay && marked.last?.bar.met == true && settled
        let bars = (underWay && !current ? marked.dropLast() : marked[...]).suffix(max(0, n)).map(\.bar)
        return GoalPeriodSummary(bars: bars, target: target, unit: measure.unit, fmt: measure.fmt,
                                 met: bars.count { $0.met }, of: bars.count, period: period,
                                 periodWord: "\(period.rawValue)s", current: current)
    }

    /// The start of the period after the one starting at `d`.
    private static func nextPeriod(_ d: Date, _ period: BucketPeriod, cal: JSCalendar) -> Date {
        switch period {
        case .day: cal.addingDays(1, to: d)
        case .week: cal.addingDays(7, to: d)
        case .month: cal.addingMonths(1, to: d)
        case .year: cal.addingYears(1, to: d)
        }
    }

    /// When the tracker began: its `createdAt`, or its first entry's day if
    /// that is earlier (an imported history), else nil.
    private static func bornAt(_ t: TrackerRef, _ entries: [EntryRef], cal: JSCalendar) -> Date? {
        var born = JSDate.parse(Analytics.truthyString(t.value["createdAt"]), cal: cal)
        var first: String?
        // Day keys order as their days do, so only an earlier one is parsed.
        for e in entries {
            guard let d = e.value["date"]?.stringValue, first.map({ Analytics.precedes(d, $0) }) ?? true else { continue }
            if cal.parseLocal(day: d) != nil { first = d }
        }
        if let day = first.flatMap({ cal.parseLocal(day: $0) }), born.map({ day < $0 }) ?? true { born = day }
        return born
    }

    // MARK: A form's columns and totals

    /// `fieldTypeWord(field)`: the type a column's row prints; "Number" for
    /// none.
    public static func fieldTypeWord(_ field: FieldDef?) -> String {
        switch field?.type {
        case .text?: "Text"
        case .choice?: "Choice"
        case .rating?: "Rating"
        case .duration?: "Duration"
        case .toggle?: "Yes or no"
        case .number?, nil: "Number"
        }
    }

    /// `fieldDetail(field, tracker)`: the line under a column's name: "kg ·
    /// step 0.5 · required". A measured one names its reader's unit and no
    /// step (its scale is the base unit's); `tracker`, when given, says whose
    /// pin it is. One with nothing to say shows its key, which a total is
    /// written with.
    public static func fieldDetail(_ field: FieldDef?, tracker: TrackerRef? = nil, viewer: UnitsViewer) -> String {
        guard let f = field?.raw else { return "" }
        var bits: [String] = []
        let key = Analytics.truthyString(f["key"])
        let holder = tracker.map { FigureHolder($0) } ?? FigureHolder(uri: nil, value: ["fields": .array([.object(f)])])
        let opts = FigureOpts(field: key.map(FieldRef.column))
        let measured = key != nil && Figures.isMeasured(holder, opts)
        if measured {
            bits.append(Figures.figureUnit(holder, opts, viewer: viewer))
        } else if let unit = Analytics.truthyString(f["unit"]) {
            bits.append(unit)
        }
        func isType(_ name: String) -> Bool { Units.isString(f["type"], name) }
        if !measured, isType("number") || isType("duration"), jsTruthy(f["scale"]) {
            bits.append("step \(jsNumberString(1 / pow(10, jsNumber(f["scale"]))))")
        }
        func orElse(_ v: JSONValue?, _ fallback: String) -> String { Units.isNullish(v) ? fallback : jsString(v) }
        if isType("rating") { bits.append("\(orElse(f["min"], "1")) to \(orElse(f["max"], "5"))") }
        if isType("choice") {
            let choices = (f["vocabulary"]?.arrayValue ?? []).map { orElse($0, "") }.joined(separator: " · ")
            bits.append(choices.isEmpty ? "no choices yet" : choices)
        }
        if jsTruthy(f["required"]) { bits.append("required") }
        if bits.isEmpty, let key { bits.append(key) }
        return bits.joined(separator: " · ")
    }

    /// `rollupDetail(rollup, fields)`: a total's expression with its columns'
    /// names and reading signs: "Sets × Reps × Weight".
    public static func rollupDetail(_ rollup: RollupDef?, fields: [FieldDef]) -> String {
        let expr = Analytics.truthyString(rollup?.raw["expr"]) ?? ""
        var names: [String: String] = [:]
        // `/[a-z0-9_]+/gi`: each run of ASCII letters, digits and `_` is a key,
        // so a column whose key isn't ASCII text is never named.
        for f in fields {
            guard case .string(let key)? = f.raw["key"], key.utf8.allSatisfy({ $0 < 0x80 }) else { continue }
            names[key] = Analytics.truthyString(f.raw["label"]) ?? key
        }
        var out = "", word = ""
        func flush() {
            guard !word.isEmpty else { return }
            let name = names[word] ?? ""
            out += name.isEmpty ? word : name
            word = ""
        }
        for u in expr.unicodeScalars {
            if u.isASCII, u == "_" || u.properties.isAlphabetic || ("0"..."9").contains(u) {
                word.unicodeScalars.append(u)
            } else {
                flush()
                out.unicodeScalars.append(u)
            }
        }
        flush()
        // The signs last, so a name holding one reads the same way.
        return JSText.trim(out.replacingOccurrences(of: "*", with: "×").replacingOccurrences(of: "/", with: "÷"))
    }

    // MARK: Categories

    /// `categoryRows(tracker, entries, now)`: a row per category, in the
    /// tracker's order. Sessions with none are counted apart, never invented
    /// as a category.
    public static func categoryRows(_ t: TrackerRef?, _ entries: [EntryRef], now: Date, cal: JSCalendar) -> CategoryRows {
        let from = cal.dayKey(cal.addingDays(-6, to: cal.startOfDay(now)))
        var all: [[UInt8]: Int] = [:], week: [[UInt8]: Double] = [:]
        var weekTotal = 0.0
        for e in entries {
            let choice = e.value["choice"], label = labelKey(jsTruthy(choice) ? choice : .string(""))
            if let label { all[label, default: 0] += 1 }
            guard !Analytics.precedes(e.value["date"]?.stringValue ?? "", from) else { continue }
            let seconds = Analytics.numberOr0(e.value["value"])
            if let label { week[label, default: 0] += seconds }
            weekTotal += seconds
        }
        let rows = (t?.value["categories"]?.arrayValue ?? []).map { category in
            let key = labelKey(category), seconds = key.flatMap { week[$0] } ?? 0
            return CategoryRow(label: jsString(category), sessions: key.flatMap { all[$0] } ?? 0, seconds: seconds,
                               pct: weekTotal == 0 ? 0 : seconds / weekTotal)
        }
        return CategoryRows(rows: rows, weekTotal: weekTotal, uncategorised: all[[]] ?? 0,
                            uncategorisedSeconds: week[[]] ?? 0)
    }

    /// A category's key as the JS's Map has it: text is its code units ("Café"
    /// composed and decomposed are two), another app's number or boolean is
    /// never the text it prints as (0xFF is in no UTF-8), and a list or an
    /// object is nobody's: nil.
    private static func labelKey(_ v: JSONValue?) -> [UInt8]? {
        switch v {
        case .string(let s)?: Array(s.utf8)
        case .array?, .object?: nil
        default: [0xFF] + jsString(v).utf8
        }
    }

    // MARK: Is this the same goal

    /// `goalEquals(a, b)`: do these goals read the same? It decides whether
    /// Save is offered. Keys the engine ignores for that kind of goal (a
    /// `basis` of `value`, a cadence on a range, a total or an average) or
    /// treats as absent (`direction: 'increase'`, a scope without a period) are
    /// no difference; a latest reading's cadence ("8 glasses a day") is.
    public static func goalEquals(_ a: Goal?, _ b: Goal?) -> Bool {
        switch (canonical(a), canonical(b)) {
        case (nil, nil): true
        case (let x?, let y?): same(.object(x), .object(y))
        default: false
        }
    }

    /// A goal without the keys that change nothing; nil for none.
    private static func canonical(_ goal: Goal?) -> JSONObject? {
        guard var out = goal?.raw, jsTruthy(out["type"]) else { return nil }
        if Units.isString(out["direction"], "increase") { out["direction"] = nil }
        if jsTruthy(out["scope"]), !jsTruthy(out["period"]) { out["scope"] = nil }
        if Units.isString(out["basis"], "value") { out["basis"] = nil }
        let adds = jsTruthy(out["aggregation"]) && !Units.isString(out["aggregation"], "latest")
        let ignored = Units.isString(out["type"], "range")
            || (Units.isString(out["type"], "reach") && (Units.isString(out["basis"], "count") || adds))
        if jsTruthy(out["cadence"]), ignored { out["cadence"] = nil }
        return out
    }

    // MARK: What it is

    /// `configLine(tracker, entries, substrate, method, ctx)`: its kind, its
    /// input where that says more, and its unit (a measured one in the unit its
    /// reader reads) or its categories; a project's steps done. `ctx` works out
    /// a project's linked steps, which read as not done without it. The entries
    /// the JS takes are never read.
    public static func configLine(_ tracker: TrackerRef, substrate: Substrate?, method: InputMethod?,
                                  ctx: ProjectContext? = nil, viewer: UnitsViewer, now: Date, cal: JSCalendar,
                                  log: LogSink = .silent) -> ConfigLine {
        let v = tracker.value
        let kind = substrate.flatMap { Kinds.substrateMeta[$0]?.label }
        var config = [kind].compactMap(\.self)
        if let input = method.flatMap({ Kinds.inputMethodMeta[$0]?.label }), input != kind { config.append(input) }
        if substrate == .project {
            let steps = v["milestones"]?.arrayValue ?? []
            guard !steps.isEmpty else { return ConfigLine(config: config) }
            let project = ProjectModel(engine: GoalEngine(cal: cal, viewer: viewer), log: log)
            let done = project.projectSteps(tracker, ctx: ctx, where: "trackerSettings.configLine", now: now).done
            return ConfigLine(config: config, status: ["\(done) of \(steps.count) done"])
        }
        let holder = FigureHolder(tracker)
        let categories = v["categories"]?.arrayValue?.count ?? 0
        if Figures.isMeasured(holder) {
            config.append(Figures.figureUnit(holder, viewer: viewer))
        } else if let unit = Analytics.truthyString(v["unit"]) {
            config.append(unit)
        } else if categories > 0 {
            config.append("\(categories) \(categories == 1 ? "category" : "categories")")
        }
        return ConfigLine(config: Array(config.prefix(3)))
    }

    /// `stable(a) === stable(b)`: the same values under the same keys, in any
    /// key order (a list's order counts); a whole number is one number however
    /// it is held, and text is its code units.
    private static func same(_ a: JSONValue, _ b: JSONValue) -> Bool {
        switch (a, b) {
        case (.object(let x), .object(let y)):
            x.count == y.count && x.allSatisfy { key, value in y[key].map { same(value, $0) } ?? false }
        case (.array(let x), .array(let y)):
            x.count == y.count && zip(x, y).allSatisfy(same)
        default:
            Units.jsSame(a, b)
        }
    }
}
