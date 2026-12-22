// A goal in words (docs/ios/port/04-utils-core.md §1.8, §2.10, §3.5;
// vectors §5.14; `src/utils/goalText.js`): the spec-grammar line a pasted
// spec reads back (`goalLine`), the clause a tracker's spec line carries
// (`goalClause`, `specLine`), the plain phrase a settings row prints
// (`goalWords`), the per-day pace a summing goal works out to
// (`paceWords`), a count in the tracker's own nouns (`countNouns`,
// `countText`) and the span a goal that builds over time runs
// (`goalSpan`, P9.2, D-30). Copy is spec §7's: durations as "1h 06m",
// "3 times a week", plain words for input methods.
//
// RAW READS. As `GoalEngine` and `GoalPace`, this file reads `Goal.raw` as
// the JS reads the goal: a key names a word only when it is that string
// (`=== 'sum'`), a figure goes through `Number(x)` (`jsNumber`), a value
// printed in a template is its `String()` (`jsString`), and a words table
// is looked up by the key's `String()`, own keys only (C-179).
//
// MEASURED GOALS (P8.1, 04 §0 fact 16). A goal whose figures convert
// (07 `FigureHelpers.goalFigureOpts`) prints them through 07's figures in
// the viewer's units, trailing zeros trimmed ("goal 20 km a week", "goal
// 12.43 mi a week"); anything else takes its old path.
//
// A GOAL'S DAYS (its deadline, its start) are read by `Dates.stampDay`: a
// day stamp's date, an older instant's local day in `cal`'s zone. They
// print through `GoalPace.dayText` ("Dec 31", with its year when it isn't
// `now`'s). The JS reads the real clock in `goalClause` and `goalWords`;
// here `now` is a parameter with no default (C-31).
//
// TWO HELPERS FROM trackerSettings.js (04 §2.10.5): `goalScaleOf` (the
// same rule as 07's `FigureHelpers.goalStoredScale`, which it calls) and
// `goalMeasure(...).unit` (`goalUnit`), ported here as 04 says.

import Foundation

/// `goalText.js` for one zone (`cal`), one locale and one reader (`viewer`,
/// C-138).
public struct GoalText: Sendable {
    public let cal: JSCalendar
    public let locale: Locale
    public let words: DateWords
    /// P8.1: a measured goal's figures and unit.
    public let viewer: UnitsViewer
    /// `stampDay` (prints no words).
    private let dates: Dates
    /// `countFromDay` (it reads `cal`).
    private let engine: GoalEngine

    public init(cal: JSCalendar, locale: Locale, words: DateWords, viewer: UnitsViewer) {
        self.cal = cal
        self.locale = locale
        self.words = words
        self.viewer = viewer
        self.dates = Dates(cal: cal, words: words)
        self.engine = GoalEngine(cal: cal, viewer: viewer)
    }

    // MARK: Words tables (2.10.2, verbatim)

    private static let kindWord: [Substrate: String] = [
        .number: "Number", .time: "Time", .list: "List", .dataset: "Dataset", .game: "Game", .project: "Project",
    ]

    /// `INPUT_WORDS`: each input method in plain words (data-map §1.4).
    public static let inputWords: [String: String] = [
        "toggle": "yes or no",
        "counter": "a count",
        "value": "an amount",
        "rating": "a rating",
        "timer": "an amount",
        "clock": "a timer",
        "note": "a line",
        "composer": "a page",
        "choice": "pick a word",
        "form": "rows of fields",
        "scorecard": "a game or match",
    ]

    private static let cadenceWord = ["daily": "a day", "weekly": "a week", "monthly": "a month", "yearly": "a year"]
    private static let scopeWord = ["day": "a day", "week": "a week", "month": "a month", "year": "a year"]
    private static let periodWord = ["daily": "day", "weekly": "week", "monthly": "month", "yearly": "year"]
    private static let periodEvery = ["day": "every day", "week": "every week", "month": "every month",
                                      "rolling": "over a rolling window"]
    private static let aggWord = ["latest": "latest", "sum": "in total", "mean": "on average"]
    private static let perDay: [String: Double] = ["day": 1, "week": 7, "month": 30.4, "year": 365]

