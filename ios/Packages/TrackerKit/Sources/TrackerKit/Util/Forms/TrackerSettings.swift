import Foundation

// utils/trackerSettings.js (05 §1.4, §2.4): the readers a tracker's settings
// print. The summary line under its name, why a setting is fixed, what a
// goal measures and how it did over its last periods, whether an edited goal
// differs from the stored one, and the words the field, rollup and category
// rows print. Copy follows docs/design/spec.md §7: the three visibility
// words, "Fixed once you log", "tracker" for the noun.
//
// `goalScaleOf` and the unit of `goalMeasure` have a second copy in
// `GoalText` (04 §2.10.5, which goalText.js imports from here): the two are
// held to the same vectors (`TrackerSettingsTests`).
//
// Records are read raw, as the JS reads them. Where this is narrower than
// the JS, on purpose (no record this app writes has any of it; 00 C-52):
// - a dataset goal's `key` and the keys of the tracker's fields and rollups
//   are strings (as `GoalEngine` and `GoalText` read them), so the settings'
//   periods read what the goal's status reads: a key that is a number, a
//   `null` or none binds to no field or rollup and measures nothing, where
//   the JS compares with `===` (a goal with no `key` binds the first field
//   or rollup with none, and reads the cells with none);
// - a list (`categories`, `fields`, `milestones`, `vocabulary`) that is not
//   a list is none, where the JS reads a string's length or throws;
// - an entry's `date` that is not text is no day (`firstEntryDay`,
//   `bornAt`), and a category or a session's `choice` that is not text is
//   read by its `String(x)` text (the JS keys a `Map` by the value itself);
// - a type or a word naming a member of `Object.prototype` (`toString`) is
//   in none of the tables, where the JS finds that member.

/// What a goal measures (trackerSettings.js#goalMeasure): a real-valued
/// series, one point a day, at `scale`, with its unit and how a figure of it
/// is written. The same split `GoalEngine` makes; it never decides whether a
/// goal is met.
public struct GoalMeasure: Sendable, Hashable {
    /// How a figure of the measure is written: the JS's `fmt` functions as
    /// values.
    public enum Format: Sendable, Hashable {
        /// `formatDurationPadded(Math.round(s))`: seconds as `1h 06m`.
        case duration
        /// `formatNum(Math.round(n * 100) / 100)`: a count or a dataset
        /// figure, two decimals at most.
        case number
        /// `formatStored(Math.round(n * 10 ** s), s)`: a number tracker's
        /// figure with all of its scale's decimals.
        case stored(scale: Int)

        public func text(_ x: Double, locale: Locale) -> String {
            switch self {
            case .duration: DurationText.formatDurationPadded(jsRound(x))
            case .number: JSFormat.formatNum(jsRound(x * 100) / 100, locale: locale)
            case .stored(let scale):
                formatStored(jsRound(x * Scale.pow10[Scale.clamp(scale)]), scale: scale)
            }
        }
    }

    /// Each day's point (`{ date, value }`), as `Analytics.buckets` reads
    /// them; a number tracker's own entries.
    public var points: [DayValue]
    /// The scale the points' values are stored at: a number tracker's own,
    /// else 0 (the others are real already).
    public var scale: Int
    public var unit: String
    public var fmt: Format

    public init(points: [DayValue], scale: Int, unit: String, fmt: Format) {
        self.points = points
        self.scale = scale
        self.unit = unit
        self.fmt = fmt
    }
}

/// One period of `goalPeriods`: `{ key, label, value, met }`.
public struct GoalPeriodBar: Sendable, Hashable {
    /// The period's first day, `YYYY-MM-DD`.
    public var key: String
    public var label: String
    /// The period's figure, real (unscaled).
    public var value: Double?
    public var met: Bool

    public init(key: String, label: String, value: Double?, met: Bool) {
        self.key = key
        self.label = label
        self.value = value
        self.met = met
    }
}

/// trackerSettings.js#goalPeriods' answer: the last periods read against a
/// goal ("Met 3 of the last 4 weeks").
public struct GoalPeriodSummary: Sendable, Hashable {
    public var bars: [GoalPeriodBar]
    /// The figure a period is held to (real), the times a period needs for
    /// a streak; nil with no goal to hold it to.
    public var target: Double?
    public var unit: String
    public var fmt: GoalMeasure.Format
    /// How many of `bars` are met.
    public var met: Int
    /// `bars.count`.
    public var of: Int
    /// `goalPeriod(goal)`: `day`, `week`, `month` or `year` (a period this
    /// app does not know as it is written).
    public var period: String
    /// `days`, `weeks`, `months` or `years`.
    public var periodWord: String
    /// The window ends with the period under way.
    public var current: Bool

