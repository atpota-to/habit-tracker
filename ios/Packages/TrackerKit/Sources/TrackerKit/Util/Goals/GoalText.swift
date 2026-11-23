import Foundation

// utils/goalText.js (04 §1.8, §2.10): a goal in words. The spec-grammar
// line a pasted spec reads back, the clause a tracker's spec line carries,
// the plain phrase a settings row prints, and the per-day pace a summing
// goal works out to. Copy follows docs/design/spec.md §7: durations as
// `1h 06m`, "3 times a week", no em dashes. A deadline is read as the LOCAL
// day it was written for.
//
// With it, the two helpers of utils/trackerSettings.js these words need
// (`goalScaleOf`, and the unit of `goalMeasure`), as 04 §2.10.5 asks.
//
// A goal and a tracker are read from their raw objects, as the JS reads
// them: a number as `Number(x)`, a word by the string it is, and what is
// printed as `String(x)` prints it. Where this is narrower than the JS, on
// purpose (none is met in a record this app writes):
// - a deadline or a project's `targetDate` that is not a string is no date,
//   and a string is read as `JSDate.parse` reads one (01 §3.6);
// - a dataset goal's `key` and a field's are strings (as `GoalEngine`);
// - a word that names a member of `Object.prototype` (a frequency, a
//   period, an aggregation or an input method of `constructor`,
//   `toString`) is in none of the word tables, where the JS finds that
//   member and prints it;
// - where the JS throws (a `vocabulary` that is not a list, a `null` among
//   a dataset's `fields`), the value is passed over.
//
// One deliberate difference (00 I-28): `fmtShort` strips trailing zeros
// only from a figure written by `toFixed`. The JS also strips them from a
// grouped number whose grouping separator is a full stop (de-DE: 1.000
// reads `1`), which is a bug of the web's.

/// utils/goalText.js in one time zone and locale.
public struct GoalText: Sendable {
    public let cal: JSCalendar
    public let locale: Locale
    /// The words of a project's due date, in the same zone as `cal`.
    public let words: DateWords

    public init(cal: JSCalendar, locale: Locale) {
        self.cal = cal
        self.locale = locale
        self.words = DateWords(locale: locale, cal: cal)
    }

    private var dates: Dates { Dates(cal: cal, locale: locale) }

    // MARK: - Word tables (verbatim)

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

    static let kindWord: [Substrate: String] = [
        .number: "Number", .time: "Time", .list: "List", .dataset: "Dataset", .game: "Game", .project: "Project",
    ]
    static let cadenceWord = ["daily": "a day", "weekly": "a week", "monthly": "a month", "yearly": "a year"]
    static let scopeWord = ["day": "a day", "week": "a week", "month": "a month", "year": "a year"]
    static let periodWord = ["daily": "day", "weekly": "week", "monthly": "month", "yearly": "year"]
    static let periodEvery = ["day": "every day", "week": "every week", "month": "every month", "rolling": "over a rolling window"]
    static let aggWord = ["latest": "latest", "sum": "in total", "mean": "on average"]
    /// `PER_DAY`: the days in each period.
    static let perDay: [String: Double] = ["day": 1, "week": 7, "month": 30.4, "year": 365]

    // MARK: - The spec line of a goal