    /// `TABLE[key]`: the key's `String()` (`undefined` names nothing), own
    /// keys only (C-179: `'toString'` is no key here).
    private static func lookup<T>(_ table: [String: T], _ key: JSONValue?) -> T? {
        guard let key else { return nil }
        return table[jsString(key)]
    }

    // MARK: Counts in the tracker's nouns (2.10.4, P9.2)

    /// `countNouns(t)`: what a count goal counts, in the tracker's own nouns:
    /// a journal's notes (a choice list's picks, a composer's entries), a
    /// game's matches, a workout's runs (its sport's noun), a form's rows,
    /// anything else's entries.
    public static func countNouns(_ t: TrackerRef?) -> (one: String, many: String) {
        let input = t?.value["inputMethod"]
        switch t?.substrate {
        case .list?:
            if Units.isString(input, "choice") { return ("pick", "picks") }
            if Units.isString(input, "composer") { return ("entry", "entries") }
            return ("note", "notes")
        case .game?:
            return ("match", "matches")
        case .dataset?:
            if let sp = Workout.sportOf(t) { return (sp.noun, sp.plural) }
            return ("row", "rows")
        default:
            return ("entry", "entries")
        }
    }

    /// `countText(n, t)`: "24 notes", "1 match": `Number(n) || 0` floored,
    /// never below 0, printed through `formatNum` in the tracker's nouns.
    /// `locale` is the JS's `toLocaleString(undefined, …)`, the device's.
    public static func countText(_ n: Double?, _ t: TrackerRef?, locale: Locale) -> String {
        let read = n.map { $0.isNaN ? 0 : $0 } ?? 0
        // `Math.max(0, x)`: a -0 (from `-0 || 0`, which is 0) and any
        // negative read 0.
        let floored = read.rounded(.down)
        let k = floored > 0 ? floored : 0
        let w = countNouns(t)
        return "\(JSFormat.formatNum(k, locale: locale)) \(k == 1 ? w.one : w.many)"
    }

    /// `goalSpan(tracker, g, agg, now)`: when a goal that builds over time
    /// runs, as its words end: "by Dec 31", "from Jan 1 to Dec 31" (one
    /// counting from its start), "since Jan 1"; `""` for neither, or for a
    /// goal that doesn't build over time. `agg` is how it adds up, as
    /// `GoalEngine.countFromDay` takes it (nil reads the goal's own).
    public func goalSpan(_ t: TrackerRef?, _ g: Goal?, agg: String?, now: Date) -> String {
        guard let g, GoalPace.buildsOverTime(t, g) else { return "" }
        let by = dates.stampDay(raw: g.raw["deadline"])
        let from = engine.countFromDay(g, agg: agg, tracker: t)
        if !from.isEmpty, !by.isEmpty { return "from \(dayText(from, now)) to \(dayText(by, now))" }
        if !from.isEmpty { return "since \(dayText(from, now))" }
        return by.isEmpty ? "" : "by \(dayText(by, now))"
    }

    private func dayText(_ day: String, _ now: Date) -> String {
        GoalPace.dayText(day, now: now, cal: cal, locale: locale)
    }

    // MARK: The spec grammar (2.10.1)