    public init(bars: [GoalPeriodBar], target: Double?, unit: String, fmt: GoalMeasure.Format, met: Int, of: Int,
                period: String, periodWord: String, current: Bool) {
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

/// One category of a time tracker (`categoryRows`): its sessions in all,
/// its seconds over the last seven days and its share of them.
public struct CategoryRow: Sendable, Hashable {
    public var label: String
    public var sessions: Int
    public var seconds: Double
    /// `seconds / weekTotal`, 0 when the week holds none.
    public var pct: Double

    public init(label: String, sessions: Int, seconds: Double, pct: Double) {
        self.label = label
        self.sessions = sessions
        self.seconds = seconds
        self.pct = pct
    }
}

/// trackerSettings.js#categoryRows' answer. The sessions with no category
/// are counted apart, never invented as one; those of a removed category
/// are in `weekTotal` and in no row.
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

/// trackerSettings.js#configLine's answer: what a tracker is, as up to
/// three clauses, and a project's progress.
public struct ConfigLine: Sendable, Hashable {
    /// The kind, the way it is logged, and its unit or categories.
    public var config: [String]
    /// A project's `3 of 5 done`; empty for anything else.
    public var status: [String]

    public init(config: [String], status: [String]) {
        self.config = config
        self.status = status
    }
}

/// trackerSettings.js in one time zone and locale. What reads neither is
/// `static`.
public struct TrackerSettings: Sendable {
    public let cal: JSCalendar
    public let locale: Locale
    /// Reads a project's steps for `configLine`; the app's one model keeps
    /// the warn-once set.
    public let project: ProjectModel
    let analytics: Analytics
    let words: DateWords

    public init(project: ProjectModel, locale: Locale) {
        self.cal = project.cal
        self.locale = locale
        self.project = project
        self.analytics = Analytics(cal: project.cal, locale: locale)
        self.words = DateWords(locale: locale, cal: project.cal)
    }

    public init(cal: JSCalendar, locale: Locale, log: LogSink = .silent) {
        self.init(project: ProjectModel(cal: cal, log: log), locale: locale)
    }

    // MARK: - Words

    /// `plural`: "2 entries" / "1 entry", the count grouped like every other
    /// figure ("1,200 entries").
    public func plural(_ n: Int, _ one: String, _ many: String) -> String {
        "\(JSFormat.formatNum(Double(n), locale: locale)) \(n == 1 ? one : many)"
    }

    /// `firstEntryDay`: the oldest entry's local day as "Jun 2" (en-US;
    /// "2 Jun" in en-GB), or nil when there is none or it is no day.
    public func firstEntryDay(_ entries: [EntryRef]) -> String? {
        var first: String?
        for e in entries {
            guard let d = e.value["date"]?.stringValue, !d.isEmpty else { continue }
            if let f = first, !d.utf16.lexicographicallyPrecedes(f.utf16) { continue }
            first = d
        }
        // new Date(`${first}T00:00:00`): local midnight, V8 rolling a day its month lacks.
        guard let first, let day = cal.parseLocal(day: first) else { return nil }
        return words.string(day, .monthDayShort)
    }

    /// `visibilityWords`: who sees a tracker, in the spec's words. A tracker
    /// that names a `space` is in "a private space" (its URI alone is not
    /// read); else "public" for `visibility: 'public'` and "off your
    /// profile" for anything else.
    public static func visibilityWords(_ t: TrackerRef?) -> String {
        if let space = t?.space, !space.isEmpty { return "a private space" }
        return t?.value["visibility"] == "public" ? "public" : "off your profile"
    }

    /// `settingsSummary`: the one line under a tracker's name in its
    /// settings. What it is, what it counts in, how much it holds since
    /// when, and who sees it: "Number · km · 71 entries since Jun 2 · public".
    public func settingsSummary(_ t: TrackerRef?, entries: [EntryRef] = []) -> String {
        let v = t?.value ?? [:]
        var out: [String] = []
        if let label = t?.substrate.flatMap({ Kinds.substrateMeta[$0] })?.label { out.append(label) }
        if let unit = jsTruthyText(v["unit"]) {
            out.append(unit)
        } else if let n = Self.count(v["categories"]), n > 0 {
            out.append(plural(n, "category", "categories"))
        } else if let n = Self.count(v["fields"]), n > 0 {
            out.append(plural(n, "field", "fields"))
        } else if let n = Self.count(v["milestones"]), n > 0 {
            out.append(plural(n, "step", "steps"))
        }
        let n = entries.count
        if n > 0 {
            let counted = plural(n, "entry", "entries")
            out.append(firstEntryDay(entries).map { "\(counted) since \($0)" } ?? counted)
        } else {
            out.append("nothing logged yet")
        }
        out.append(Self.visibilityWords(t))
        return out.joined(separator: " \u{B7} ")
    }

    /// `lockNote`: why a setting cannot change, with the count that fixes
    /// it (changing it would re-read figures already written).
    public func lockNote(_ count: Int) -> String {
        "Fixed once you log: \(plural(count, "entry", "entries")) already use it. Duplicate the tracker to start fresh."
    }

    // MARK: - What a goal measures

    /// `goalScaleOf`: the decimals a goal's figures are written in. A
    /// dataset goal bound to a field reads that field's, a row count or a
    /// rollup none, anything else the tracker's own. 0...6, as `fromStored`
    /// reads a scale (§2.0.1's open question 2).
    public static func goalScaleOf(_ v: TrackerValue?, _ goal: Goal?) -> Int {
        let basis = goal?.raw["basis"]
        if basis == "field", jsTruthy(goal?.raw["key"]) {
            guard let key = goal?.raw["key"]?.stringValue else { return 0 }
            return Scale.clamp(GoalEngine.definition(v?.raw["fields"], key: key)?["scale"])
        }
        if basis == "count" || basis == "rollup" { return 0 }
        return Scale.clamp(v?.raw["scale"])
    }

    /// `goalMeasure`: what a goal reads, as a real-valued series a day and
    /// how to write it. A time tracker's seconds a day; a list's or a game's
    /// entries a day (`items`, `games`); a dataset's bound field, its
    /// rollup, or its rows a day; a number tracker's own entries at its
    /// scale.
    public static func goalMeasure(_ t: TrackerRef?, entries: [EntryRef] = [], goal: Goal? = nil) -> GoalMeasure {
        let v = t?.value ?? [:]
        switch t?.substrate {
        case .time?:
            return GoalMeasure(points: Analytics.dailyDurationTotals(entries), scale: 0, unit: "", fmt: .duration)
        case .list?, .game?:
            return GoalMeasure(points: Analytics.dailyItemCounts(entries), scale: 0,
                               unit: t?.substrate == .game ? "games" : "items", fmt: .number)
        case .dataset?:
            let basis = goal?.raw["basis"]
            let key = goal?.raw["key"]?.stringValue
            if basis == "field" {
                guard let key, let f = GoalEngine.definition(v["fields"], key: key) else {
                    return GoalMeasure(points: [], scale: 0, unit: "", fmt: .number)
                }
                return GoalMeasure(points: Analytics.fieldSeries(entries, fieldKey: key, scale: Scale.clamp(f["scale"])),
                                   scale: 0, unit: jsTruthyText(f["unit"]) ?? "", fmt: .number)
            }
            if basis == "rollup" {
                guard let key, let r = GoalEngine.definition(v["rollups"], key: key) else {
                    return GoalMeasure(points: [], scale: 0, unit: "", fmt: .number)
                }
                // scales[f.key] = f.scale || 0, by the key's text as a JS object holds it.
                var scales: [String: Int] = [:]
                for f in (v["fields"]?.arrayValue ?? []).compactMap(\.objectValue) {
                    scales[jsString(f["key"])] = Scale.clamp(f["scale"])
                }
                return GoalMeasure(points: Analytics.rollupSeries(entries, rollup: RollupDef(raw: r), fieldScales: scales),
                                   scale: 0, unit: "", fmt: .number)
            }
            return GoalMeasure(points: Analytics.dailyItemCounts(entries), scale: 0, unit: "rows", fmt: .number)
        case .number?, .project?, nil:
            let s = Scale.clamp(v["scale"])
            return GoalMeasure(points: entries.map(\.dayValue), scale: s, unit: jsTruthyText(v["unit"]) ?? "", fmt: .stored(scale: s))
        }
    }

    /// PERIOD_OF: a cadence's frequency as a period.
    static let periodOf = ["daily": "day", "weekly": "week", "monthly": "month", "yearly": "year"]
    /// PERIOD_WORD.
    static let periodWord = ["day": "days", "week": "weeks", "month": "months", "year": "years"]
    /// PERIOD_DAYS: how many days a period spans at most.
    static let periodDays = ["day": 1, "week": 7, "month": 31, "year": 366]

    /// `goalPeriod`: the period a goal is read in. A streak or a limit by
    /// its cadence (`day` for none); a rolling period by the week; a period
    /// as it is written; a reach with a cadence and no period ("8 glasses a
    /// day") by its cadence; else the week.
    public static func goalPeriod(_ goal: Goal?) -> String {
        guard let g = goal?.raw else { return "week" }
        let frequency = g["cadence"]?.objectValue?["frequency"]
        if g["type"] == "streak" || g["type"] == "limit" {
            // PERIOD_OF[goal.cadence?.frequency || 'daily'] || 'day'
            let name = jsTruthyText(frequency) ?? "daily"
            return periodOf[name] ?? "day"
        }
        if g["period"] == "rolling" { return "week" }
        if let period = jsTruthyText(g["period"]) { return period }
        return frequency?.stringValue.flatMap { periodOf[$0] } ?? "week"
    }

    /// `goalPeriods`: the last `n` periods read against a goal, as of `now`
    /// (the note under a goal editor: "Met 3 of the last 4 days").
    ///
    /// Only the periods the tracker existed in are read (from its
    /// `createdAt`, or its first entry's day when that is earlier: an
    /// imported history). The period under way is not over, so it never
    /// reads as a miss: it counts once it is met in a way more logging
    /// can't undo (a streak, or a reach that grows), and otherwise the
    /// window is the `n` periods before it.
    ///
    /// The JS buckets on the real clock (`analytics.buckets` is handed no
    /// `now`) while it filters on `now`; here both read `now`, which is the
    /// same whenever `now` is the present (05 open question 5).
    public func goalPeriods(_ t: TrackerRef?, entries: [EntryRef] = [], goal: Goal? = nil, n: Int = 4, now: Date)
        -> GoalPeriodSummary {
        let g = goal?.raw
        let period = Self.goalPeriod(goal)
        let measure = Self.goalMeasure(t, entries: entries, goal: goal)
        let type = g?["type"]
        let aggregation: BucketAggregation =
            type == "streak" ? .count : g?["aggregation"] == "mean" ? .mean : g?["aggregation"] == "latest" ? .last : .sum
        // One period more than asked, so the window still holds `n` once
        // the period under way is set aside. A period this app does not
        // know is bucketed by the day over all time, as the JS buckets it.
        let bucketPeriod = BucketPeriod(rawValue: period) ?? .day
        let rangeDays = Self.periodDays[period].map { $0 * (n + 1) } ?? 0
        let all = analytics.buckets(measure.points, period: bucketPeriod, aggregation: aggregation, rangeDays: rangeDays,
                                    scale: measure.scale, fill: true, now: now)

        let gScale = Self.goalScaleOf(t?.tracker, goal)
        var target: Double?
        if type == "reach" || type == "limit" {
            target = fromStored(jsNumberOrZero(g?["targetValue"]), scale: gScale)
        } else if type == "range" {
            target = fromStored(jsNumberOrZero(g?["max"]), scale: gScale)
        } else if type == "streak" {
            target = jsMathMax(1, jsNumberOrOne(jsNumber(g?["cadence"]?.objectValue?["timesPerPeriod"])))
        }
        func hit(_ value: Double?) -> Bool {
            // A comparison reads JS `null` as 0.
            let val = value ?? 0
            if type == "limit" { return val <= (target ?? 0) }
            if type == "range" {
                let lo = fromStored(jsNumberOrZero(g?["min"]), scale: gScale)
                return val >= lo && val <= (target ?? 0)
            }
            guard let target else { return false }
            return g?["direction"] == "decrease" ? val <= target : val >= target
        }

        let born = bornAt(t, entries)
        var marked: [(bar: GoalPeriodBar, date: Date?)] = all
            .filter { b in
                guard let date = b.date, let born else { return true }
                return nextPeriod(date, period) > born
            }
            .filter { b in b.date.map { $0 <= now } ?? true }
            .map { b in (bar: GoalPeriodBar(key: b.key, label: b.label, value: b.value, met: goal != nil ? hit(b.value) : false), date: b.date) }
        let last = marked.last
        let underWay = last?.date.map { now < nextPeriod($0, period) } ?? false
        // Met so far, for good: a streak's count or a growing reach only
        // rises (a limit, a range, an average or a "less" goal can still
        // turn).
        let settled = type == "streak" || (type == "reach" && g?["direction"] != "decrease" && g?["aggregation"] != "mean")
        var lastKept = last != nil
        if underWay, !((last?.bar.met ?? false) && settled) {
            marked.removeLast()
            lastKept = false
        }
        let bars = marked.suffix(n).map(\.bar)
        return GoalPeriodSummary(
            bars: bars, target: target, unit: measure.unit, fmt: measure.fmt, met: bars.count(where: \.met), of: bars.count,
            period: period, periodWord: Self.periodWord[period] ?? "weeks", current: underWay && lastKept)
    }

    /// `nextPeriod`: the start of the period after the one starting at `d`
    /// (local calendar arithmetic).
    func nextPeriod(_ d: Date, _ period: String) -> Date {
        switch period {
        case "week": cal.addingDays(7, to: d)
        case "month": cal.addingMonths(1, to: d)
        case "year": cal.addingYears(1, to: d)
        default: cal.addingDays(1, to: d)
        }
    }

    /// `bornAt`: when the tracker began. Its `createdAt`, or its first
    /// entry's local midnight if that is earlier, else nil.
    func bornAt(_ t: TrackerRef?, _ entries: [EntryRef]) -> Date? {
        var born = Self.instant(t?.value["createdAt"], cal: cal)
        for e in entries {
            guard let d = e.value["date"]?.stringValue, !d.isEmpty, let day = cal.parseLocal(day: d) else { continue }
            if born.map({ day < $0 }) ?? true { born = day }
        }
        return born
    }

    /// `new Date(x)` of a truthy stored value: a string as `JSDate.parse`
    /// reads one, a number (or `true`) as milliseconds since 1970, a list as
    /// the string `String(x)` gives; nil for an object, a falsy value and
    /// where the JS has an Invalid Date.
    static func instant(_ value: JSONValue?, cal: JSCalendar) -> Date? {
        guard jsTruthy(value), let value else { return nil }
        switch value {
        case .string(let text): return JSDate.parse(text, cal: cal)
        case .array: return JSDate.parse(jsString(value), cal: cal)
        case .int, .double, .bool:
            // TimeClip: past 8.64e15 ms is an Invalid Date; a fraction is cut.
            let ms = jsNumber(value)
            guard abs(ms) <= 8.64e15 else { return nil }
            return Date(timeIntervalSince1970: ms.rounded(.towardZero) / 1000)
        case .null, .object: return nil
        }
    }

    // MARK: - Fields, rollups and categories

    /// FIELD_TYPE_WORD.
    public static let fieldTypeWords = [
        "number": "Number", "text": "Text", "choice": "Choice", "rating": "Rating", "duration": "Duration",
        "toggle": "Yes or no",
    ]

    /// `fieldTypeWord`: the type word a field row prints ("Number", "Yes or
    /// no"); "Number" for a type this app does not know, or none.
    public static func fieldTypeWord(_ f: JSONObject?) -> String {
        f?["type"]?.stringValue.flatMap { fieldTypeWords[$0] } ?? "Number"
    }

    /// `fieldDetail`: the line under a field's name, "kg · step 0.5 ·
    /// required". The step is `1 / 10 ** scale`, not the field's own
    /// `step`. A field with nothing else to say shows the key a rollup
    /// writes it as.
    public static func fieldDetail(_ f: JSONObject?) -> String {
        guard let f else { return "" }
        var bits: [String] = []
        if let unit = jsTruthyText(f["unit"]) { bits.append(unit) }
        let type = f["type"]
        if type == "number" || type == "duration", jsTruthy(f["scale"]) {
            bits.append("step \(jsNumberString(1 / AgentInstructions.v8Pow10(jsNumber(f["scale"]))))")
        }
        if type == "rating" {
            // `${f.min ?? 1} to ${f.max ?? 5}`
            let min = f["min"].flatMap { $0.isNull ? nil : jsString($0) } ?? "1"
            let max = f["max"].flatMap { $0.isNull ? nil : jsString($0) } ?? "5"
            bits.append("\(min) to \(max)")
        }
        if type == "choice" {
            // (f.vocabulary || []).join(' · ') || 'no choices yet'
            let joined = (f["vocabulary"]?.arrayValue ?? []).map { $0.isNull ? "" : jsString($0) }.joined(separator: " \u{B7} ")
            bits.append(joined.isEmpty ? "no choices yet" : joined)
        }
        if jsTruthy(f["required"]) { bits.append("required") }
        if bits.isEmpty, let key = jsTruthyText(f["key"]) { bits.append(key) }
        return bits.joined(separator: " \u{B7} ")
    }

    /// `rollupDetail`: a rollup's expression with the fields' names and
    /// reading signs, "Reps × Weight". Every run of ASCII letters, digits
    /// and `_` is looked up as a key (so a literal `100` is kept as it is),
    /// then every `*` is `×` and every `/` is `÷`, a field's name's own
    /// included ("Speed (km÷h) × Time"), as the JS turns them over the
    /// whole text once the names are in.
    public static func rollupDetail(_ r: JSONObject?, fields: [JSONObject] = []) -> String {
        let expr = jsTruthyText(r?["expr"]) ?? ""
        // new Map(fields.map((f) => [f.key, f.label || f.key])): a later key wins.
        // Only a key that is text can be a match's name.
        var names = JSStringMap<JSONValue>()
        for f in fields {
            guard let key = f["key"]?.stringValue else { continue }
            names.set(key, jsTruthy(f["label"]) ? f["label"] ?? .null : .string(key))
        }
        var out = String.UnicodeScalarView()
        var word = String.UnicodeScalarView()
        // .replace(/\*/g, '×').replace(/\//g, '÷'): over the names too.
        func signed<S: Sequence<Unicode.Scalar>>(_ scalars: S) {
            for scalar in scalars {
                switch scalar {
                case "*": out.append("\u{D7}")
                case "/": out.append("\u{F7}")
                default: out.append(scalar)
                }
            }
        }
        func flush() {
            guard !word.isEmpty else { return }
            // (k) => names.get(k) || k
            let name = names[String(word)]
            if jsTruthy(name) { signed(jsString(name).unicodeScalars) } else { signed(word) }
            word = String.UnicodeScalarView()
        }
        for scalar in expr.unicodeScalars {
            let v = scalar.value
            let isWord = (v >= 0x61 && v <= 0x7A) || (v >= 0x41 && v <= 0x5A) || (v >= 0x30 && v <= 0x39) || v == 0x5F
            if isWord {
                word.append(scalar)
                continue
            }
            flush()
            signed(CollectionOfOne(scalar))
        }
        flush()
        return JSText.trim(String(out))
    }

    /// `categoryRows`: one row for each of a time tracker's categories, in
    /// its order: how many sessions it holds in all, its seconds over the
    /// seven local days ending on `now`'s, and its share of them.
    public func categoryRows(_ t: TrackerRef?, entries: [EntryRef] = [], now: Date) -> CategoryRows {
        let from = cal.dayKey(cal.addingDays(-6, to: cal.startOfDay(now)))
        var week = JSStringMap<Double>()
        var all = JSStringMap<Int>()
        var weekTotal = 0.0
        for e in entries {
            let label = jsTruthyText(e.value["choice"]) ?? ""
            let secs = jsNumberOrZero(e.value["value"])
            all.update(label, default: 0) { $0 += 1 }
            // (e.value?.date || '') >= from
            let date = jsTruthy(e.value["date"]) ? e.value["date"] ?? .string("") : .string("")
            if jsOrder(date, .string(from)).atLeast {
                week.update(label, default: 0) { $0 += secs }
                weekTotal += secs
            }
        }
        let rows = (t?.value["categories"]?.arrayValue ?? []).map { item -> CategoryRow in
            let label = jsString(item)
            let found = item.stringValue != nil
            let secs = found ? week[label] ?? 0 : 0
            let pct = weekTotal != 0 && !weekTotal.isNaN ? secs / weekTotal : 0
            return CategoryRow(label: label, sessions: found ? all[label] ?? 0 : 0, seconds: secs, pct: pct)
        }
        return CategoryRows(rows: rows, weekTotal: weekTotal, uncategorised: all[""] ?? 0, uncategorisedSeconds: week[""] ?? 0)
    }

    // MARK: - Goal equality

    /// `goalEquals`: are these two goals the same goal? It decides whether
    /// Save is offered, and nothing else. Key order does not matter, and
    /// keys the goal engine ignores for that kind of goal (`basis: 'value'`,
    /// a cadence on a reach or a range) or treats as absent (`direction:
    /// 'increase'`, a scope without a period) are no difference. A goal
    /// with no `type` is no goal.
    public static func goalEquals(_ a: Goal?, _ b: Goal?) -> Bool {
        // By code unit, as the JS compares the two texts: "é" and "e" + U+0301 differ.
        JSText.utf8Equal(stableKey(canon(a), absent: "null"), stableKey(canon(b), absent: "null"))
    }

    /// goalEquals' canonical goal, or nil for none.
    static func canon(_ goal: Goal?) -> JSONValue? {
        guard var g = goal?.raw, jsTruthy(g["type"]) else { return nil }
        if g["direction"] == "increase" { g["direction"] = nil }
        if jsTruthy(g["scope"]), !jsTruthy(g["period"]) { g["scope"] = nil }
        if g["basis"] == "value" { g["basis"] = nil }
        if jsTruthy(g["cadence"]), g["type"] == "reach" || g["type"] == "range" { g["cadence"] = nil }
        return .object(g)
    }

    /// The `stable` text of a value (05 §2.0.2), which two goals (or two
    /// form values) are equal by: an object's keys sorted by UTF-16 code
    /// unit and written bare (`{a:1,b:"x"}`), a list in order, anything else
    /// as `JSON.stringify` writes it (`null` for a JSON null). `absent` is
    /// what nil (a JS `undefined`) is written as: `"null"` in
    /// trackerSettings.js's `goalEquals`, `"undefined"` in trackerForm.js's
    /// `sameValue`. Only the value itself can be absent: a key a record
    /// does not have is not written at all.
    public static func stableKey(_ v: JSONValue?, absent: String) -> String {
        guard let v else { return absent }
        switch v {
        case .array(let items):
            return "[" + items.map { stableKey($0, absent: absent) }.joined(separator: ",") + "]"
        case .object(let object):
            let keys = object.keys.sorted { $0.utf16.lexicographicallyPrecedes($1.utf16) }
            return "{" + keys.map { "\($0):\(stableKey(object[$0], absent: absent))" }.joined(separator: ",") + "}"
        default:
            return OrderedJSON(v).stringify()
        }
    }

    // MARK: - What a tracker is

    /// `configLine`: what a tracker IS, as up to three clauses (`config`:
    /// its kind, how it is logged, and its unit or categories) and a
    /// project's progress (`status`: "3 of 5 done", its linked steps
    /// resolved from `ctx` as of `now`; without one they read as not done,
    /// with a warning). `substrate` and `method` are the draft's, which may
    /// not be the record's yet. `entries` is not read (the JS takes it).
    public func configLine(_ t: TrackerRef, entries: [EntryRef] = [], substrate: Substrate?, method: InputMethod?,
                           ctx: ProjectContext? = nil, now: Date) -> ConfigLine {
        var config: [String] = []
        var status: [String] = []
        let meta = substrate.flatMap { Kinds.substrateMeta[$0] }
        if let meta { config.append(meta.label) }
        if let mm = method.flatMap({ Kinds.inputMethodMeta[$0] }), mm.label != meta?.label { config.append(mm.label) }
        if substrate == .project {
            let count = t.value["milestones"]?.arrayValue?.count ?? 0
            if count > 0 {
                let done = project.projectSteps(t, ctx: ctx, where: "trackerSettings.configLine", now: now).done
                status.append("\(done) of \(count) done")
            }
            return ConfigLine(config: config, status: status)
        }
        let v = t.value
        if let unit = jsTruthyText(v["unit"]) {
            config.append(unit)
        } else if let n = Self.count(v["categories"]), n > 0 {
            config.append(plural(n, "category", "categories"))
        }
        return ConfigLine(config: Array(config.prefix(3)), status: status)
    }

    /// The length of a stored list; nil when the value is no list.
    static func count(_ value: JSONValue?) -> Int? {
        value?.arrayValue?.count
    }
}