    /// goalText.js#goalLine: a goal as one line of the SPEC grammar, which
    /// `Spec.parse` reads back: `streak weekly ×3 80%`, `reach 20 sum per week`,
    /// `limit 2 daily`, `range 7-9`. `none` without a goal.
    ///
    /// Figures are real values at `scale` (the tracker's, or a bound
    /// field's). A time goal's are durations (`reach 10h sum per week`).
    /// Any type but streak, range and limit is written as a reach.
    public func goalLine(_ g: Goal?, scale: Int = 0, substrate: Substrate? = nil) -> String {
        guard let goal = g?.raw, jsTruthy(goal["type"]) else { return "none" }
        let type = goal["type"]?.stringValue
        let b = Self.basisWords(goal)
        // (n) => substrate === 'time' ? formatDurationPadded(Math.max(0, Math.round(n))) : real(n, scale).
        // `n ?? 0`: a figure that is missing or null is 0.
        func fig(_ value: JSONValue?) -> String {
            let n = value.map { $0.isNull ? 0 : jsNumber($0) } ?? 0
            if substrate == .time { return DurationText.formatDurationPadded(jsMathMax(0, jsRound(n))) }
            return Self.num6(fromStored(n, scale: scale))
        }
        let cadence = goal["cadence"]?.objectValue ?? [:]

        if type == "streak" {
            var bits = ["streak", Self.text(cadence["frequency"]) ?? "daily"]
            if jsNumber(cadence["timesPerPeriod"]) > 1 { bits.append("\u{D7}" + jsString(cadence["timesPerPeriod"])) }
            if jsNumber(cadence["rate"]) > 0 { bits.append(jsString(cadence["rate"]) + "%") }
            return bits.joined(separator: " ")
        }
        if type == "range" { return "range \(b)\(fig(goal["min"]))-\(fig(goal["max"]))" }
        if type == "limit" {
            return JSText.trim("limit \(b)\(fig(goal["targetValue"])) \(Self.text(cadence["frequency"]) ?? "daily")")
        }

        var bits = [JSText.trim("reach \(b)\(fig(goal["targetValue"]))")]
        if let aggregation = Self.text(goal["aggregation"]) { bits.append(aggregation) }
        if goal["direction"]?.stringValue == "decrease" { bits.append("down") }
        if let start = goal["startValue"], !start.isNull { bits.append("from " + fig(start)) }
        if let deadline = Self.text(goal["deadline"]) {
            let day = dates.isoToDate(goal["deadline"]?.stringValue)
            bits.append("by " + (day.isEmpty ? JSText.utf16Prefix(deadline, 10) : day))
        }
        if let period = Self.text(goal["period"]) {
            // `${goal.rollingWindowDays || 7}d`
            let window = Self.text(goal["rollingWindowDays"]) ?? "7"
            bits.append("per " + (goal["period"]?.stringValue == "rolling" ? window + "d" : period))
        }
        if goal["scope"]?.stringValue == "overall" { bits.append("overall") }
        return bits.joined(separator: " ")
    }

    /// goalText.js#basisWords: what a goal measures, when it is not the
    /// entry's own value: `count `, `field weight `, `rollup volume `.
    private static func basisWords(_ goal: JSONObject) -> String {
        let basis = goal["basis"]
        guard jsTruthy(basis), basis?.stringValue != "value" else { return "" }
        if basis?.stringValue == "count" { return "count " }
        return JSText.collapseWS("\(jsString(basis)) \(text(goal["key"]) ?? "") ")
    }

    /// goalText.js#num6: a number with six decimals at most, `0` for what
    /// is not finite.
    private static func num6(_ x: Double) -> String {
        x.isFinite ? jsNumberString(jsRound(x * 1e6) / 1e6) : "0"
    }

    // MARK: - Run-out

    /// goalText.js#runOut: `6 weeks left`, `3 days left`, `due today`,
    /// `4 days over`: the run-out to a due date, or `""` without one. Raw
    /// milliseconds over 86 400 000, rounded (04 §2.0.1); from 14 days on,
    /// in weeks.
    ///
    /// An instance method: a date written with no offset is local time.
    public func runOut(_ targetDate: String?, now: Date) -> String {
        guard let targetDate, !targetDate.isEmpty, let end = JSDate.parse(targetDate, cal: cal) else { return "" }
        let days = jsRound((JSTime.ms(end) - JSTime.ms(now)) / JSTime.msPerDay)
        if days < 0 { return "\(jsNumberString(-days)) \(days == -1 ? "day" : "days") over" }
        if days == 0 { return "due today" }
        if days < 14 { return "\(jsNumberString(days)) \(days == 1 ? "day" : "days") left" }
        return "\(jsNumberString(jsRound(days / 7))) weeks left"
    }

    // MARK: - A tracker's spec line