    /// `goalLine(goal, scale, substrate)`: a `#goal` as one line of the spec
    /// grammar (`utils/spec.js` parses it back): "streak weekly ×3 80%",
    /// "reach 20 sum per week", "limit 2 daily", "range 7-9". Figures are
    /// real values at `scale`; a time goal's are durations ("reach 10h sum
    /// per week"). `"none"` without a goal or a type.
    public func goalLine(_ g: Goal?, scale: Int = 0, substrate: Substrate? = nil) -> String {
        guard let goal = g?.raw, jsTruthy(goal["type"]) else { return "none" }
        let b = Self.basisWords(goal)
        let time = substrate == .time
        // `fig(n)`: n is the raw figure, `?? 0` applied by the caller.
        func fig(_ raw: JSONValue?) -> String {
            let n = Units.isNullish(raw) ? 0 : jsNumber(raw)
            if time {
                // `Math.max(0, Math.round(n))`: NaN stays NaN.
                let r = jsRound(n)
                return DurationText.formatDurationPadded(r.isNaN ? .nan : (r > 0 ? r : 0))
            }
            return Self.num6(fromStored(n, scale: scale))
        }
        let type = goal["type"]
        if Units.isString(type, "streak") {
            let c = goal["cadence"]?.objectValue ?? [:]
            var bits = ["streak", jsTruthy(c["frequency"]) ? jsString(c["frequency"]) : "daily"]
            if jsNumber(c["timesPerPeriod"]) > 1 { bits.append("×\(jsString(c["timesPerPeriod"]))") }
            if jsNumber(c["rate"]) > 0 { bits.append("\(jsString(c["rate"]))%") }
            return bits.joined(separator: " ")
        }
        if Units.isString(type, "range") { return "range \(b)\(fig(goal["min"]))-\(fig(goal["max"]))" }
        if Units.isString(type, "limit") {
            let freq = goal["cadence"]?.objectValue?["frequency"]
            return JSText.trim("limit \(b)\(fig(goal["targetValue"])) \(jsTruthy(freq) ? jsString(freq) : "daily")")
        }
        var bits = [JSText.trim("reach \(b)\(fig(goal["targetValue"]))")]
        if jsTruthy(goal["aggregation"]) { bits.append(jsString(goal["aggregation"])) }
        if Units.isString(goal["direction"], "decrease") { bits.append("down") }
        if !Units.isNullish(goal["startValue"]) { bits.append("from \(fig(goal["startValue"]))") }
        if jsTruthy(goal["deadline"]) {
            // A day `stampDay` can't read prints the stored text's first ten units.
            let day = dates.stampDay(raw: goal["deadline"])
            bits.append("by \(day.isEmpty ? JSText.utf16Prefix(jsString(goal["deadline"]), 10) : day)")
        }
        if jsTruthy(goal["period"]) {
            let period = goal["period"]
            if Units.isString(period, "rolling") {
                let w = goal["rollingWindowDays"]
                bits.append("per \(jsTruthy(w) ? jsString(w) : "7")d")
            } else {
                bits.append("per \(jsString(period))")
            }
        }
        if Units.isString(goal["scope"], "overall") { bits.append("overall") }
        return bits.joined(separator: " ")
    }

    /// `basisWords(goal)`: `""` for no basis or `value`, `"count "`, else
    /// `"<basis> <key> "` with every run of whitespace one space.
    private static func basisWords(_ goal: JSONObject) -> String {
        let basis = goal["basis"]
        if !jsTruthy(basis) || Units.isString(basis, "value") { return "" }
        if Units.isString(basis, "count") { return "count " }
        let key = goal["key"]
        return JSText.collapseWS("\(jsString(basis)) \(jsTruthy(key) ? jsString(key) : "") ")
    }

    /// `num6(n)`: `'0'` unless finite, else rounded to 6 places as JS prints it.
    private static func num6(_ x: Double) -> String {
        guard x.isFinite else { return "0" }
        return jsNumberString(jsRound(x * 1e6) / 1e6)
    }

    // MARK: Run-out (2.10.3)

    /// `runOut(targetDate, now)`: "6 weeks left", "3 days left", "due
    /// today", "4 days over"; `""` with no date or one that doesn't parse.
    /// The whole days are `Math.round((end - now) / 864e5)`, raw
    /// milliseconds (04 §2.0.1). `cal` reads a stored date's local forms,
    /// as `new Date(targetDate)` does.
    public static func runOut(_ targetDate: String?, now: Date, cal: JSCalendar) -> String {
        runOut(raw: targetDate.map(JSONValue.string), now: now, cal: cal)
    }

    /// `runOut` over a raw stored value, as the JS reads one: a falsy value
    /// is `""`, anything else `new Date(x)` (`jsNewDate`).
    static func runOut(raw: JSONValue?, now: Date, cal: JSCalendar) -> String {
        guard jsTruthy(raw), let end = jsNewDate(raw, cal: cal) else { return "" }
        let days = Int(jsRound(Double(JSEpoch.ms(end) - JSEpoch.ms(now)) / 864e5))
        if days < 0 { return "\(-days) \(-days == 1 ? "day" : "days") over" }
        if days == 0 { return "due today" }
        if days < 14 { return "\(days) \(days == 1 ? "day" : "days") left" }
        return "\(jsNumberString(jsRound(Double(days) / 7))) weeks left"
    }

