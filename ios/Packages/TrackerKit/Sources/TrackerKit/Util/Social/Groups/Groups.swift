import Foundation

// utils/groups.js (06 §2.8, §3.7), its words, window, rule, colour, ranks,
// standing and group rows: what the Groups screen, a challenge's page and
// Home's rail print about a challenge. Joining is `GroupsJoin.swift`,
// starting one `GroupsDraft.swift`. Nothing here works out a goal (goals.js,
// through `Challenge.progress`, does): this turns a challenge record, a
// goal status and a board into words.
//
// Two lifecycles exist and both are used (06 fact 5). This file's compares
// LOCAL DAY KEYS against the date part of each stored datetime as written
// (`dayOf`, fact 6), so a challenge runs all of its last day.
// `Challenge.lifecycle` compares instants. Do not unify them.
//
// Board words name ranks, never people (fact 15): "4.4 km to 2nd".
//
// The records are read as the JS reads them, from their raw values: a
// `goal.type`, a `substrate` or an `aggregation` is compared as the string it
// is (`===`), and numbers are `Number(x)`. Where this is narrower than the
// JS, on purpose (no record this app or the web writes does it):
// - a date part of the right shape that names no day (month 00 or 13, day
//   00 or 32) counts no days: each day count the JS works out as NaN from it
//   is nil here, so `whenWords` reads "Starts soon" or "" where the JS reads
//   "Starts in NaN days" or "NaN days left" (the phase still compares the
//   strings, as the JS does);
// - an entry's `date` that is not a string is no date (04's rule), where the
//   JS compares it as a number;
// - a cadence `frequency` that names a member of `Object.prototype`
//   (`constructor`) reads as a day, and a `cadence` of `null` as none, where
//   the JS prints that member or throws;
// - a day key is exactly `YYYY-MM-DD` (`Dates.parseDayKey`): `longDay("x")`
//   reads "Invalid Date", as it does in JS, and so does a key V8's lenient
//   parser would accept (`2026-10-1`).

public enum Groups {
    /// Where a challenge's window puts today, by local days.
    public enum Phase: String, Sendable, CaseIterable {
        case upcoming, active, ended
    }

    /// How a board orders: the most first, the least first, or by progress
    /// toward a range.
    public enum RankOrder: String, Sendable, CaseIterable {
        case desc, asc, progress
    }

    /// What the AppView's public board measures for a challenge: the
    /// window's total, or the days logged.
    public enum BoardMeasure: String, Sendable, CaseIterable {
        case total, days
    }

    /// The window in whole local days (windowDays). `left` counts the days
    /// after today; `elapsed` includes today, held to the window; `startsIn`
    /// is set only while the start is ahead. Nil where the window cannot
    /// say.
    public struct WindowDays: Sendable, Hashable {
        public var total: Int?
        public var elapsed: Int?
        public var left: Int?
        public var startsIn: Int?

        public init(total: Int? = nil, elapsed: Int? = nil, left: Int? = nil, startsIn: Int? = nil) {
            self.total = total
            self.elapsed = elapsed
            self.left = left
            self.startsIn = startsIn
        }
    }

    /// What a row and the hero read for you (standingFor): `strong` in bold,
    /// then `rest`. `kind` is `rank`, `days`, `steps`, `target` or `total`.
    public struct Standing: Sendable, Hashable {
        public var strong: String
        public var rest: String
        public var kind: String

        public init(strong: String, rest: String, kind: String) {
            self.strong = strong
            self.rest = rest
            self.kind = kind
        }
    }

    /// One of your groups as a choice (groupChoices): its URI and a label no
    /// other choice shares.
    public struct GroupChoice: Sendable, Hashable {
        public var value: String
        public var label: String

        public init(value: String, label: String) {
            self.value = value
            self.label = label
        }
    }

    /// rowLine: D12's row subtitle in its parts. `words` is
    /// "<rule> · <when>" (or `rule` alone), what `rowSubtitle` answered
    /// before it was renamed (00 §5).
    public struct RowLine: Sendable, Hashable {
        public var rule: String
        public var when: String
        public var words: String

        public init(rule: String, when: String, words: String) {
            self.rule = rule
            self.when = when
            self.words = words
        }
    }

    /// NAME_MAX: a challenge's name, in Unicode scalars (`Array.from`).
    public static let nameMax = 100

    // MARK: - Small words

    /// ordinal: 1 → "1st", 2 → "2nd", 11 → "11th", 23 → "23rd". The number is
    /// cut toward zero (`1.7` is `1st`); `0` is `0th`, `-1` is `-1th`, and nil
    /// or a number that is not finite is `""`.
    public static func ordinal(_ n: Double?) -> String {
        let i = (n ?? .nan).rounded(.towardZero)
        guard i.isFinite else { return "" }
        // JS `%` keeps the sign of the left side, as truncatingRemainder does.
        let t = i.truncatingRemainder(dividingBy: 100)
        if t >= 11 && t <= 13 { return jsNumberString(i) + "th" }
        let last = i.truncatingRemainder(dividingBy: 10)
        return jsNumberString(i) + (last == 1 ? "st" : last == 2 ? "nd" : last == 3 ? "rd" : "th")
    }

    /// A rank as an ordinal.
    static func ordinal(_ rank: Int) -> String {
        ordinal(Double(rank))
    }