    /// goalText.js#goalClause: the goal clause of a tracker's spec line:
    /// `goal 30m a day`, `goal 20 km a week`, `goal every day`,
    /// `goal 3 times a week`, `goal under 2 a day`. nil for an open tracker.
    ///
    /// A sum or a mean is spread over its period (`scope: current` with a
    /// `period`), else over its cadence; with neither, a sum is `in all`
    /// and a mean `on average`. A latest reading stands alone. As the
    /// engine reads it, a count adds up and no aggregation is a latest.
    public func goalClause(_ t: TrackerRef) -> String? {
        guard let g = t.value["goal"]?.objectValue, let typeValue = g["type"], !typeValue.isNull else { return nil }
        let type = typeValue.stringValue
        let time = t.substrate == .time
        let rawScale = t.substrate == .number ? t.value["scale"] : nil
        let scale = Scale.clamp(rawScale)
        let digits = Self.fixedDigits(rawScale)
        let unit = time ? nil : Self.text(t.value["unit"])
        let cadence = g["cadence"]?.objectValue ?? [:]
        let freq = Self.text(cadence["frequency"]) ?? "daily"
        func amount(_ value: JSONValue?) -> String {
            let r = fromStored(Self.figure(value), scale: scale)
            if time { return DurationText.formatDurationPadded(r) }
            return Self.fmtShort(r, digits: digits, locale: locale) + Self.suffix(unit)
        }

        if type == "streak" {
            let times = Self.orOne(jsNumber(cadence["timesPerPeriod"]))
            let word = Self.periodWord[freq] ?? "day"
            return times > 1 ? "goal \(jsNumberString(times)) times a \(word)" : "goal every \(word)"
        }
        if type == "range" { return "goal \(amount(g["min"])) to \(amount(g["max"]))" }
        if type == "limit" { return "goal under \(amount(g["targetValue"])) \(Self.cadenceWord[freq] ?? "a day")" }

        let head = "goal \(amount(g["targetValue"]))"
        // g.basis === 'count' ? 'sum' : g.aggregation || 'latest'
        let aggregation: String? = g["basis"]?.stringValue == "count" ? "sum"
            : jsTruthy(g["aggregation"]) ? g["aggregation"]?.stringValue : "latest"
        if aggregation == "latest" { return head }
        if g["scope"]?.stringValue == "current", let scoped = Self.scopeWord[jsString(g["period"])] { return "\(head) \(scoped)" }
        if jsTruthy(cadence["frequency"]) { return "\(head) \(Self.cadenceWord[freq] ?? "a day")" }
        return "\(head) \(aggregation == "mean" ? "on average" : "in all")"
    }

    /// goalText.js#specLine: a tracker's kind, its input in plain words, the
    /// one clause nothing else on its page says, and its goal, joined by
    /// middle dots: `Time · a timer · goal 30m a day`, `Number · an amount · km`,
    /// `Project · due Oct 31 · 6 weeks left`, `List · pick a word · Run, Swim`.
    /// `""` for no tracker.
    public func specLine(_ t: TrackerRef?, goal: Bool = true, now: Date) -> String {
        guard let t else { return "" }
        let v = t.value
        let substrate = t.substrate
        var out = [substrate.flatMap { Self.kindWord[$0] } ?? "Tracker"]
        let method = v["inputMethod"]
        if substrate != .project, let name = Self.text(method) {
            out.append(Self.inputWords[name] ?? Self.lowercased(name))
        }

        switch substrate {
        case .list?:
            // (v.vocabulary || []).filter(Boolean)
            let vocab = (v["vocabulary"]?.arrayValue ?? []).filter { jsTruthy($0) }.map { jsString($0) }
            if vocab.count > 3 {
                out.append("\(vocab.prefix(3).joined(separator: ", ")) and \(vocab.count - 3) more")
            } else if !vocab.isEmpty {
                out.append(vocab.joined(separator: ", "))
            }
        case .project?:
            if let targetDate = v["targetDate"]?.stringValue, !targetDate.isEmpty, let due = JSDate.parse(targetDate, cal: cal) {
                out.append("due " + words.string(due, .dayMonthShort))
                let left = runOut(targetDate, now: now)
                if !left.isEmpty { out.append(left) }
            }
        case .number?:
            if method?.stringValue == "rating" {
                let rating = v["rating"]?.objectValue ?? [:]
                // Number.isFinite(Number(r.min)) ? Number(r.min) : 1
                let low = jsNumber(rating["min"])
                let high = jsNumber(rating["max"])
                out.append("\(jsNumberString(low.isFinite ? low : 1)) to \(jsNumberString(high.isFinite ? high : 5))")
            } else if let unit = Self.text(v["unit"]) {
                out.append(unit)
            }
        default:
            break
        }

        if goal, let clause = goalClause(t), !clause.isEmpty { out.append(clause) }
        return out.joined(separator: " \u{B7} ")
    }

    // MARK: - A settings row