    /// JS `new Date(x)` over a stored value: a string through the date parse
    /// (01's `JSDate`, its record forms), a number as a time value (TimeClip:
    /// truncated, nil past ±8.64e15 ms), a boolean as 0 or 1 ms, `null` as
    /// 0, an array or an object through its `String()`; nil for an Invalid
    /// Date.
    static func jsNewDate(_ raw: JSONValue?, cal: JSCalendar) -> Date? {
        let ms: Double
        switch raw {
        case nil: return nil
        case .string(let s)?: return JSDate.parse(s, cal: cal)
        case .array?, .object?: return JSDate.parse(jsString(raw), cal: cal)
        case .null?: ms = 0
        case .bool(let b)?: ms = b ? 1 : 0
        case .int?, .double?: ms = jsNumber(raw)
        }
        guard ms.isFinite, abs(ms) <= JSEpoch.maxMs else { return nil }
        let clipped = ms.rounded(.towardZero) + 0
        return Date(timeIntervalSince1970: clipped / 1000)
    }

    // MARK: The spec line (2.10.4)

    /// `goalClause(tracker)`: the goal clause of a tracker's spec line:
    /// "goal 30m a day", "goal 20 km a week", "goal every day", "goal 3
    /// times a week", "goal under 2 a day", "goal 24 books in all by Dec
    /// 31". nil for a tracker with no goal (`type` absent or null).
    public func goalClause(_ t: TrackerRef, now: Date) -> String? {
        guard let g = t.goal, !Units.isNullish(g.raw["type"]) else { return nil }
        let goal = g.raw
        let v = t.value
        let substrate = t.substrate
        let time = substrate == .time
        let scale: JSONValue = substrate == .number && jsTruthy(v["scale"]) ? v["scale"]! : .int(0)
        let unit = time || !jsTruthy(v["unit"]) ? "" : jsString(v["unit"])
        let cadence = goal["cadence"]?.objectValue
        let freq: JSONValue = jsTruthy(cadence?["frequency"]) ? cadence!["frequency"]! : .string("daily")
        // A measured goal reads in the reader's units.
        let holder = FigureHolder(t)
        let measured = !time && FigureHelpers.goalFigureOpts(holder, goal: goal) != nil
        func amount(_ raw: JSONValue?) -> String {
            if measured {
                return FigureHelpers.goalFigure(holder, goal: goal, raw: raw, FigureOpts(trim: true),
                                                viewer: viewer) ?? ""
            }
            let r = fromStored(Self.numberOr0(raw), scale: Scale.clamp(scale))
            if time { return DurationText.formatDurationPadded(r) }
            return "\(Self.fmtShort(r, scale: scale, locale: locale))\(unit.isEmpty ? "" : " \(unit)")"
        }
        let type = goal["type"]
        if Units.isString(type, "streak") {
            let times = Self.numberOr(cadence?["timesPerPeriod"], 1)
            let period = Self.lookup(Self.periodWord, freq) ?? "day"
            if times > 1 { return "goal \(jsNumberString(times)) times a \(period)" }
            return "goal every \(period)"
        }
        if Units.isString(type, "range") {
            return "goal \(amount(Self.orZero(goal["min"]))) to \(amount(Self.orZero(goal["max"])))"
        }
        if Units.isString(type, "limit") {
            return "goal under \(amount(Self.orZero(goal["targetValue"]))) \(Self.lookup(Self.cadenceWord, freq) ?? "a day")"
        }
        // A reach: a sum or a mean spreads over its period (`scope:
        // 'current'` + `period`), else its cadence; only `latest` stands
        // alone. With neither, a sum is a total over all time and a mean an
        // average. As the engine reads it: a count sums, and no aggregation
        // is a latest reading.
        let count = Units.isString(goal["basis"], "count") || substrate == .list || substrate == .game
        let agg = count ? Agg.sum : Agg(goal["aggregation"])
        let head = count
            ? "goal \(Self.countText(jsNumber(goal["targetValue"]), t, locale: locale))"
            : "goal \(amount(Self.orZero(goal["targetValue"])))"
        let span = goalSpan(t, g, agg: agg.param, now: now)
        func dated(_ words: String) -> String { span.isEmpty ? words : "\(words) \(span)" }
        if agg == .latest { return dated(head) }
        if Units.isString(goal["scope"], "current"), let scoped = Self.lookup(Self.scopeWord, goal["period"]) {
            return "\(head) \(scoped)"
        }
        if jsTruthy(cadence?["frequency"]) { return "\(head) \(Self.lookup(Self.cadenceWord, freq) ?? "a day")" }
        if !engine.countFromDay(g, agg: agg.param, tracker: t).isEmpty { return dated(head) }
        return dated("\(head) \(agg == .mean ? "on average" : "in all")")
    }