    /// "6 people", "1 person".
    public static func peopleWords(_ n: Int) -> String {
        plural(Double(n), "person", "people")
    }

    /// "3 members", "1 member".
    public static func memberWords(_ n: Int) -> String {
        plural(Double(n), "member")
    }

    /// joinedCount: a joined count on a card, exact below a thousand, then
    /// "1.2k" (one decimal) and "15k" (none from ten thousand). A count that
    /// is no number, or below 0, is 0.
    public static func joinedCount(_ n: Double?) -> String {
        let x = jsMathMax(0, jsNumberOrZero(n).rounded(.towardZero))
        if x < 1000 { return jsNumberString(x) }
        let k = x / 1000
        return jsNumberString(k >= 10 ? jsRound(k) : jsRound(k * 10) / 10) + "k"
    }

    // MARK: - When it runs (local days)

    /// dayOf: the day a challenge's datetime names, `YYYY-MM-DD`, or `""`:
    /// the date part as written, never moved into a zone (06 fact 6), as the
    /// scoring and the AppView's board read it.
    public static func dayOf(_ iso: String?) -> String {
        dayOf(value: iso.map(JSONValue.string))
    }

    /// dayOf of a record's value: `String(iso || '')`.
    static func dayOf(value: JSONValue?) -> String {
        guard let text = jsTruthyText(value) else { return "" }
        // `^\d{4}-\d{2}-\d{2}`: ten ASCII characters, so the first ten bytes.
        let head = text.utf8.prefix(10)
        guard head.count == 10 else { return "" }
        let key = String(decoding: head, as: UTF8.self)
        return LocalDay.isValid(key) ? key : ""
    }

    /// dayIso: a day key as the datetime a challenge stores, noon UTC on that
    /// date (`2026-11-01T12:00:00.000Z`), so its date part is the day in every
    /// reader and every zone. Nil for anything that is not exactly
    /// `YYYY-MM-DD`, or names no day (`2026-02-30`, `2026-02-29`).
    public static func dayIso(_ key: String?) -> String? {
        guard let key, LocalDay.isValid(key) else { return nil }
        let b = Array(key.utf8)
        // `new Date(...)` refuses month 0 or 13, and a day its month lacks
        // does not come back from toISOString as the same date.
        guard let year = JSTime.number(b, 0, 4), let month = JSTime.number(b, 5, 2), let day = JSTime.number(b, 8, 2),
              (1...12).contains(month), day >= 1, day <= JSTime.daysInMonth(year, month)
        else { return nil }
        return key + "T12:00:00.000Z"
    }