    /// goalText.js#goalWords: a goal as a plain phrase with its unit:
    /// `Reach 20 km · in total · every week`, `Streak · 3 times a week`,
    /// `Under 2 a day`, `Between 7h and 9h`.
    ///
    /// `goal` is the JS's second argument. Left out (or a bare `nil`), the
    /// tracker's own goal is read; `.some(nil)` is the JS `null`: no goal.
    public func goalWords(_ t: TrackerRef, goal: Goal?? = nil) -> String {
        let chosen: JSONObject?
        switch goal {
        case nil: chosen = t.value["goal"]?.objectValue
        case let given?: chosen = given?.raw
        }
        guard let g = chosen, jsTruthy(g["type"]) else { return "No goal, just a record" }
        let type = g["type"]?.stringValue
        let time = t.substrate == .time
        let scale = Self.goalScaleOf(t.tracker, Goal(raw: g))
        let unit = Self.measureUnit(t, g)
        func amount(_ value: JSONValue?) -> String {
            let r = fromStored(Self.figure(value), scale: scale)
            if time { return DurationText.formatDurationPadded(jsRound(r)) }
            return JSFormat.formatNum(jsRound(r * 100) / 100, locale: locale) + Self.suffix(unit)
        }
        let cadence = g["cadence"]?.objectValue ?? [:]
        let freq = Self.text(cadence["frequency"]) ?? "daily"

        if type == "streak" {
            let times = Self.orOne(jsNumber(cadence["timesPerPeriod"]))
            let head = times > 1
                ? "Streak \u{B7} \(jsNumberString(times)) times \(Self.cadenceWord[freq] ?? "a day")"
                : "Streak \u{B7} every \(Self.periodWord[freq] ?? "day")"
            return jsNumber(cadence["rate"]) > 0 ? "\(head) \u{B7} \(jsString(cadence["rate"]))% forgiving" : head
        }
        if type == "range" { return "Between \(amount(g["min"])) and \(amount(g["max"]))" }
        if type == "limit" { return "Under \(amount(g["targetValue"])) \(Self.cadenceWord[freq] ?? "a day")" }

        var bits = ["\(g["direction"]?.stringValue == "decrease" ? "Down to" : "Reach") \(amount(g["targetValue"]))"]
        if let name = Self.text(g["aggregation"]), let word = Self.aggWord[name] { bits.append(word) }
        if let name = Self.text(g["period"]), let word = Self.periodEvery[name] { bits.append(word) }
        if let deadline = Self.text(g["deadline"]) {
            let short = dates.shortDate(dates.isoToDate(g["deadline"]?.stringValue))
            bits.append("by " + (short.isEmpty ? JSText.utf16Prefix(deadline, 10) : short))
        }
        return bits.joined(separator: " \u{B7} ")
    }

    /// goalText.js#paceWords: `2.9 km a day`: what a SUM reach over a week,
    /// a month or a year works out to a day, or `""` when it has no such
    /// reading (a streak, a latest or a mean, a duration, an all-time total,
    /// a daily period).
    public func paceWords(_ t: TrackerRef, goal: Goal?) -> String {
        guard let g = goal?.raw, g["type"]?.stringValue == "reach", g["aggregation"]?.stringValue == "sum",
              let period = Self.text(g["period"]), let days = Self.perDay[period], g["period"]?.stringValue != "day",
              t.substrate != .time
        else { return "" }
        let target = fromStored(MetricMath.numberOrZero(g["targetValue"]), scale: Self.goalScaleOf(t.tracker, Goal(raw: g)))
        let per = target / days
        guard per.isFinite, per > 0 else { return "" }
        return JSFormat.formatNum(jsRound(per * 10) / 10, locale: locale) + Self.suffix(Self.measureUnit(t, g)) + " a day"
    }

    /// goalText.js#readTarget: `8.0 km`: a target with its unit, in the
    /// measure's own voice. `""` without a value.
    public static func readTarget(_ fmt: (Double) -> String, unit: String, value: Double?) -> String {
        guard let value else { return "" }
        let figure = fmt(value)
        return unit.isEmpty ? figure : "\(figure) \(unit)"
    }

    // MARK: - utils/trackerSettings.js

    /// trackerSettings.js#goalScaleOf: the decimals a goal's figures are
    /// stored with: a bound field's own, 0 for a row count or a rollup,
    /// else the tracker's. 0...6, as `fromStored` reads a scale.
    public static func goalScaleOf(_ v: TrackerValue, _ g: Goal?) -> Int {
        let basis = g?.raw["basis"]?.stringValue
        if basis == "field", jsTruthy(g?.raw["key"]) {
            guard let key = g?.raw["key"]?.stringValue else { return 0 }
            return Scale.clamp(definition(v.raw["fields"], key: key)?["scale"])
        }
        if basis == "count" || basis == "rollup" { return 0 }
        return Scale.clamp(v.raw["scale"])
    }

    /// The unit of trackerSettings.js#goalMeasure: none for time, `items`
    /// for a list, `games` for a game; a dataset's bound field's own (none
    /// for a rollup, or when the field is gone), else `rows`; otherwise the
    /// tracker's.
    public static func goalUnit(_ t: TrackerRef, _ g: Goal?) -> String {
        measureUnit(t, g?.raw) ?? ""
    }