    /// `specLine(tracker, { goal, now })`: the tracker's kind, its input in
    /// plain words, the one clause nothing else on its page says, and its
    /// goal, joined by " · ": "Time · a timer · goal 30m a day", "Number ·
    /// an amount · km", "Project · due Oct 31 · 6 weeks left", "List · pick
    /// a word · Run, Swim". `""` for no tracker.
    public func specLine(_ t: TrackerRef?, goal: Bool = true, now: Date) -> String {
        guard let t else { return "" }
        let substrate = t.substrate
        let v = t.value
        var out = [substrate.flatMap { Self.kindWord[$0] } ?? "Tracker"]
        let method = v["inputMethod"]
        if jsTruthy(method), substrate != .project {
            out.append(Self.lookup(Self.inputWords, method) ?? Self.jsLowerCase(jsString(method)))
        }
        switch substrate {
        case .list?:
            // `(v.vocabulary || []).filter(Boolean)`; a vocabulary that isn't
            // a list (where the JS throws) names nothing.
            let vocab = (v["vocabulary"]?.arrayValue ?? []).filter { jsTruthy($0) }.map { jsString($0) }
            if !vocab.isEmpty {
                out.append(vocab.count > 3
                    ? "\(vocab.prefix(3).joined(separator: ", ")) and \(vocab.count - 3) more"
                    : vocab.joined(separator: ", "))
            }
        case .project?:
            if jsTruthy(v["targetDate"]), let d = Self.jsNewDate(v["targetDate"], cal: cal) {
                out.append("due \(words.string(d, .dayMonthShort))")
                let left = Self.runOut(raw: v["targetDate"], now: now, cal: cal)
                if !left.isEmpty { out.append(left) }
            }
        case .number?:
            if Units.isString(method, "rating") {
                let r = v["rating"]?.objectValue ?? [:]
                let lo = jsNumber(r["min"]), hi = jsNumber(r["max"])
                out.append("\(jsNumberString(lo.isFinite ? lo : 1)) to \(jsNumberString(hi.isFinite ? hi : 5))")
            } else if Figures.isMeasured(FigureHolder(t)) {
                out.append(Figures.figureUnit(FigureHolder(t), viewer: viewer))
            } else if jsTruthy(v["unit"]) {
                out.append(jsString(v["unit"]))
            }
        default:
            break
        }
        if goal, let clause = goalClause(t, now: now), !clause.isEmpty { out.append(clause) }
        return out.joined(separator: " · ")
    }

    // MARK: A settings row's phrase (2.10.5)