    /// phaseOf: upcoming before the start's day, ended after the end's day,
    /// active otherwise (all of the first and last day), by local day keys.
    public static func phaseOf(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> Phase {
        let today = cal.dayKey(now)
        let start = dayOf(value: v?.raw["startDate"])
        let end = dayOf(value: v?.raw["endDate"])
        if !start.isEmpty, jsTextAfter(start, today) { return .upcoming }
        if !end.isEmpty, jsTextAfter(today, end) { return .ended }
        return .active
    }

    /// windowDays: the window in whole local days at `now`.
    public static func windowDays(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> WindowDays {
        let today = cal.dayKey(now)
        let start = dayOf(value: v?.raw["startDate"])
        let end = dayOf(value: v?.raw["endDate"])
        let startsIn = !start.isEmpty && jsTextAfter(start, today) ? daysBetween(today, start, cal) : nil
        if start.isEmpty || end.isEmpty || jsTextAfter(start, end) {
            let left = !end.isEmpty && !jsTextAfter(today, end) ? daysBetween(today, end, cal) : nil
            return WindowDays(left: left, startsIn: startsIn)
        }
        let total = daysBetween(start, end, cal).map { $0 + 1 }
        let elapsed = total.flatMap { total in daysBetween(start, today, cal).map { max(0, min(total, $0 + 1)) } }
        let left = daysBetween(today, end, cal).map { max(0, $0) }
        return WindowDays(total: total, elapsed: elapsed, left: left, startsIn: startsIn)
    }

    /// whenWords: "13 days left", "Ends today", "Starts tomorrow",
    /// "Starts in 2 days", "Ended"; `""` when the window cannot say.
    public static func whenWords(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> String {
        let w = windowDays(v, now: now, cal: cal)
        switch phaseOf(v, now: now, cal: cal) {
        case .upcoming:
            if w.startsIn == 1 { return "Starts tomorrow" }
            if let n = w.startsIn { return "Starts in \(plural(Double(n), "day"))" }
            return "Starts soon"
        case .ended:
            return "Ended"
        case .active:
            guard let left = w.left else { return "" }
            return left == 0 ? "Ends today" : "\(plural(Double(left), "day")) left"
        }
    }

    /// longDay: "Saturday 31 October" (en-GB), in the words' locale; `""` for
    /// no key.
    public static func longDay(_ key: String, words: DateWords) -> String {
        fmtDay(key, .weekdayDayMonth, words: words)
    }

    /// dayMonth: "31 October".
    public static func dayMonth(_ key: String, words: DateWords) -> String {
        fmtDay(key, .dayMonthLong, words: words)
    }

    /// monthOf: "October".
    public static func monthOf(_ key: String, words: DateWords) -> String {
        fmtDay(key, .monthLong, words: words)
    }

    /// wholeMonth: does the window cover exactly one calendar month (1
    /// October to 31 October)?
    public static func wholeMonth(_ v: ChallengeValue?, cal: JSCalendar) -> Bool {
        let start = dayOf(value: v?.raw["startDate"])
        let end = dayOf(value: v?.raw["endDate"])
        guard !start.isEmpty, !end.isEmpty, start.utf8.prefix(7).elementsEqual(end.utf8.prefix(7)), start.hasSuffix("-01"),
              let last = cal.parseLocal(day: end)
        else { return false }
        let p = cal.parts(of: last)
        return cal.parts(of: cal.make(p.year, p.month0, p.day + 1)).day == 1
    }

    // MARK: - The rule in words

    /// fmtFor: how a challenge's figures are written. `kind` is the status
    /// type the figure belongs to: a streak's (or `days`) is a count of days,
    /// rounded; otherwise time is a duration ("1h 06m"), a number is written
    /// at its template's decimals (at most 3, "52.0"), and the rest plainly.
    /// A number figure that is not finite reads `""`; nil is JS `undefined`.
    public static func fmtFor(_ v: ChallengeValue?, kind: String? = nil, locale: Locale) -> (Double?) -> String {
        if kind == "streak" || kind == "days" {
            return { JSFormat.formatNum(jsRound(jsNumberOrZero($0)), locale: locale) }
        }
        let substrate = v?.raw["substrate"]
        if names(substrate, "time") { return { DurationText.formatDurationPadded(jsNumberOrZero($0)) } }
        if names(substrate, "number") {
            let scale = min(3, clamp6(tpl(v)["scale"]))
            return { n in
                guard let n, n.isFinite else { return "" }
                return JSLocaleNumber.fixed(n, digits: scale, locale: locale)
            }
        }
        return { JSFormat.formatNum(jsNumberOrZero($0), locale: locale) }
    }

    /// hasTarget: has the goal a real target (a figure above 0)?
    public static func hasTarget(_ v: ChallengeValue?) -> Bool {
        jsNumber(goal(v)?["targetValue"]) > 0
    }

    /// whatWords: what wins, in words: "Most km", "Reach 100 km", "Every
    /// day", "Most time", "Most entries", "Highest average", "Most steps
    /// done", "Track together". A target is written in `locale`.
    public static func whatWords(_ v: ChallengeValue?, locale: Locale) -> String {
        guard let v else { return "Track together" }
        if names(v.raw["substrate"], "project") { return "Most steps done" }
        guard let g = goal(v), let type = g["type"], jsTruthy(type) else { return "Track together" }
        let u = unitOf(v)
        if names(type, "streak") { return cadenceWords(g["cadence"]) }
        if names(type, "reach") {
            let down = names(g["direction"], "decrease")
            if hasTarget(v) { return "\(down ? "Get down to" : "Reach") \(targetWords(v, locale: locale))" }
            if names(g["aggregation"], "mean") && !countsEntries(v) { return down ? "Lowest average" : "Highest average" }
            if down { return u.isEmpty ? "Lowest total" : "Least \(u)" }
            if countsEntries(v) { return names(v.raw["substrate"], "dataset") ? "Most rows" : "Most entries" }
            if names(v.raw["substrate"], "time") { return "Most time" }
            if names(tpl(v)["inputMethod"], "toggle") { return "Most days" }
            return u.isEmpty ? "Most in total" : "Most \(u)"
        }
        if names(type, "limit") {
            if !hasTarget(v) { return "Most days without" }
            return "Under \(targetWords(v, locale: locale)) a \(perWord(g["cadence"]?.objectValue?["frequency"]))"
        }
        if names(type, "range") { return "Stay in range" }
        return "Track together"
    }

    /// ruleLine: the rule with its window: "Most km in October", "Reach 100
    /// km between 1 and 30 November" (a target reads its bounds), "Every day
    /// from 3 October", "Most km until 31 October".
    public static func ruleLine(_ v: ChallengeValue?, words: DateWords) -> String {
        let what = whatWords(v, locale: words.locale)
        let start = dayOf(value: v?.raw["startDate"])
        let end = dayOf(value: v?.raw["endDate"])
        if !start.isEmpty, !end.isEmpty {
            if wholeMonth(v, cal: words.cal) && !hasTarget(v) { return "\(what) in \(monthOf(start, words: words))" }
            let sameMonth = start.utf8.prefix(7).elementsEqual(end.utf8.prefix(7))
            // `String(parseDayKey(start).getDate())`: "NaN" for no day.
            let from = sameMonth
                ? words.cal.parseLocal(day: start).map { String(words.cal.parts(of: $0).day) } ?? "NaN"
                : dayMonth(start, words: words)
            return "\(what) between \(from) and \(dayMonth(end, words: words))"
        }
        if !end.isEmpty { return "\(what) until \(dayMonth(end, words: words))" }
        if !start.isEmpty { return "\(what) from \(dayMonth(start, words: words))" }
        return what
    }

    /// ruleSentence: D13's line under the name, each date said once: the
    /// second sentence carries the day that matters now, so the rule names
    /// only the other end ("Reach 400 km from 20 September. Ends Tuesday 20
    /// October.").
    public static func ruleSentence(_ v: ChallengeValue?, now: Date, words: DateWords) -> String {
        let phase = phaseOf(v, now: now, cal: words.cal)
        let start = dayOf(value: v?.raw["startDate"])
        let end = dayOf(value: v?.raw["endDate"])
        let what = whatWords(v, locale: words.locale)
        let month = !start.isEmpty && !end.isEmpty && wholeMonth(v, cal: words.cal) ? " in \(monthOf(start, words: words))" : ""
        if phase == .upcoming, !start.isEmpty {
            let bound = month.isEmpty ? (end.isEmpty ? "" : " until \(dayMonth(end, words: words))") : month
            return "\(what)\(bound). Starts \(longDay(start, words: words))."
        }
        if !end.isEmpty {
            let bound = month.isEmpty ? (start.isEmpty ? "" : " from \(dayMonth(start, words: words))") : month
            return "\(what)\(bound). \(phase == .ended ? "Ended" : "Ends") \(longDay(end, words: words))."
        }
        return "\(ruleLine(v, words: words))."
    }

    /// rowLine: D12's row subtitle in its two parts (the screen keeps the
    /// time whole on its own line); `ruleLine` of no goal is "Track
    /// together", so `rule` is never empty.
    public static func rowLine(_ v: ChallengeValue?, now: Date, words: DateWords) -> RowLine {
        let rule = ruleLine(v, words: words)
        let when = whenWords(v, now: now, cal: words.cal)
        return RowLine(rule: rule, when: when, words: [rule, when].filter { !$0.isEmpty }.joined(separator: " · "))
    }

    // MARK: - Colour and icon

    /// hashLabel: a stable label for a challenge nobody's tracker colours, so
    /// the same challenge always reads the same: `h = (h * 31 + c) >>> 0` over
    /// the first UTF-16 unit of each scalar, then one of the six by `h % 6`.
    public static func hashLabel(_ key: String?) -> TrackerLabel {
        var h: UInt32 = 0
        for scalar in (key ?? "").unicodeScalars {
            // `ch.charCodeAt(0)`: an astral scalar's high surrogate.
            let unit = scalar.value > 0xFFFF ? 0xD800 + ((scalar.value - 0x10000) >> 10) : scalar.value
            h = h &* 31 &+ unit
        }
        return labelIds[Int(h % UInt32(labelIds.count))]
    }

    /// challengeColor: the label a challenge paints with: its own `color` (or
    /// its template's), else the tracker you count it with (grey when that
    /// has none), else a stable pick from its address (or its name).
    public static func challengeColor(_ c: ChallengeRef?, tracker: TrackerRef? = nil) -> TrackerLabel {
        let v = c?.value ?? [:]
        if let own = labelOfField(v["color"]) ?? labelOfField(v["template"]?.objectValue?["color"]) { return own }
        if let tracker { return TrackerLabels.labelOf(tracker) ?? .grey }
        if let uri = c?.uri, !uri.isEmpty { return hashLabel(uri) }
        return hashLabel(jsTruthyText(v["name"]))
    }

    /// colorTrackerFor: the tracker a challenge takes its colour from: the
    /// one you count it with, else the first of yours that could count (so
    /// it keeps its colour when you leave), else none.
    public static func colorTrackerFor(_ c: ChallengeRef?, tracker: TrackerRef?, trackers: [TrackerRef],
                                       spaceOf: ((String?, String?) -> String?)? = nil) -> TrackerRef? {
        if let tracker { return tracker }
        guard jsTruthy(c?.value["substrate"]) else { return nil }
        return Challenge.compatibleTrackers(c, trackers: trackers, spaceOf: spaceOf).first
    }

    /// challengeGlyph: the glyph a challenge row leads with: a trophy for a
    /// race, the tracker's own for a streak (D12).
    public static func challengeGlyph(_ v: ChallengeValue?, trackerGlyph: GlyphName? = nil) -> GlyphName {
        if names(goal(v)?["type"], "streak"), let trackerGlyph { return trackerGlyph }
        return .trophy
    }

    // MARK: - Ranks, not names

    /// rankOrder: how a board orders.
    public static func rankOrder(_ v: ChallengeValue?) -> RankOrder {
        guard let g = goal(v), let type = g["type"], jsTruthy(type), !names(v?.raw["substrate"], "project") else { return .desc }
        if names(type, "limit") { return hasTarget(v) ? .asc : .desc }
        if names(type, "reach"), names(g["direction"], "decrease") { return .asc }
        if names(type, "range") { return .progress }
        return .desc
    }

    /// rankRows: a sorted copy of a board, each row with its `rank` (ties
    /// share one, "1, 2, 2, 4"). The key is `progress` on a progress board,
    /// else `current`; rows with nothing to read go last, in their order, each
    /// with a rank of its own.
    public static func rankRows(_ rows: [RankedRow], _ v: ChallengeValue?) -> [RankedRow] {
        let order = rankOrder(v)
        let keyed = rows.enumerated().map { (i: $0.offset, row: $0.element, key: num(order == .progress ? $0.element.progress : $0.element.current)) }
        let sorted = keyed.stableSorted { a, b in
            switch (a.key, b.key) {
            case (nil, nil): return a.i < b.i
            case (nil, _?): return false
            case (_?, nil): return true
            case let (ka?, kb?):
                if ka == kb { return a.i < b.i }
                return order == .asc ? ka < kb : kb < ka
            }
        }
        var rank = 0
        var prev: Double?
        return sorted.enumerated().map { i, item in
            if i == 0 || item.key != prev || item.key == nil { rank = i + 1 }
            prev = item.key
            var row = item.row
            row.rank = rank
            return row
        }
    }

    /// gapWords: the gap in ranks, never names: "4.4 km to 2nd", "6.3 km
    /// ahead of 2nd", "Level with 2nd", "Level with 1st" when everyone shares
    /// 1st; `""` alone or not on the board.
    ///
    /// `fmt` and `unit` are the caller's: a board of days passes a days
    /// formatter and `unit: ""` (06 §2.8). The unit is never written after a
    /// time challenge's figure.
    public static func gapWords(_ ranked: [RankedRow], _ v: ChallengeValue?, fmt: (Double?) -> String, unit: String) -> String {
        guard let i = ranked.firstIndex(where: \.you), let mine = num(ranked[i].current) else { return "" }
        let u = !unit.isEmpty && !names(v?.raw["substrate"], "time") ? " \(unit)" : ""
        if ranked[i].rank == 1 {
            let others = ranked.indices.filter { $0 != i }
            guard let j = others.first(where: { ranked[$0].rank > 1 }) ?? others.first else { return "" }
            let next = ranked[j]
            let gap = abs(mine - (num(next.current) ?? 0))
            return gap > 0 && next.rank > 1 ? "\(fmt(gap))\(u) ahead of \(ordinal(next.rank))" : "Level with \(ordinal(next.rank))"
        }
        guard let above = ranked[..<i].last(where: { $0.rank < ranked[i].rank }) else { return "" }
        let gap = abs((num(above.current) ?? 0) - mine)
        return gap > 0 ? "\(fmt(gap))\(u) to \(ordinal(above.rank))" : "Level with \(ordinal(above.rank))"
    }

    /// gapWords with the JS's defaults: `fmtFor(v)` (no kind) and the
    /// template's unit. A board of days must not rely on them: a time
    /// challenge's days would read as seconds ("3s to 1st").
    public static func gapWords(_ ranked: [RankedRow], _ v: ChallengeValue?, locale: Locale) -> String {
        gapWords(ranked, v, fmt: fmtFor(v, locale: locale), unit: unitOf(v))
    }

    // MARK: - Your standing without a board

    /// daysLogged: the days you logged inside the window, up to today, out
    /// of the days so far. A recorded miss (a value of 0 or less) is not a day
    /// logged unless `misses` (the AppView's board counts every day with an
    /// entry); a row, a note or a session with no value is.
    public static func daysLogged(_ entries: [EntryRef], _ v: ChallengeValue?, now: Date, misses: Bool = false,
                                  cal: JSCalendar) -> (done: Int, of: Int) {
        let today = cal.dayKey(now)
        let startDay = dayOf(value: v?.raw["startDate"])
        let endDay = dayOf(value: v?.raw["endDate"])
        let start = startDay.isEmpty ? "0000-00-00" : startDay
        let end = endDay.isEmpty ? "9999-12-31" : endDay
        let last = jsTextAfter(end, today) ? today : end
        var days = Set<[UInt16]>()
        for e in entries {
            guard let d = e.value["date"]?.stringValue, !d.isEmpty else { continue }
            if jsTextAfter(start, d) || jsTextAfter(d, last) { continue }
            if !misses, let value = e.value["value"], !value.isNull, jsNumber(value) <= 0 { continue }
            days.insert(Array(d.utf16))
        }
        return (days.count, windowDays(v, now: now, cal: cal).elapsed ?? days.count)
    }

    /// standingFor: what a row and the hero read for you, the first that
    /// applies: on a board of more than one, your rank ("3rd", "of 6"); a
    /// streak challenge with your entries, the days you logged ("17", "of
    /// 18 days"); a project, its steps; a target, "47.6" "of 100 km"; else
    /// the figure and its unit. Nil when there is nothing to read.
    public static func standingFor(v: ChallengeValue?, status: GoalStatus? = nil, board: [RankedRow]? = nil, entries: [EntryRef]? = nil,
                                   now: Date, cal: JSCalendar, locale: Locale) -> Standing? {
        if let board, let you = board.first(where: \.you), board.count > 1 {
            return Standing(strong: ordinal(you.rank), rest: "of \(board.count)", kind: "rank")
        }
        if names(goal(v)?["type"], "streak"), let entries {
            let logged = daysLogged(entries, v, now: now, cal: cal)
            return Standing(strong: String(logged.done), rest: "of \(plural(Double(logged.of), "day"))", kind: "days")
        }
        guard let status, !status.indeterminate else { return nil }
        if names(v?.raw["substrate"], "project") {
            // `Number(status.current)`: a nil figure is JS null, which is 0
            // and finite, and `String(null)` is "null".
            guard (status.current ?? 0).isFinite else { return nil }
            return Standing(strong: status.current.map(jsNumberString) ?? "null",
                            rest: "of \(plural(jsNumberOrZero(status.target), "step"))", kind: "steps")
        }
        guard let cur = num(status.current) else { return nil }
        let fmt = fmtFor(v, kind: status.type, locale: locale)
        let unit = names(v?.raw["substrate"], "time") ? "" : nonEmpty(unitOf(v)) ?? (countsEntries(v) ? (isDataset(v) ? "rows" : "entries") : "")
        if hasTarget(v) && status.type == "reach" {
            // The target as the rule writes it ("of 400 km", not "of 400.0
            // km"): a figure you reach shows its decimals, the round goal
            // doesn't.
            let tgt = num(status.target) ?? 0
            let figure = names(v?.raw["substrate"], "number") ? JSFormat.formatNum(tgt, locale: locale) : fmt(tgt)
            return Standing(strong: fmt(cur), rest: "of \(figure)\(unit.isEmpty ? "" : " \(unit)")", kind: "target")
        }
        return Standing(strong: fmt(cur), rest: unit, kind: "total")
    }

    /// boardMeasure: what the AppView's public board (sql/020) measures for a
    /// challenge, when it measures what this app scores you by: `total` (a
    /// number's reach that sums, a list's reach), `days` (a streak, read as
    /// the days logged) or nil (a mean, a latest value, a limit, a range,
    /// time, a dataset, a project, no goal).
    public static func boardMeasure(_ v: ChallengeValue?) -> BoardMeasure? {
        guard let g = goal(v), let type = g["type"], jsTruthy(type) else { return nil }
        let substrate = v?.raw["substrate"]
        let isList = names(substrate, "list")
        guard isList || names(substrate, "number") else { return nil }
        if names(type, "streak") { return .days }
        guard names(type, "reach") else { return nil }
        if isList {
            return !jsTruthy(g["aggregation"]) || names(g["aggregation"], "sum") || names(g["basis"], "count") ? .total : nil
        }
        return names(g["aggregation"], "sum") && !names(g["basis"], "count") ? .total : nil
    }

    /// boardSelfValue: your figure on the AppView's board, measured the way
    /// it measures everyone's: the days you logged in the window (every day
    /// with an entry), or your goal status's `current`. Nil without a board
    /// measure or with nothing to read.
    public static func boardSelfValue(_ v: ChallengeValue?, status: GoalStatus? = nil, entries: [EntryRef]? = nil, now: Date,
                                      cal: JSCalendar) -> Double? {
        switch boardMeasure(v) {
        case .days?:
            return entries.map { Double(daysLogged($0, v, now: now, misses: true, cal: cal).done) }
        case .total?:
            guard let status, !status.indeterminate else { return nil }
            return num(status.current)
        case nil:
            return nil
        }
    }

    /// boardValue: a board row's figure ("47.6", "1h 06m", "12"), from its
    /// status; `""` with nothing to read.
    public static func boardValue(_ v: ChallengeValue?, status: GoalStatus?, locale: Locale) -> String {
        guard let cur = num(status?.current) else { return "" }
        return fmtFor(v, kind: status?.type, locale: locale)(cur)
    }

    /// eyebrowFor: D13's eyebrow, "Public challenge · 6 people", "Private
    /// group · 3 people", "Challenge by link".
    public static func eyebrowFor(space: Bool = false, visibility: String?, count: Int? = nil) -> String {
        let what = space ? "Private group" : visibility == "unlisted" ? "Challenge by link" : "Public challenge"
        guard let count, count != 0 else { return what }
        return "\(what) · \(peopleWords(count))"
    }

    /// boardNote: the note under a board, "Totals in km, from each person’s
    /// tracker for this challenge." `days`: the board counts the days logged
    /// (the AppView's board for a streak), not the current run.
    public static func boardNote(_ v: ChallengeValue?, days: Bool = false) -> String {
        let u = unitOf(v)
        let what: String
        if names(v?.raw["substrate"], "project") {
            what = "Steps done"
        } else if names(goal(v)?["type"], "streak") {
            what = days ? "Days logged" : "Streaks in days"
        } else if names(v?.raw["substrate"], "time") {
            what = "Totals in hours and minutes"
        } else if countsEntries(v) {
            what = "Entries"
        } else {
            what = u.isEmpty ? "Totals" : "Totals in \(u)"
        }
        return "\(what), from each person’s tracker for this challenge."
    }

    /// togetherWords: a group's combined total, no shared target (D-9):
    /// "361 km together", "12h 40m together", "48 entries together"; `""`
    /// when it cannot be summed (a streak, a range, a mean, a project).
    /// Each row's figure is its status's `current`, else its own.
    public static func togetherWords(_ rows: [RankedRow], _ v: ChallengeValue?, locale: Locale) -> String {
        guard let v else { return "" }
        let g = goal(v)
        if names(g?["type"], "streak") || names(g?["type"], "range") || names(g?["aggregation"], "mean")
            || names(v.raw["substrate"], "project") {
            return ""
        }
        let values = rows.compactMap { num($0.statusCurrent ?? $0.current) }
        guard !values.isEmpty else { return "" }
        let sum = values.reduce(0, +)
        let u = names(v.raw["substrate"], "time") ? "" : nonEmpty(unitOf(v)) ?? (countsEntries(v) ? "entries" : "")
        let figure = names(v.raw["substrate"], "number")
            ? JSFormat.formatNum(jsRound(sum), locale: locale)
            : fmtFor(v, kind: "reach", locale: locale)(sum)
        return "\(figure)\(u.isEmpty ? "" : " \(u)") together"
    }

    // MARK: - Naming a group to choose it

    /// tidTime: when a TID record key was made, in whole milliseconds since
    /// 1970, or nil for anything that is not one (13 characters of the
    /// sortable base32 alphabet, lower case).
    public static func tidTime(_ key: String?) -> Double? {
        let k = Array((key ?? "").utf8)
        guard k.count == 13 else { return nil }
        var digits: [UInt64] = []
        for byte in k {
            switch byte {
            case UInt8(ascii: "2")...UInt8(ascii: "7"): digits.append(UInt64(byte - UInt8(ascii: "2")))
            case UInt8(ascii: "a")...UInt8(ascii: "z"): digits.append(UInt64(byte - UInt8(ascii: "a")) + 6)
            default: return nil
            }
        }
        // `n >> 10n` of the 65-bit number: its first eleven characters.
        let micros = digits.prefix(11).reduce(UInt64(0)) { $0 << 5 | $1 }
        // `Number(...)` rounds to the nearest double, as `Double(_:)` does.
        let ms = Double(micros) / 1000
        guard ms.isFinite, ms > 0 else { return nil }
        return ms.rounded(.down)
    }

    /// groupChoices: your groups as choices, no two alike: its name, else "A
    /// private group"; where two would read the same, the day each was made,
    /// from its TID key ("Crew, made 3 October", the local day in the words'
    /// zone and locale), else a number in order ("Crew (1)").
    ///
    /// The key is `skey`, else the last segment of the URI; an empty `skey`
    /// does not fall back (JS `??`) and reads as no time.
    public static func groupChoices(_ groups: [(uri: String, name: String?, skey: String?)], words: DateWords) -> [GroupChoice] {
        func base(_ name: String?) -> String {
            nonEmpty(JSText.trim(name ?? "")) ?? "A private group"
        }
        func made(_ g: (uri: String, name: String?, skey: String?)) -> String {
            let key = g.skey ?? g.uri.split(separator: "/", omittingEmptySubsequences: false).last.map(String.init)
            // `t ? … : ''`: a time of 0 is none.
            guard let t = tidTime(key), t != 0 else { return "" }
            return "made " + words.string(JSTime.date(ms: t), .dayMonthLong)
        }
        var counts = JSStringMap<Int>()
        for g in groups { counts.update(base(g.name), default: 0) { $0 += 1 } }
        let labels = groups.map { g -> String in
            let name = base(g.name)
            let when = (counts[name] ?? 0) > 1 ? made(g) : ""
            return when.isEmpty ? name : "\(name), \(when)"
        }
        // Still alike (made the same day, or no date): number them in order.
        var total = JSStringMap<Int>()
        for label in labels { total.update(label, default: 0) { $0 += 1 } }
        var seen = JSStringMap<Int>()
        return zip(groups, labels).map { g, label in
            guard (total[label] ?? 0) >= 2 else { return GroupChoice(value: g.uri, label: label) }
            let n = (seen[label] ?? 0) + 1
            seen.set(label, n)
            return GroupChoice(value: g.uri, label: "\(label) (\(n))")
        }
    }

    /// groupLine: D12's group row, "3 members · 361 km together" (the running
    /// challenge's words where nothing adds up).
    public static func groupLine(members: Int? = nil, together: String = "", running: String = "") -> String {
        let people = members.flatMap { $0 == 0 ? nil : memberWords($0) } ?? ""
        return [people, together.isEmpty ? running : together].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // MARK: - Underneath (shared with GroupsJoin, GroupsDraft and ChallengeEdit)

    /// LABEL_IDS: the six labels in picker order.
    private static let labelIds: [TrackerLabel] = TrackerLabels.labels.map(\.id)

    /// `` `${n} ${n === 1 ? one : many}` `` with `many = one + 's'`.
    static func plural(_ n: Double, _ one: String, _ many: String? = nil) -> String {
        "\(jsNumberString(n)) \(n == 1 ? one : many ?? one + "s")"
    }

    /// JS `x === "word"`.
    static func names(_ x: JSONValue?, _ word: String) -> Bool {
        jsStrictEquals(x, .string(word))
    }

    /// `v?.goal` as an object; a goal that is no object has no keys.
    static func goal(_ v: ChallengeValue?) -> JSONObject? {
        v?.raw["goal"]?.objectValue
    }

    /// `v?.template || {}`.
    static func tpl(_ v: ChallengeValue?) -> JSONObject {
        v?.raw["template"]?.objectValue ?? [:]
    }

    /// unitOf: `String(tpl(v).unit || '').trim()`.
    static func unitOf(_ v: ChallengeValue?) -> String {
        JSText.trim(jsTruthyText(tpl(v)["unit"]) ?? "")
    }

    /// clamp6: `Math.max(0, Math.min(6, Math.trunc(Number(s) || 0)))`, which
    /// reads a string (`"2"` is 2), unlike `Scale.clamp`.
    static func clamp6(_ s: JSONValue?) -> Int {
        clamp6(jsNumber(s))
    }

    static func clamp6(_ s: Double) -> Int {
        Int(max(0, min(6, jsNumberOrZero(s).rounded(.towardZero))))
    }

    /// countsEntries: a list or a dataset, or a goal on the count of rows.
    static func countsEntries(_ v: ChallengeValue?) -> Bool {
        let substrate = v?.raw["substrate"]
        return names(substrate, "list") || names(substrate, "dataset") || names(goal(v)?["basis"], "count")
    }

    static func isDataset(_ v: ChallengeValue?) -> Bool {
        names(v?.raw["substrate"], "dataset")
    }

    /// num: `Number.isFinite(Number(x)) && x !== null && x !== '' ? Number(x) : null`,
    /// of a figure already read.
    static func num(_ x: Double?) -> Double? {
        x.flatMap { $0.isFinite ? $0 : nil }
    }

    /// JS `s || fallback` of a string: nil for `""`.
    static func nonEmpty(_ s: String) -> String? {
        s.isEmpty ? nil : s
    }

    /// A day key formatted at its local midnight; `""` for no key and
    /// "Invalid Date" for one that names no day.
    private static func fmtDay(_ key: String, _ template: DateTemplate, words: DateWords) -> String {
        if key.isEmpty { return "" }
        guard let date = words.cal.parseLocal(day: key) else { return "Invalid Date" }
        return words.string(date, template)
    }

    /// `Math.round((parseDayKey(b) - parseDayKey(a)) / MS_DAY)`; nil where the
    /// JS has NaN (a key that names no day).
    private static func daysBetween(_ a: String, _ b: String, _ cal: JSCalendar) -> Int? {
        guard let from = cal.parseLocal(day: a), let to = cal.parseLocal(day: b) else { return nil }
        return jsInt(saturating: jsRound((JSTime.ms(to) - JSTime.ms(from)) / JSTime.msPerDay))
    }

    /// `{ daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }[freq] || 'day'`.
    private static func perWord(_ frequency: JSONValue?) -> String {
        guard let freq = jsTruthyText(frequency) else { return "day" }
        switch freq {
        case "daily": return "day"
        case "weekly": return "week"
        case "monthly": return "month"
        case "yearly": return "year"
        default: return "day"
        }
    }

    /// cadenceWords: "Every day", "Every week", "3 times a week".
    private static func cadenceWords(_ cadence: JSONValue?) -> String {
        let c = cadence?.objectValue ?? [:]
        let per = perWord(jsTruthy(c["frequency"]) ? c["frequency"] : .string("daily"))
        let times = jsMathMax(1, jsNumberOrOne(jsNumber(c["timesPerPeriod"])).rounded(.towardZero))
        if times > 1 { return "\(jsNumberString(times)) times a \(per)" }
        return per == "day" ? "Every day" : "Every \(per)"
    }

    /// targetWords: a stored target as words: "100 km", "10h", "30 entries";
    /// `""` for none.
    private static func targetWords(_ v: ChallengeValue?, locale: Locale) -> String {
        let raw = jsNumber(goal(v)?["targetValue"])
        guard raw.isFinite, raw > 0 else { return "" }
        if countsEntries(v) {
            return isDataset(v) ? plural(raw.rounded(.towardZero), "row", "rows") : plural(raw.rounded(.towardZero), "entry", "entries")
        }
        if names(v?.raw["substrate"], "time") { return DurationText.formatDurationPadded(raw) }
        let real = fromStored(raw, scale: clamp6(tpl(v)["scale"]))
        let u = unitOf(v)
        return JSFormat.formatNum(real, locale: locale) + (u.isEmpty ? "" : " \(u)")
    }

    /// `labelOf(x)` of a challenge's own `color` field (labels.js): a string
    /// is read as a label; an object as a tracker, by its `value.color`;
    /// anything else is none.
    private static func labelOfField(_ raw: JSONValue?) -> TrackerLabel? {
        switch raw {
        case .string(let text)?:
            return TrackerLabels.labelOf(text)
        case .object(let object)?:
            guard let color = object["value"]?.objectValue?["color"], !color.isNull else { return nil }
            return TrackerLabels.labelOf(jsString(color))
        default:
            return nil
        }
    }
}

/// A board row as the JS passes it around: `{ id, did?, name?, current,
/// progress?, you?, status?, rank }`, the figures real (unscaled) numbers.
/// `rank` is set by `Groups.rankRows`.
public struct RankedRow: Sendable, Hashable {
    public var id: String
    public var did: String?
    public var name: String?
    public var current: Double?
    public var progress: Double?
    public var you: Bool
    /// `r.status?.current`: `togetherWords` reads it before `current`.
    public var statusCurrent: Double?
    /// The member's tracker, which a group board's row links to (check-spaces).
    public var trackerUri: String?
    public var rank: Int

    public init(id: String, did: String? = nil, name: String? = nil, current: Double? = nil, progress: Double? = nil,
                you: Bool = false, statusCurrent: Double? = nil, trackerUri: String? = nil, rank: Int = 0) {
        self.id = id
        self.did = did
        self.name = name
        self.current = current
        self.progress = progress
        self.you = you
        self.statusCurrent = statusCurrent
        self.trackerUri = trackerUri
        self.rank = rank
    }

    /// `==` and `hash(into:)` call a NaN figure equal to itself, so a row is
    /// equal to itself.
    public static func == (a: RankedRow, b: RankedRow) -> Bool {
        a.id == b.id && a.did == b.did && a.name == b.name && a.you == b.you && a.trackerUri == b.trackerUri && a.rank == b.rank
            && FigureEquality.same(a.current, b.current) && FigureEquality.same(a.progress, b.progress)
            && FigureEquality.same(a.statusCurrent, b.statusCurrent)
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(did)
        hasher.combine(name)
        hasher.combine(you)
        hasher.combine(trackerUri)
        hasher.combine(rank)
        for figure in [current, progress, statusCurrent] { FigureEquality.hash(figure, into: &hasher) }
    }
}