    /// `goalMeasure(...).unit` as the JS tests it: nil where it is falsy.
    private static func measureUnit(_ t: TrackerRef, _ g: JSONObject?) -> String? {
        switch t.substrate {
        case .time?: return nil
        case .list?: return "items"
        case .game?: return "games"
        case .dataset?:
            switch g?["basis"]?.stringValue {
            case "field":
                guard let key = g?["key"]?.stringValue else { return nil }
                return text(definition(t.value["fields"], key: key)?["unit"])
            case "rollup": return nil
            default: return "rows"
            }
        case .number?, .project?, nil:
            return text(t.value["unit"])
        }
    }

    /// `(list || []).find((x) => x.key === key)`.
    private static func definition(_ list: JSONValue?, key: String) -> JSONObject? {
        for item in list?.arrayValue ?? [] {
            if let object = item.objectValue, let name = object["key"]?.stringValue, JSText.utf8Equal(name, key) {
                return object
            }
        }
        return nil
    }

    // MARK: - The small readers

    /// goalText.js#fmtShort: a target as short as it is true: `20`, not
    /// `20.0`. `digits` is how many decimals `toFixed` writes; nil is a
    /// plain `formatNum`. `""` for what is not finite.
    ///
    /// The same rule as readings.js#fmtShort, which has its own copy.
    static func fmtShort(_ n: Double, digits: Int?, locale: Locale) -> String {
        guard n.isFinite else { return "" }
        guard let digits else { return JSFormat.formatNum(n, locale: locale) }
        // s.includes('.') ? s.replace(/\.?0+$/, '') : s
        var written = jsToFixed(n, digits)
        guard written.contains(".") else { return written }
        while written.hasSuffix("0") { written.removeLast() }
        if written.hasSuffix(".") { written.removeLast() }
        return written
    }

    /// The decimals goalText.js#fmtShort writes for a tracker's `scale` as
    /// the record holds it: `scale > 0 ? toFixed(Math.min(scale, 3))`, and
    /// nil for the `formatNum` path. The JS compares the raw value, so this
    /// reads it as `Number(x)`.
    private static func fixedDigits(_ scale: JSONValue?) -> Int? {
        guard jsTruthy(scale) else { return nil }
        let n = jsNumber(scale)
        return n > 0 ? Int(Swift.min(n, 3).rounded(.towardZero)) : nil
    }

    /// `Number(raw ?? 0) || 0` of a goal's figure.
    private static func figure(_ value: JSONValue?) -> Double {
        MetricMath.numberOrZero(value.map { $0.isNull ? 0 : jsNumber($0) } ?? 0)
    }

    /// `x || 1` of a number.
    private static func orOne(_ x: Double) -> Double {
        x == 0 || x.isNaN ? 1 : x
    }

    /// The text of a value that is truthy (`String(x)`), nil for one that
    /// is not: what `x || fallback` and `if (x)` hand on.
    private static func text(_ value: JSONValue?) -> String? {
        jsTruthy(value) ? jsString(value) : nil
    }

    /// `` unit ? ` ${unit}` : '' ``.
    private static func suffix(_ unit: String?) -> String {
        unit.map { " " + $0 } ?? ""
    }

    // MOVE(2p): belongs in Util/Core/JSText.swift, where the work branch
    // already has it as `JSText.lowercased` (2p's review fix). This branch
    // was cut before that landed: once the two are merged, call that one
    // and delete this copy, with its test.

    /// JS `String#toLowerCase()`: each code point's lower-case mapping, and
    /// a capital sigma that ends a word as the final form (U+03C2).
    static func lowercased(_ s: String) -> String {
        let scalars = s.unicodeScalars
        var out = String.UnicodeScalarView()
        for index in scalars.indices {
            let scalar = scalars[index]
            if scalar == "\u{3A3}" {
                out.append(isFinalSigma(at: index, in: scalars) ? "\u{3C2}" : "\u{3C3}")
            } else {
                out.append(contentsOf: scalar.properties.lowercaseMapping.unicodeScalars)
            }
        }
        return String(out)
    }

    /// Unicode's Final_Sigma condition: the nearest character before the
    /// sigma that is not case-ignorable is a cased letter, and the nearest
    /// one after it is not.
    private static func isFinalSigma(at index: String.UnicodeScalarView.Index, in scalars: String.UnicodeScalarView) -> Bool {
        var before = index
        var precededByCased = false
        while before > scalars.startIndex {
            before = scalars.index(before: before)
            let properties = scalars[before].properties
            if properties.isCaseIgnorable { continue }
            precededByCased = properties.isCased
            break
        }
        guard precededByCased else { return false }
        var after = scalars.index(after: index)
        while after < scalars.endIndex {
            let properties = scalars[after].properties
            if !properties.isCaseIgnorable { return !properties.isCased }
            after = scalars.index(after: after)
        }
        return true
    }
}