    /// `goalWords(tracker, goal)`: a goal as a plain phrase with its unit:
    /// "Reach 20 km · in total · every week", "Streak · 3 times a week",
    /// "Under 2 a day", "Between 7h and 9h", "Reach 24 books · in total ·
    /// from Jan 1 · by Dec 31". `goal` nil reads the tracker's own;
    /// `.some(nil)` is no goal ("No goal, just a record"), as is one whose
    /// `type` is falsy.
    public func goalWords(_ t: TrackerRef, goal: Goal??, now: Date) -> String {
        // `goal === undefined ? goalOf(tracker) : goal`: an outer nil reads the
        // tracker's own, an inner one is no goal.
        let chosen: Goal? = goal ?? t.goal
        guard let g = chosen, jsTruthy(g.raw["type"]) else { return "No goal, just a record" }
        let goal = g.raw
        let substrate = t.substrate
        let time = substrate == .time
        let scale = Self.goalScaleOf(t.tracker, g)
        let unit = Self.goalUnit(t, g, viewer: viewer)
        let holder = FigureHolder(t)
        let measured = !time && FigureHelpers.goalFigureOpts(holder, goal: goal) != nil
        func amount(_ raw: JSONValue?) -> String {
            if measured {
                return FigureHelpers.goalFigure(holder, goal: goal, raw: raw, FigureOpts(trim: true),
                                                viewer: viewer) ?? ""
            }
            let r = fromStored(Self.numberOr0(raw), scale: scale)
            if time { return DurationText.formatDurationPadded(jsRound(r)) }
            let n = JSFormat.formatNum(jsRound(r * 100) / 100, locale: locale)
            return unit.isEmpty ? n : "\(n) \(unit)"
        }
        let cadence = goal["cadence"]?.objectValue
        let freq: JSONValue = jsTruthy(cadence?["frequency"]) ? cadence!["frequency"]! : .string("daily")
        let type = goal["type"]
        if Units.isString(type, "streak") {
            let times = Self.numberOr(cadence?["timesPerPeriod"], 1)
            let head = times > 1
                ? "Streak · \(jsNumberString(times)) times \(Self.lookup(Self.cadenceWord, freq) ?? "a day")"
                : "Streak · every \(Self.lookup(Self.periodWord, freq) ?? "day")"
            return jsNumber(cadence?["rate"]) > 0 ? "\(head) · \(jsString(cadence?["rate"]))% forgiving" : head
        }
        if Units.isString(type, "range") {
            return "Between \(amount(Self.orZero(goal["min"]))) and \(amount(Self.orZero(goal["max"])))"
        }
        if Units.isString(type, "limit") {
            return "Under \(amount(Self.orZero(goal["targetValue"]))) \(Self.lookup(Self.cadenceWord, freq) ?? "a day")"
        }
        var bits = ["\(Units.isString(goal["direction"], "decrease") ? "Down to" : "Reach") \(amount(Self.orZero(goal["targetValue"])))"]
        if jsTruthy(goal["aggregation"]), let w = Self.lookup(Self.aggWord, goal["aggregation"]) { bits.append(w) }
        if jsTruthy(goal["period"]), let w = Self.lookup(Self.periodEvery, goal["period"]) { bits.append(w) }
        let counts = Units.isString(goal["basis"], "count") || substrate == .list || substrate == .game
        let from = engine.countFromDay(g, agg: (counts ? Agg.sum : Agg(goal["aggregation"])).param, tracker: t)
        if !from.isEmpty { bits.append("from \(dayText(from, now))") }
        let by = dates.stampDay(raw: goal["deadline"])
        if !by.isEmpty { bits.append("by \(dayText(by, now))") }
        return bits.joined(separator: " · ")
    }

    /// `paceWords(tracker, goal)`: "2.9 km a day", what a summing goal over
    /// a week, a month or a year works out to per day; `""` for anything
    /// else (a streak, a latest or mean target, a duration, an all-time
    /// total, a daily period, nothing above 0). A measured goal reads in
    /// the reader's unit at its places ("2.86 km a day", "1.78 mi a day").
    public func paceWords(_ t: TrackerRef, goal: Goal?) -> String {
        guard let g = goal, Units.isString(g.raw["type"], "reach"),
              Units.isString(g.raw["aggregation"], "sum") else { return "" }
        let period = g.raw["period"]
        guard jsTruthy(period), let days = Self.lookup(Self.perDay, period), !Units.isString(period, "day") else {
            return ""
        }
        if t.substrate == .time { return "" }
        let target = fromStored(Self.numberOr0(g.raw["targetValue"]), scale: Self.goalScaleOf(t.tracker, g))
        let per = target / days
        guard per.isFinite, per > 0 else { return "" }
        let holder = FigureHolder(t)
        if let o = FigureHelpers.goalFigureOpts(holder, goal: g.raw) {
            return "\(Figures.measuredFigure(holder, per, o, viewer: viewer) ?? "") a day"
        }
        let unit = Self.goalUnit(t, g, viewer: viewer)
        return "\(JSFormat.formatNum(jsRound(per * 10) / 10, locale: locale))\(unit.isEmpty ? "" : " \(unit)") a day"
    }

    /// `readTarget(fmt, unit, value)`: "8.0 km", a target with its unit in
    /// the measure's own voice; `""` without a value.
    public static func readTarget(_ fmt: (Double) -> String, unit: String, value: Double?) -> String {
        guard let value else { return "" }
        let f = fmt(value)
        return unit.isEmpty ? f : "\(f) \(unit)"
    }

    // MARK: trackerSettings.js helpers (2.10.5)

    /// `trackerSettings.goalScaleOf(v, goal)`: the scale a goal's figures
    /// are stored at: a field basis at that column's, a count or a rollup
    /// at 0, else the tracker's. The same rule as 07's
    /// `FigureHelpers.goalStoredScale`, clamped as every reader here
    /// clamps it (`fromStored`).
    public static func goalScaleOf(_ v: TrackerValue, _ g: Goal?) -> Int {
        FigureHelpers.goalStoredScale(FigureHolder(uri: nil, value: v.raw), goal: g?.raw)
    }

    /// `trackerSettings.goalMeasure(tracker, [], goal).unit`: the unit a
    /// goal's figures print with when they don't convert. A time tracker's
    /// none; a journal's `items`, a game's `games`; a form's column's unit
    /// (the reader's for a measured one, `""` for a column that is gone), a
    /// total's (the reader's for a measured one, else `""`), else `rows`;
    /// anything else the tracker's (the reader's for a measured amount,
    /// "km" or "mi", else its free-text unit). `viewer` reads a measured
    /// unit.
    public static func goalUnit(_ t: TrackerRef, _ g: Goal?, viewer: UnitsViewer) -> String {
        let v = t.value
        let holder = FigureHolder(t)
        // `read(base, figure)`: the figure's reader's unit when it measures.
        func read(_ base: String, _ figure: FigureOpts?) -> String {
            guard let figure, Figures.isMeasured(holder, figure) else { return base }
            return Figures.figureUnit(holder, figure, viewer: viewer)
        }
        switch t.substrate {
        case .time?: return ""
        case .list?: return "items"
        case .game?: return "games"
        case .dataset?:
            let basis = g?.raw["basis"]
            let key = g?.raw["key"]
            if Units.isString(basis, "field") {
                guard let f = findByKey(v["fields"], key) else { return "" }
                let u = f.objectValue?["unit"]
                return read(jsTruthy(u) ? jsString(u) : "", columnRef(key))
            }
            if Units.isString(basis, "rollup") {
                guard findByKey(v["rollups"], key) != nil else { return "" }
                guard case .string(let k)? = key, !k.isEmpty else { return "" }
                return read("", FigureOpts(field: .rollup(k)))
            }
            return "rows"
        default:
            return read(jsTruthy(v["unit"]) ? jsString(v["unit"]) : "", FigureOpts())
        }
    }

    /// `{ field: goal.key }` as the figures read it: a key names its column,
    /// a falsy one the tracker itself; a key that isn't a string names no
    /// column the figures can address (`FieldRef` holds strings), so it
    /// measures nothing.
    private static func columnRef(_ key: JSONValue?) -> FigureOpts? {
        if case .string(let k)? = key { return FigureOpts(field: k.isEmpty ? nil : .column(k)) }
        return jsTruthy(key) ? nil : FigureOpts()
    }

    /// `(list || []).find((x) => x.key === key)`: the first item whose `key`
    /// is `===` the goal's. A null item (where the JS throws) or a list that
    /// isn't an array names nothing.
    private static func findByKey(_ list: JSONValue?, _ key: JSONValue?) -> JSONValue? {
        guard case .array(let items)? = list else { return nil }
        return items.first { $0 != .null && Units.jsSame($0.objectValue?["key"], key) }
    }

    // MARK: Numbers

    /// How a reach adds up, as `goalClause` and `goalWords` pass it to
    /// `countFromDay`: `'sum'` for a count, else the goal's aggregation
    /// (`'latest'` when falsy). A value that isn't a string names no word
    /// (`['sum'] !== 'sum'`).
    private enum Agg: Equatable {
        case sum, latest, mean
        case other(String)
        case notText

        init(_ raw: JSONValue?) {
            guard jsTruthy(raw) else { self = .latest; return }
            guard case .string(let s)? = raw else { self = .notText; return }
            if JSText.utf8Equal(s, "sum") {
                self = .sum
            } else if JSText.utf8Equal(s, "latest") {
                self = .latest
            } else if JSText.utf8Equal(s, "mean") {
                self = .mean
            } else {
                self = .other(s)
            }
        }

        /// The `agg` handed to `countFromDay`, which reads only whether it
        /// is `"sum"`: a value that isn't a string is `""`, never `"sum"`.
        var param: String {
            switch self {
            case .sum: "sum"
            case .latest: "latest"
            case .mean: "mean"
            case .other(let s): s
            case .notText: ""
            }
        }
    }

    /// `x ?? 0`: a nullish figure is 0.
    private static func orZero(_ raw: JSONValue?) -> JSONValue? {
        Units.isNullish(raw) ? .int(0) : raw
    }

    /// `Number(x) || 0`.
    private static func numberOr0(_ raw: JSONValue?) -> Double {
        numberOr(raw, 0)
    }

    /// `Number(x) || fallback`: NaN and ±0 read the fallback.
    private static func numberOr(_ raw: JSONValue?, _ fallback: Double) -> Double {
        let n = jsNumber(raw)
        return n.isNaN || n == 0 ? fallback : n
    }

    /// JS `s.toLowerCase()`: each scalar's full lowercase mapping, as
    /// `lowercased()` gives it ("İ" is "i̇"), and a capital sigma that ends a
    /// word as a final one, which JS applies (Unicode's Final_Sigma, ICU's
    /// root casing) and `lowercased()` doesn't: "ΟΔΟΣ" is "οδος", "ΣΑΣ" is
    /// "σας". A sigma ends a word when a cased letter comes before it and none
    /// after it, case-ignorable scalars (accents, apostrophes) skipped.
    static func jsLowerCase(_ s: String) -> String {
        let scalars = Array(s.unicodeScalars)
        var out = String.UnicodeScalarView()
        for (i, u) in scalars.enumerated() {
            if u == "\u{03A3}", casedLetter(scalars, from: i, step: -1), !casedLetter(scalars, from: i, step: 1) {
                out.append("\u{03C2}")
            } else {
                // One at a time: `append(contentsOf:)` counts what is already there.
                for lower in u.properties.lowercaseMapping.unicodeScalars { out.append(lower) }
            }
        }
        return String(out)
    }

    /// Whether the first scalar from `i` (not counting it) in the direction
    /// `step` that isn't case-ignorable is a cased letter (ICU's
    /// `isFollowedByCasedLetter`).
    private static func casedLetter(_ s: [Unicode.Scalar], from i: Int, step: Int) -> Bool {
        var j = i + step
        while j >= 0, j < s.count {
            let p = s[j].properties
            if !p.isCaseIgnorable { return p.isCased }
            j += step
        }
        return false
    }

    /// `fmtShort(n, scale)`: a target as short as it is true, "20" not
    /// "20.0": `toFixed(min(scale, 3))` when the raw scale is above 0, else
    /// `formatNum`; then, when it holds a `.`, trailing zeros (and a `.`
    /// before them) dropped, as `/\.?0+$/` does. `""` for a figure that
    /// isn't finite.
    private static func fmtShort(_ n: Double, scale: JSONValue, locale: Locale) -> String {
        guard n.isFinite else { return "" }
        // `scale > 0` and `Math.min(scale, 3)` read the raw scale as a number.
        let s = jsNumber(scale)
        let text = s > 0 ? jsToFixed(n, Int(Swift.min(s, 3).rounded(.towardZero))) : JSFormat.formatNum(n, locale: locale)
        guard text.contains(".") else { return text }
        var scalars = Array(text.unicodeScalars)
        let end = scalars.count
        while let last = scalars.last, last == "0" { scalars.removeLast() }
        guard scalars.count < end else { return text }
        if scalars.last == "." { scalars.removeLast() }
        var out = String.UnicodeScalarView()
        out.append(contentsOf: scalars)
        return String(out)
    }
}
