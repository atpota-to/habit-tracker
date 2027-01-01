// Groups and challenges, the reading half (docs/ios/port/06-utils-social.md
// §2.8, §3.7; vectors §5.13; `src/utils/groups.js`): when a challenge runs, in
// local days ("13 days left"); its rule in words ("Reach 100 km between 1 and
// 30 November"); ranks, never names ("4.4 km to 2nd"); your standing when there
// is no board yet; a group's combined total without a target (D-9). Joining is
// `GroupsJoin.swift`, starting one `GroupsDraft.swift`.
//
// Nothing here derives a goal: `Challenge.progress` does. These functions turn
// a challenge record, a goal status and a board of statuses into what a screen
// prints.
//
// EVERY FIGURE READS THROUGH THE TEMPLATE (D-24, D-25). A challenge's amounts
// are record numbers (base units when measured) and its template is a bare
// spec with no uri, so every viewer reads their own system and nobody reads a
// pin. A function that prints one takes a `viewer`, with no default; one that
// only asks what the template measures takes none.
//
// A WINDOW IS CALENDAR DAYS (fact 6). `dayOf` takes the date part as it is
// written, whatever the zone, and `phaseOf` compares day keys, so a challenge
// runs all of its last day for everyone, on every screen (what it stores is
// noon UTC on each: compared as an instant, it would end at noon).
//
// A TRACKER THAT STOPPED COUNTING HAS NO FIGURE (P8.3, fact 20): `standingFor`
// and `boardSelfValue` answer nil for a stopped status before anything else.
//
// A day the calendar can't read ("2026-13-45", which a record can hold and
// `dayOf` lets through) counts no days here, where the JS counts `NaN` of them
// (C-237); its words are the JS's "Invalid Date".

import Foundation

/// A board row as the web passes it around: `{ id, did?, name?, current,
/// progress?, you?, status?, trackerUri?, rank }`.
public struct RankedRow: Sendable, Hashable, Identifiable {
    public var id: String
    public var did: String?
    public var name: String?
    /// A record number: base units when the challenge measures.
    public var current: Double?
    public var progress: Double?
    public var you: Bool
    /// The row's own status's figure, which `togetherWords` reads first.
    public var statusCurrent: Double?
    /// The tracker it counts with, which a group's board links to.
    public var trackerUri: String?
    /// 1 for the first; ties share one. 0 until `Groups.rankRows` ranks it.
    public var rank: Int
    /// On yours, how many the board ranks, where only its top was read
    /// (`Groups.rankPage`).
    public var of: Int?

    public init(id: String, did: String? = nil, name: String? = nil, current: Double? = nil, progress: Double? = nil,
                you: Bool = false, statusCurrent: Double? = nil, trackerUri: String? = nil, rank: Int = 0, of: Int? = nil) {
        self.id = id
        self.did = did
        self.name = name
        self.current = current
        self.progress = progress
        self.you = you
        self.statusCurrent = statusCurrent
        self.trackerUri = trackerUri
        self.rank = rank
        self.of = of
    }
}

/// A phase where a lifecycle is read (`ChallengeReadings.paceLine`): case for
/// case, and it never fails.
public extension ChallengeLifecycle {
    init(_ phase: Groups.Phase) {
        switch phase {
        case .upcoming: self = .upcoming
        case .active: self = .active
        case .ended: self = .ended
        }
    }
}

public enum Groups {
    /// Where a challenge is in its window, by local days.
    public enum Phase: String, Sendable, CaseIterable { case upcoming, active, ended }
    /// How a board orders: most first, least first, or by progress.
    public enum RankOrder: String, Sendable { case desc, asc, progress }
    /// What the AppView's public board measures: the window's sum, or the days logged.
    public enum BoardMeasure: String, Sendable { case total, days }

    /// A window in whole local days. nil where the window can't say.
    public struct WindowDays: Sendable, Hashable {
        public var total: Int?
        /// Days so far, today included, held to the window.
        public var elapsed: Int?
        /// Days after today: 13 on the 18th of a month ending on the 31st.
        public var left: Int?
        public var startsIn: Int?

        public init(total: Int? = nil, elapsed: Int? = nil, left: Int? = nil, startsIn: Int? = nil) {
            self.total = total
            self.elapsed = elapsed
            self.left = left
            self.startsIn = startsIn
        }
    }

    /// What a row reads for you: "3rd" "of 6", "17" "of 18 days", "47.6" "km".
    public struct Standing: Sendable, Hashable {
        public var strong: String
        public var rest: String
        /// `rank`, `days`, `steps`, `target` or `total`.
        public var kind: String

        public init(strong: String, rest: String, kind: String) {
            self.strong = strong
            self.rest = rest
            self.kind = kind
        }
    }

    /// One of your groups as a choice: its space URI and a name no other shares.
    public struct GroupChoice: Sendable, Hashable, Identifiable {
        public var value: String
        public var label: String
        public var id: String { value }

        public init(value: String, label: String) {
            self.value = value
            self.label = label
        }
    }

    /// D12's row subtitle in its two parts, so a row can keep the time whole on
    /// its line; `words` is the line as it reads.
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

    // MARK: Small words

    /// 1 → "1st", 2 → "2nd", 11 → "11th", 23 → "23rd"; truncated, and '' for no
    /// number. (`FriendsGroups` has one of its own, which rounds.)
    public static func ordinal(_ n: Double?) -> String {
        guard let n, n.isFinite else { return "" }
        let i = n.rounded(.towardZero)
        let text = jsNumberString(i)
        let t = i.truncatingRemainder(dividingBy: 100)
        if t >= 11, t <= 13 { return text + "th" }
        switch i.truncatingRemainder(dividingBy: 10) {
        case 1: return text + "st"
        case 2: return text + "nd"
        case 3: return text + "rd"
        default: return text + "th"
        }
    }

    /// `` `${n} ${n === 1 ? one : many}` ``, the number as JS prints it: no grouping.
    static func plural(_ n: Double, _ one: String, _ many: String? = nil) -> String {
        "\(jsNumberString(n)) \(n == 1 ? one : many ?? one + "s")"
    }

    /// "6 people", "1 person".
    public static func peopleWords(_ n: Int) -> String { plural(Double(n), "person", "people") }

    /// "3 members".
    public static func memberWords(_ n: Int) -> String { plural(Double(n), "member") }

    /// "1.2k" for a joined count on a card; exact below a thousand.
    public static func joinedCount(_ n: Double?, locale: Locale) -> String {
        let x = max(0, Analytics.numberOr0(n).rounded(.towardZero))
        if x < 1000 { return jsNumberString(x) }
        let k = x / 1000
        return JSFormat.formatFixed(k >= 10 ? jsRound(k) : jsRound(k * 10) / 10, 1, trim: true, locale: locale) + "k"
    }

    // MARK: When it runs (local days)

    /// The day a challenge's datetime names, "YYYY-MM-DD", or '': the date part
    /// as written, the same for everyone. The scoring and the AppView's board
    /// read it the same way.
    public static func dayOf(_ iso: String?) -> String {
        guard let iso else { return "" }
        let bytes = Array(iso.utf8.prefix(10))
        guard bytes.count == 10 else { return "" }
        for (i, b) in bytes.enumerated() {
            guard i == 4 || i == 7 ? b == 0x2D : (0x30...0x39).contains(b) else { return "" }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    /// The window's first day of a challenge's record, or ''.
    static func startDay(_ v: ChallengeValue?) -> String { dayOf(Analytics.truthyString(v?.raw["startDate"])) }

    /// The window's last day, or ''.
    static func endDay(_ v: ChallengeValue?) -> String { dayOf(Analytics.truthyString(v?.raw["endDate"])) }

    /// A window's day as it can be said: '' for one that names no date
    /// ("2026-13-45", another app's).
    static func saidDay(_ key: String, cal: JSCalendar) -> String { cal.parseLocal(day: key) == nil ? "" : key }

    /// A day key as the datetime a challenge stores: noon UTC on that date, so
    /// its date part is the day in every reader and every zone. nil for a key
    /// that names no day ("2026-02-30").
    public static func dayIso(_ key: String?) -> String? {
        guard let key, let day = JSEpoch.isoDay(key), (1...12).contains(day.month), (1...31).contains(day.day) else {
            return nil
        }
        let back = JSEpoch.civil(fromDays: JSEpoch.daysFromCivil(year: day.year, month: day.month, day: day.day))
        guard back.month == day.month, back.day == day.day else { return nil }
        return key + "T12:00:00.000Z"
    }

    /// Where a challenge is, by local days: it runs all of its first and last day.
    public static func phaseOf(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> Phase {
        let today = cal.dayKey(now)
        let start = startDay(v), end = endDay(v)
        if !start.isEmpty, Analytics.precedes(today, start) { return .upcoming }
        if !end.isEmpty, Analytics.precedes(end, today) { return .ended }
        return .active
    }

    private static func daysBetween(_ a: String, _ b: String, _ cal: JSCalendar) -> Int? {
        guard let from = cal.parseLocal(day: a), let to = cal.parseLocal(day: b) else { return nil }
        return Int(jsRound(Double(JSEpoch.ms(to) - JSEpoch.ms(from)) / 86_400_000))
    }

    /// The window in whole local days.
    public static func windowDays(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> WindowDays {
        let today = cal.dayKey(now)
        let start = startDay(v), end = endDay(v)
        let startsIn = !start.isEmpty && Analytics.precedes(today, start) ? daysBetween(today, start, cal) : nil
        guard !start.isEmpty, !end.isEmpty, !Analytics.precedes(end, start) else {
            let left = !end.isEmpty && !Analytics.precedes(end, today) ? daysBetween(today, end, cal) : nil
            return WindowDays(left: left, startsIn: startsIn)
        }
        let total = daysBetween(start, end, cal).map { $0 + 1 }
        let elapsed = total.flatMap { total in
            daysBetween(start, today, cal).map { max(0, min(total, $0 + 1)) }
        }
        return WindowDays(total: total, elapsed: elapsed, left: daysBetween(today, end, cal).map { max(0, $0) },
                          startsIn: startsIn)
    }

    /// "13 days left", "Ends today", "Starts tomorrow", "Starts in 2 days",
    /// "Ended"; '' when the window can't say.
    public static func whenWords(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> String {
        let w = windowDays(v, now: now, cal: cal)
        switch phaseOf(v, now: now, cal: cal) {
        case .upcoming:
            guard let days = w.startsIn else { return "Starts soon" }
            return days == 1 ? "Starts tomorrow" : "Starts in " + plural(Double(days), "day")
        case .ended:
            return "Ended"
        case .active:
            guard let left = w.left else { return "" }
            return left == 0 ? "Ends today" : plural(Double(left), "day") + " left"
        }
    }

    private static func dayWords(_ key: String, _ template: DateTemplate, _ words: DateWords, _ cal: JSCalendar) -> String {
        if key.isEmpty { return "" }
        guard let day = cal.parseLocal(day: key) else { return JSFormat.invalidDate }
        return words.string(day, template)
    }

    /// "Saturday 31 October" (the reader's locale).
    public static func longDay(_ key: String, words: DateWords, cal: JSCalendar) -> String {
        dayWords(key, .weekdayDayMonth, words, cal)
    }

    /// "31 October".
    public static func dayMonth(_ key: String, words: DateWords, cal: JSCalendar) -> String {
        dayWords(key, .dayMonthLong, words, cal)
    }

    /// "October".
    public static func monthOf(_ key: String, words: DateWords, cal: JSCalendar) -> String {
        dayWords(key, .monthLong, words, cal)
    }

    /// Two days as a range reads them: "1" and "30 November". Inside one month
    /// the month is said once, on the side the reader's locale writes it, so
    /// where the month comes first it is "November 1" and "30". The short one
    /// is cut from `dayMonth`'s own parts (the day, and what the locale writes
    /// on its far side from the month: "30日"), so it is in the same digits and
    /// the same calendar. Both are whole across two months, where the locale's
    /// calendar names the two days' months differently, or where it writes a
    /// date some other way.
    public static func dayRange(_ start: String, _ end: String, words: DateWords, cal: JSCalendar) -> (from: String, to: String) {
        let whole = (from: dayMonth(start, words: words, cal: cal), to: dayMonth(end, words: words, cal: cal))
        guard !start.isEmpty, !end.isEmpty, start.prefix(7) == end.prefix(7),
              let first = cal.parseLocal(day: start), let last = cal.parseLocal(day: end) else { return whole }
        let a = words.parts(first, .dayMonthLong), b = words.parts(last, .dayMonthLong)
        guard let day = a.firstIndex(where: { $0.kind == .day }), let month = a.firstIndex(where: { $0.kind == .month }),
              b.firstIndex(where: { $0.kind == .day }) == day, b.firstIndex(where: { $0.kind == .month }) == month,
              a[month].value == b[month].value else { return whole }
        func said(_ parts: ArraySlice<DatePart>) -> String { parts.map(\.value).joined() }
        return month < day ? (whole.from, said(b[day...])) : (said(a[...day]), whole.to)
    }

    /// Does the window cover exactly one calendar month (1 October to 31 October)?
    public static func wholeMonth(_ v: ChallengeValue?, cal: JSCalendar) -> Bool {
        let start = startDay(v), end = endDay(v)
        guard !start.isEmpty, !end.isEmpty, start.prefix(7) == end.prefix(7), start.hasSuffix("-01"),
              let last = cal.parseLocal(day: end) else { return false }
        return cal.parts(of: cal.addingDays(1, to: last)).day == 1
    }

    // MARK: What a challenge measures

    /// A challenge read once: its goal, its template as a bare spec, and what
    /// its figures are in. Everything below asks it.
    struct Subject: Sendable {
        let v: ChallengeValue?
        let substrate: String?
        /// The template's keys (none reads as none).
        let template: JSONObject
        /// nil for no goal, or one that isn't an object.
        let goal: JSONObject?
        /// The template as the figure helpers read it: no uri, so no owner.
        let holder: FigureHolder
        /// The figures opts a challenge's amounts read through, or nil when
        /// they don't convert: free text, a streak's days, a count, time and
        /// projects.
        let measure: FigureOpts?
        /// A form's goal bound to a column or a total (the template's, or an
        /// empty one when it is gone): it reads that column's figure, never a
        /// count of rows.
        let boundColumn: JSONObject?
        /// A workout's goal on its moving time: whole seconds, read as a time
        /// challenge's are.
        let isMovingGoal: Bool
        /// A workout's sport, so a count reads "12 runs", never rows.
        let sport: Workout.Sport?

        init(_ v: ChallengeValue?) {
            self.v = v
            let substrate = v?.raw["substrate"]?.stringValue
            let template = v?.raw["template"]?.objectValue ?? [:]
            let goal = v?.raw["goal"]?.objectValue
            let holder = FigureHolder(jsObject: template)
            self.substrate = substrate
            self.template = template
            self.goal = goal
            self.holder = holder
            // JS defaults an absent goal to the template's own.
            let opts = v?.raw["goal"] == nil ? FigureHelpers.goalFigureOpts(holder)
                : FigureHelpers.goalFigureOpts(holder, goal: goal)
            self.measure = opts ?? (substrate == "number" && Figures.isMeasured(holder) ? FigureOpts() : nil)

            let bound = Self.bound(substrate, goal, template)
            self.boundColumn = bound
            let subject = WorkoutSubject(jsObject: template)
            self.isMovingGoal = bound != nil && Units.isString(goal?["basis"], "field") && Workout.isMovingField(subject, bound)
            self.sport = substrate == "dataset" ? Workout.sportOf(subject) : nil
        }

        private static func bound(_ substrate: String?, _ goal: JSONObject?, _ template: JSONObject) -> JSONObject? {
            guard substrate == "dataset", let goal, let key = goal["key"], jsTruthy(key) else { return nil }
            let list: JSONValue?
            if Units.isString(goal["basis"], "field") {
                list = template["fields"]
            } else if Units.isString(goal["basis"], "rollup") {
                list = template["rollups"]
            } else {
                return nil
            }
            for case .object(let column) in list?.arrayValue ?? [] where Units.jsSame(column["key"], key) { return column }
            return [:]
        }

        /// The goal's type; nil for none, which every rule reads as no goal.
        var type: String? { jsTruthy(goal?["type"]) ? jsString(goal?["type"]) : nil }
        var aggregation: String? { goal?["aggregation"]?.stringValue }
        var isDecrease: Bool { Units.isString(goal?["direction"], "decrease") }
        /// A real target: a reach or a limit with a figure above 0.
        var hasTarget: Bool { goal != nil && jsNumber(goal?["targetValue"]) > 0 }
        /// A limit of 0 reads the days clean, never an amount.
        var isDaysClean: Bool { type == "limit" && !hasTarget }
        var countsEntries: Bool {
            boundColumn == nil && (substrate == "list" || substrate == "dataset" || Units.isString(goal?["basis"], "count"))
        }
        /// Time, or a workout's moving time: its figures are durations.
        var isDuration: Bool { substrate == "time" || isMovingGoal }

        /// The unit its figures read in, in the viewer's system when measured.
        func unit(_ viewer: UnitsViewer) -> String {
            guard !isDuration, let measure else { return ownUnit }
            return Figures.figureUnit(holder, measure, viewer: viewer)
        }

        /// The template's (or the bound column's) own words, which no viewer
        /// changes; '' for time. What an unmeasured challenge reads in.
        var ownUnit: String {
            if isDuration { return "" }
            let unit = boundColumn == nil ? template["unit"] : boundColumn?["unit"]
            return jsTruthy(unit) ? JSText.trim(jsString(unit)) : ""
        }

        /// A measured record number as the viewer reads it; nil where it doesn't convert.
        func display(_ record: Double, _ viewer: UnitsViewer) -> Double? {
            measure.flatMap { Figures.recordToDisplay(holder, record, $0, viewer: viewer) }
        }
    }

    /// Do a challenge's figures read in the viewer's unit (a measured amount,
    /// not a count of days)? The same for every viewer, so it takes none.
    public static func challengeMeasured(_ v: ChallengeValue?) -> Bool {
        let c = Subject(v)
        return c.measure != nil && !c.isDaysClean
    }

    /// The unit a challenge's figures read in: the viewer's for a measured
    /// template ("km", "mi"), else the template's (or the bound column's) own
    /// words ("pages"); '' for time, whose figures are durations.
    public static func challengeUnit(_ v: ChallengeValue?, viewer: UnitsViewer) -> String { Subject(v).unit(viewer) }

    static func clamp6(_ s: JSONValue?) -> Int {
        Int(max(0, min(6, Analytics.numberOr0(s).rounded(.towardZero))))
    }

    /// How a challenge's figures are written: time as a duration ("1h 06m"), a
    /// number at its template's decimals ("52.0"), a measured amount in the
    /// viewer's unit at its places ("14.10" km, "8.76" mi), counts plainly.
    /// `kind` is the status type the figure belongs to; a streak's, and `days`,
    /// are a count of days. A nil figure is JS `undefined`.
    public static func fmtFor(_ v: ChallengeValue?, kind: String? = nil, locale: Locale,
                              viewer: UnitsViewer) -> @Sendable (Double?) -> String {
        format(Subject(v), kind: kind, locale: locale, viewer: viewer)
    }

    static func format(_ c: Subject, kind: String?, locale: Locale, viewer: UnitsViewer) -> @Sendable (Double?) -> String {
        if kind == "streak" || kind == "days" || (!c.isDuration && c.measure != nil && c.isDaysClean) {
            return { JSFormat.formatNum(jsRound(Analytics.numberOr0($0)), locale: locale) }
        }
        if c.isDuration { return { DurationText.formatDurationPadded(Analytics.numberOr0($0)) } }
        if let measure = c.measure {
            var opts = measure
            opts.bare = true
            let holder = c.holder, bare = opts
            return { n in
                guard let n, n.isFinite else { return "" }
                return Figures.measuredFigure(holder, n, bare, viewer: viewer) ?? ""
            }
        }
        if c.substrate == "number" {
            let scale = min(3, clamp6(c.template["scale"]))
            return { n in
                guard let n, n.isFinite else { return "" }
                return JSLocaleNumber.fixed(n, digits: scale, locale: locale)
            }
        }
        return { JSFormat.formatNum(Analytics.numberOr0($0), locale: locale) }
    }

    /// A challenge's figure with its unit, for the pace's words
    /// (`ChallengeReadings.paceLine`, D-30), as the rule and the board write it:
    /// a count in the same nouns ("12 runs", "1 entry"; a rate keeps its place,
    /// "1.1 runs"), a time or a workout's moving time as a duration
    /// ("3h 20m"), a measured amount in the viewer's unit, anything else in its
    /// own; past 100 a whole number, else one place unless `places` says. Its
    /// `amount` is the number it prints (a time's in hours), so a rate's period
    /// is picked by what the reader reads.
    ///
    /// `bare` and `trim` change nothing here. Not
    /// `FriendsGroups.challengeFigure`, which is a card's figure.
    public static func challengeFigure(_ v: ChallengeValue?, locale: Locale, viewer: UnitsViewer) -> GoalFigureFormatter {
        let c = Subject(v)
        let size: @Sendable (Double) -> Double = { abs(Analytics.numberOr0($0)) }
        let at: @Sendable (Double, Int) -> Double = { x, places in
            let power = pow(10, Double(places))
            return jsRound(x * power) / power
        }
        if c.countsEntries || c.substrate == "game" {
            let sport = c.sport
            let nouns = c.substrate == "game" ? ("match", "matches") : c.substrate == "dataset" ? ("row", "rows") : ("entry", "entries")
            return GoalFigureFormatter(text: { n, options in
                let k = options.places.map { at(size(n), $0) } ?? jsRound(size(n))
                if k.isFinite, k == k.rounded(.towardZero) {
                    return sport.map { Workout.countWords(k, $0, locale: locale) } ?? plural(k, nouns.0, nouns.1)
                }
                // A rate keeps its place: a whole one would promise too little.
                return "\(JSFormat.formatNum(k, locale: locale)) \(sport?.plural ?? nouns.1)"
            }, amount: size)
        }
        if c.isDuration {
            return GoalFigureFormatter(text: { n, _ in DurationText.formatDurationPadded(jsRound(size(n))) },
                                       amount: { size($0) / 3600 })
        }
        let converts = c.measure != nil && !c.isDaysClean
        let amount: @Sendable (Double) -> Double = { n in
            let real = size(n)
            return converts ? c.display(real, viewer) ?? real : real
        }
        let unit = c.unit(viewer)
        return GoalFigureFormatter(text: { n, options in
            let d = amount(n)
            let text = JSFormat.formatNum(at(d, options.places ?? (d >= 100 ? 0 : 1)), locale: locale)
            return unit.isEmpty ? text : "\(text) \(unit)"
        }, amount: amount)
    }

    // MARK: The rule in words

    /// Has the goal a real target (a reach or a limit with a figure above 0)?
    public static func hasTarget(_ v: ChallengeValue?) -> Bool { Subject(v).hasTarget }

    /// A stored target as words: "100 km", "10h", "30 entries".
    private static func targetWords(_ c: Subject, _ locale: Locale, _ viewer: UnitsViewer) -> String {
        let raw = jsNumber(c.goal?["targetValue"])
        guard raw.isFinite, raw > 0 else { return "" }
        if c.countsEntries {
            let n = raw.rounded(.towardZero)
            if let sport = c.sport { return Workout.countWords(n, sport, locale: locale) }
            return c.substrate == "dataset" ? plural(n, "row") : plural(n, "entry", "entries")
        }
        if c.isDuration { return DurationText.formatDurationPadded(raw) }
        if c.measure != nil,
           let figure = FigureHelpers.goalFigure(c.holder, goal: c.goal, raw: raw, FigureOpts(trim: true), viewer: viewer) {
            return figure
        }
        let scale = c.boundColumn == nil ? clamp6(c.template["scale"]) : FigureHelpers.goalStoredScale(c.holder, goal: c.goal)
        let unit = c.unit(viewer)
        let text = JSFormat.formatNum(fromStored(raw, scale: scale), locale: locale)
        return unit.isEmpty ? text : "\(text) \(unit)"
    }

    /// The period a cadence counts over, as a noun; a day for one it doesn't know.
    private static func period(_ cadence: JSONObject?) -> String {
        switch cadence?["frequency"]?.stringValue {
        case "weekly": "week"
        case "monthly": "month"
        case "yearly": "year"
        default: "day"
        }
    }

    private static func cadenceWords(_ cadence: JSONObject?) -> String {
        let times = Analytics.numberOr0(cadence?["timesPerPeriod"])
        let count = max(1, (times == 0 ? 1 : times).rounded(.towardZero))
        let per = period(cadence)
        if count > 1 { return "\(jsNumberString(count)) times a \(per)" }
        return per == "day" ? "Every day" : "Every \(per)"
    }

    /// What wins, in words: "Most km", "Reach 100 km", "Every day", "Most
    /// time", "Most entries", "Highest average", "Most steps done", "Track
    /// together".
    public static func whatWords(_ v: ChallengeValue?, locale: Locale, viewer: UnitsViewer) -> String {
        whatWords(Subject(v), locale, viewer)
    }

    private static func whatWords(_ c: Subject, _ locale: Locale, _ viewer: UnitsViewer) -> String {
        guard c.v != nil else { return "Track together" }
        if c.substrate == "project" { return "Most steps done" }
        switch c.type {
        case "streak":
            return cadenceWords(c.goal?["cadence"]?.objectValue)
        case "reach":
            let down = c.isDecrease
            if c.hasTarget { return "\(down ? "Get down to" : "Reach") \(targetWords(c, locale, viewer))" }
            if c.aggregation == "mean", !c.countsEntries { return down ? "Lowest average" : "Highest average" }
            let unit = c.unit(viewer)
            if down { return unit.isEmpty ? "Lowest total" : "Least \(unit)" }
            if c.countsEntries {
                if let sport = c.sport { return "Most \(sport.plural)" }
                return c.substrate == "dataset" ? "Most rows" : "Most entries"
            }
            if c.isDuration { return "Most time" }
            if Units.isString(c.template["inputMethod"], "toggle") { return "Most days" }
            return unit.isEmpty ? "Most in total" : "Most \(unit)"
        case "limit":
            if !c.hasTarget { return "Most days without" }
            return "Under \(targetWords(c, locale, viewer)) a \(period(c.goal?["cadence"]?.objectValue))"
        case "range":
            return "Stay in range"
        default:
            return "Track together"
        }
    }

    /// The rule with its window: "Most km in October", "Reach 100 km between 1
    /// and 30 November" (a target reads its bounds, as D14 draws it; "between
    /// November 1 and 30" where the reader's locale puts the month first,
    /// `dayRange`), "Most km until 31 October".
    public static func ruleLine(_ v: ChallengeValue?, words: DateWords, cal: JSCalendar, viewer: UnitsViewer) -> String {
        let c = Subject(v)
        let what = whatWords(c, words.locale, viewer)
        let start = saidDay(startDay(v), cal: cal), end = saidDay(endDay(v), cal: cal)
        if !start.isEmpty, !end.isEmpty {
            if wholeMonth(v, cal: cal), !c.hasTarget { return "\(what) in \(monthOf(start, words: words, cal: cal))" }
            let range = dayRange(start, end, words: words, cal: cal)
            return "\(what) between \(range.from) and \(range.to)"
        }
        if !end.isEmpty { return "\(what) until \(dayMonth(end, words: words, cal: cal))" }
        if !start.isEmpty { return "\(what) from \(dayMonth(start, words: words, cal: cal))" }
        return what
    }

    /// D13's line under the name: "Most km in October. Ends Saturday 31
    /// October." Each date is said once: the second sentence carries the day
    /// that matters now, so the rule names only the other end ("Reach 400 km
    /// from 20 September. Ends Tuesday 20 October.").
    public static func ruleSentence(_ v: ChallengeValue?, now: Date, words: DateWords, cal: JSCalendar,
                                    viewer: UnitsViewer) -> String {
        let phase = phaseOf(v, now: now, cal: cal)
        let start = saidDay(startDay(v), cal: cal), end = saidDay(endDay(v), cal: cal)
        let what = whatWords(Subject(v), words.locale, viewer)
        let month = !start.isEmpty && !end.isEmpty && wholeMonth(v, cal: cal) ? " in \(monthOf(start, words: words, cal: cal))" : ""
        if phase == .upcoming, !start.isEmpty {
            let until = month.isEmpty && !end.isEmpty ? " until \(dayMonth(end, words: words, cal: cal))" : month
            return "\(what)\(until). Starts \(longDay(start, words: words, cal: cal))."
        }
        if !end.isEmpty {
            let from = month.isEmpty && !start.isEmpty ? " from \(dayMonth(start, words: words, cal: cal))" : month
            return "\(what)\(from). \(phase == .ended ? "Ended" : "Ends") \(longDay(end, words: words, cal: cal))."
        }
        return ruleLine(v, words: words, cal: cal, viewer: viewer) + "."
    }

    /// D12's row subtitle: "Most km in October · 13 days left".
    public static func rowLine(_ v: ChallengeValue?, now: Date, words: DateWords, cal: JSCalendar,
                               viewer: UnitsViewer) -> RowLine {
        let rule = ruleLine(v, words: words, cal: cal, viewer: viewer)
        let when = whenWords(v, now: now, cal: cal)
        return RowLine(rule: rule, when: when, words: when.isEmpty ? rule : "\(rule) · \(when)")
    }

    // MARK: Colour and icon

    /// A stable label for a challenge nobody's tracker colours: the same one
    /// always reads the same. One of the six, never grey (C-23).
    public static func hashLabel(_ key: String?) -> TrackerLabel {
        var h: UInt32 = 0
        // JS walks code points and takes each one's first UTF-16 unit.
        for scalar in (key ?? "").unicodeScalars {
            h = h &* 31 &+ UInt32(scalar.utf16.first ?? 0)
        }
        return TrackerLabels.ids[Int(h % UInt32(TrackerLabels.ids.count))]
    }

    /// The label a challenge paints with (a label id, or "grey"): its own
    /// `color`, or its template's, else the tracker you count it with (Autumn
    /// kilometres wears Run's brick), else a stable pick from its address.
    public static func challengeColor(_ c: ChallengeRef?, tracker: TrackerRef? = nil) -> String {
        func label(_ v: JSONValue?) -> TrackerLabel? { v.flatMap { $0.isNull ? nil : TrackerLabels.labelOf(jsString($0)) } }
        let v = c?.value ?? [:]
        if let own = label(v["color"]) ?? label(v["template"]?.objectValue?["color"]) { return own.rawValue }
        if let tracker { return TrackerLabels.colorIdOf(tracker).rawValue }
        let uri = c?.uri ?? ""
        return hashLabel(uri.isEmpty ? Analytics.truthyString(v["name"]) : uri).rawValue
    }

    /// The tracker a challenge takes its colour from: the one you count it
    /// with, else the first of yours that could count (so it keeps its colour
    /// when you leave), else none.
    public static func colorTrackerFor(_ c: ChallengeRef?, tracker: TrackerRef?, trackers: [TrackerRef],
                                       spaceOf: ((String?, String?) -> String?)? = nil) -> TrackerRef? {
        if let tracker { return tracker }
        guard let c, jsTruthy(c.value["substrate"]) else { return nil }
        return Challenge.compatibleTrackers(c, trackers: trackers, spaceOf: spaceOf).first
    }

    /// `challengeEmoji(v, trackerEmoji)`: the emoji a challenge's row leads
    /// with: the trophy for a race, the tracker's own for a streak (D12,
    /// D-37).
    public static func challengeEmoji(_ v: ChallengeValue?, trackerEmoji: String? = nil) -> String {
        guard Subject(v).type == "streak", let trackerEmoji, !trackerEmoji.isEmpty else { return TrackerGlyph.trophyEmoji }
        return trackerEmoji
    }

    // MARK: Ranks, not names (spec 2.5)

    public static func rankOrder(_ v: ChallengeValue?) -> RankOrder { rankOrder(Subject(v)) }

    private static func rankOrder(_ c: Subject) -> RankOrder {
        guard let type = c.type, c.substrate != "project" else { return .desc }
        if type == "limit" { return c.hasTarget ? .asc : .desc }
        if type == "reach", c.isDecrease { return .asc }
        return type == "range" ? .progress : .desc
    }

    /// `num(x)`: a finite number, or none.
    private static func finite(_ x: Double?) -> Double? { x.flatMap { $0.isFinite ? $0 : nil } }

    /// A board's rows in order, each with its `rank`; ties share one, as
    /// "1, 2, 2, 4". Rows with nothing to read go last.
    public static func rankRows(_ rows: [RankedRow], _ v: ChallengeValue?) -> [RankedRow] {
        let order = rankOrder(v)
        func key(_ r: RankedRow) -> Double? { finite(order == .progress ? r.progress : r.current) }
        var sorted = rows.stableSorted { a, b in
            switch (key(a), key(b)) {
            case (nil, nil), (nil, _?): false
            case (_?, nil): true
            case (let a?, let b?): order == .asc ? a < b : b < a
            }
        }
        var rank = 0
        var previous: Double?
        for i in sorted.indices {
            let k = key(sorted[i])
            if i == 0 || k == nil || k != previous { rank = i + 1 }
            previous = k
            sorted[i].rank = rank
        }
        return sorted
    }

    /// A board of which only the top was read, ranked: `of` is how many are on
    /// the whole of it, `place` where you stand when you are past the ones
    /// read. Your row says both, and stays off where your place couldn't be
    /// read: last of the ones read isn't last of all. A board read whole is
    /// `rankRows`'.
    public static func rankPage(_ rows: [RankedRow], _ v: ChallengeValue?, of: Int = 0, place: Int? = nil) -> [RankedRow] {
        var ranked = rankRows(rows, v)
        guard of > ranked.count(where: { !$0.you }) + 1, let i = ranked.firstIndex(where: \.you) else { return ranked }
        // Someone who was read stands after you, or level: your rank is the board's.
        let among = i < ranked.count - 1 || (i > 0 && ranked[i - 1].rank == ranked[i].rank)
        if !among {
            guard let place else { return ranked.filter { !$0.you } }
            ranked[i].rank = max(ranked[i].rank, place)
        }
        ranked[i].of = of
        return ranked
    }

    /// A board's ranked rows as `Standings` draws them: rank, name (yours is
    /// "You"), the figure, the bar's fraction of the leader. A figure that
    /// couldn't be read has no value and no bar, and never counts as the
    /// leader's. `days` prints days, whatever the goal (a board of days
    /// logged); `hrefFor` links a member's row (none for yours).
    public static func boardRows(_ ranked: [RankedRow], _ v: ChallengeValue?, days: Bool = false,
                                 hrefFor: ((String, RankedRow) -> String?)? = nil, locale: Locale, viewer: UnitsViewer) -> [GroupBoardRow] {
        let leastWins = rankOrder(v) == .asc
        let known = ranked.compactMap { finite($0.current) }
        let top = (leastWins ? known.min() : known.max()) ?? 0
        let streak = Units.isString(v?.raw["goal"]?.objectValue?["type"], "streak")
        let fmt = fmtFor(v, kind: days || streak ? "streak" : "reach", locale: locale, viewer: viewer)
        return ranked.map { r in
            let current = finite(r.current), did = r.did ?? ""
            let fraction = current.map { leastWins ? ($0 > 0 ? top / $0 : 1) : top > 0 ? $0 / top : 0 }
            return GroupBoardRow(id: r.id.isEmpty ? did : r.id, rank: r.rank,
                                 name: r.you ? "You" : r.name.flatMap { $0.isEmpty ? nil : $0 } ?? "A member",
                                 value: current.map(fmt) ?? "", fraction: fraction.map { max(0, min(1, $0)) }, you: r.you,
                                 href: r.you || did.isEmpty ? nil : hrefFor?(did, r))
        }
    }

    /// The gap in ranks, never names: "4.4 km to 2nd", "6.3 km ahead of 2nd",
    /// "Level with 2nd", "Level with 1st" when everyone shares 1st; '' alone
    /// or not on the board. It is to the nearest figure that could be read.
    ///
    /// A nil `fmt` is the challenge's own, a nil `unit` its unit. A board of
    /// days passes a days formatter and an empty unit: the challenge's own
    /// would write a time challenge's days as seconds.
    ///
    /// A measured gap is the difference of what each figure reads as, never a
    /// base gap converted (°F is affine: a 2 °C gap reads 3.6 °F). Whether two
    /// are level is still the record figures'.
    public static func gapWords(_ ranked: [RankedRow], _ v: ChallengeValue?, fmt: ((Double?) -> String)? = nil,
                                unit: String? = nil, locale: Locale, viewer: UnitsViewer) -> String {
        let ranked = ranked.filter { finite($0.current) != nil }
        guard let i = ranked.firstIndex(where: \.you), let mine = finite(ranked[i].current) else { return "" }
        let c = Subject(v)
        let unit = unit ?? c.unit(viewer)
        let suffix = !unit.isEmpty && c.substrate != "time" ? " \(unit)" : ""
        let opts = !suffix.isEmpty && !c.isDaysClean ? c.measure : nil
        let write = fmt ?? format(c, kind: nil, locale: locale, viewer: viewer)
        func gapText(_ a: Double, _ b: Double) -> String {
            guard let opts else { return write(abs(a - b)) + suffix }
            let gap = abs((c.display(a, viewer) ?? 0) - (c.display(b, viewer) ?? 0))
            return Figures.displayNumberText(c.holder, gap, opts, viewer: viewer) + suffix
        }
        let you = ranked[i]
        if you.rank == 1 {
            let others = ranked.indices.lazy.filter { $0 != i }
            guard let j = others.first(where: { ranked[$0].rank > 1 }) ?? others.first else { return "" }
            let next = ranked[j]
            let other = finite(next.current) ?? 0
            let place = ordinal(Double(next.rank))
            return abs(mine - other) > 0 && next.rank > 1 ? "\(gapText(mine, other)) ahead of \(place)" : "Level with \(place)"
        }
        guard let above = ranked[..<i].last(where: { $0.rank < you.rank }) else { return "" }
        let other = finite(above.current) ?? 0
        let place = ordinal(Double(above.rank))
        return abs(other - mine) > 0 ? "\(gapText(other, mine)) to \(place)" : "Level with \(place)"
    }

    // MARK: Your standing without a board

    /// The days you logged inside the window, up to today, out of the days so
    /// far. A recorded miss (a 0) is not a day logged; a row, a note or a
    /// session is. `misses` counts a day with any entry, as the AppView's board
    /// does (sql/020's `days_logged`).
    public static func daysLogged(_ entries: [EntryRef], _ v: ChallengeValue?, now: Date, misses: Bool = false,
                                  cal: JSCalendar) -> (done: Int, of: Int) {
        let today = cal.dayKey(now)
        let from = startDay(v), to = endDay(v)
        let start = from.isEmpty ? "0000-00-00" : from
        let end = to.isEmpty ? "9999-12-31" : to
        let last = Analytics.precedes(today, end) ? today : end
        var days: Set<String> = []
        for entry in entries {
            guard let day = entry.value["date"]?.stringValue, !day.isEmpty, !Analytics.precedes(day, start),
                  !Analytics.precedes(last, day) else { continue }
            let value = entry.value["value"]
            if !misses, !Units.isNullish(value), jsNumber(value) <= 0 { continue }
            days.insert(day)
        }
        return (days.count, windowDays(v, now: now, cal: cal).elapsed ?? days.count)
    }

    /// What a row and the hero read for you:
    ///   - on a board, your rank: "3rd" "of 6";
    ///   - a streak challenge, the days you logged: "17" "of 18 days";
    ///   - a target: "47.6" "of 100 km"; none: "47.6" "km".
    ///
    /// nil when there is nothing to read (not joined, nothing loaded), and for
    /// a tracker that stopped counting, which reads no figure, board or not.
    public static func standingFor(v: ChallengeValue?, status: GoalStatus? = nil, board: [RankedRow]? = nil,
                                   entries: [EntryRef]? = nil, now: Date, cal: JSCalendar, locale: Locale,
                                   viewer: UnitsViewer) -> Standing? {
        if status?.stopped != nil { return nil }
        if let board, board.count > 1, let you = board.first(where: \.you) {
            return Standing(strong: ordinal(Double(you.rank)), rest: "of \(you.of ?? board.count)", kind: "rank")
        }
        let c = Subject(v)
        if c.type == "streak", let entries {
            let (done, of) = daysLogged(entries, v, now: now, cal: cal)
            return Standing(strong: String(done), rest: "of " + plural(Double(of), "day"), kind: "days")
        }
        guard let status, !status.indeterminate, let current = finite(status.current) else { return nil }
        if c.substrate == "project" {
            return Standing(strong: jsNumberString(current), rest: "of " + plural(Analytics.numberOr0(status.target), "step"),
                            kind: "steps")
        }
        // A measured challenge's days-clean figure is a count of days, not an amount.
        let days = c.measure != nil && status.unit == "days"
        let fmt = format(c, kind: days ? "days" : status.type, locale: locale, viewer: viewer)
        let unit: String
        if c.substrate == "time" {
            unit = ""
        } else if days {
            unit = "days"
        } else {
            let own = c.unit(viewer)
            unit = !own.isEmpty || !c.countsEntries ? own : c.sport?.plural ?? (c.substrate == "dataset" ? "rows" : "entries")
        }
        guard c.hasTarget, status.type == "reach" else { return Standing(strong: fmt(current), rest: unit, kind: "total") }
        // The target as the rule writes it ("of 400 km", not "of 400.0 km"): a
        // figure you reach shows its decimals, the round goal doesn't.
        let goal = finite(status.target) ?? 0
        let target: String
        if var opts = c.measure {
            opts.bare = true
            opts.trim = true
            target = Figures.measuredFigure(c.holder, goal, opts, viewer: viewer) ?? ""
        } else {
            target = c.substrate == "number" ? JSFormat.formatNum(goal, locale: locale) : fmt(goal)
        }
        return Standing(strong: fmt(current), rest: "of \(target)\(unit.isEmpty ? "" : " " + unit)", kind: "target")
    }

    /// What the AppView's public board (sql/020) measures for a challenge, when
    /// it measures what this app scores you by. nil (a mean, a latest value, a
    /// limit, a range, time, a form, a project, no goal) means the view would
    /// rank a different figure than yours, so the challenge shows your own.
    public static func boardMeasure(_ v: ChallengeValue?) -> BoardMeasure? {
        let c = Subject(v)
        guard let type = c.type, c.substrate == "number" || c.substrate == "list" else { return nil }
        if type == "streak" { return .days }
        guard type == "reach" else { return nil }
        let counts = Units.isString(c.goal?["basis"], "count"), sums = c.aggregation == "sum"
        if c.substrate == "list" { return !jsTruthy(c.goal?["aggregation"]) || sums || counts ? .total : nil }
        return sums && !counts ? .total : nil
    }

    /// Your figure on the AppView's board, measured the way it measures
    /// everyone: the window's total (a record number), or the days you logged
    /// in it. nil when there is no board measure or nothing to read, and for a
    /// tracker that stopped counting.
    public static func boardSelfValue(_ v: ChallengeValue?, status: GoalStatus? = nil, entries: [EntryRef]? = nil,
                                      now: Date, cal: JSCalendar) -> Double? {
        if status?.stopped != nil { return nil }
        switch boardMeasure(v) {
        case .days?:
            return entries.map { Double(daysLogged($0, v, now: now, misses: true, cal: cal).done) }
        case .total?:
            guard let status, !status.indeterminate else { return nil }
            return finite(status.current)
        case nil:
            return nil
        }
    }

    /// A board row's figure ("47.6", "1h 06m", "12"), from its status.
    public static func boardValue(_ v: ChallengeValue?, status: GoalStatus?, locale: Locale, viewer: UnitsViewer) -> String {
        guard let status, let current = finite(status.current) else { return "" }
        let c = Subject(v)
        let kind = c.measure != nil && status.unit == "days" ? "days" : status.type
        return format(c, kind: kind, locale: locale, viewer: viewer)(current)
    }

    /// D13's eyebrow: "Public challenge · 6 people", "Private group · 3 people".
    /// `atGroup`: in an Atmosphere Group's space, "Group · 3 people", as the
    /// group's own page says it. The web says "Private group" (C-301).
    public static func eyebrowFor(space: Bool = false, atGroup: Bool = false, visibility: String?, count: Int? = nil) -> String {
        let what = atGroup ? "Group" : space ? "Private group" : visibility == "unlisted" ? "Challenge by link" : "Public challenge"
        guard let count, count != 0 else { return what }
        return "\(what) · \(peopleWords(count))"
    }

    /// The note under a board: "Totals in km, from each person's tracker for
    /// this challenge." `days`: the board counts the days logged (the AppView's
    /// board for a streak), not the current run.
    public static func boardNote(_ v: ChallengeValue?, days: Bool = false, viewer: UnitsViewer) -> String {
        let c = Subject(v)
        let what: String
        if c.substrate == "project" {
            what = "Steps done"
        } else if c.type == "streak" {
            what = days ? "Days logged" : "Streaks in days"
        } else if c.isDuration {
            what = "Totals in hours and minutes"
        } else if c.countsEntries {
            what = "Entries"
        } else {
            let unit = c.unit(viewer)
            what = unit.isEmpty ? "Totals" : "Totals in \(unit)"
        }
        return "\(what), from each person’s tracker for this challenge."
    }

    /// A group's combined total (D-9: no shared target): "361 km together",
    /// "12h 40m together", "48 entries together"; '' when it can't be summed.
    /// A measured sum is read in the viewer's unit, whole.
    public static func togetherWords(_ rows: [RankedRow], _ v: ChallengeValue?, locale: Locale, viewer: UnitsViewer) -> String {
        let c = Subject(v)
        guard v != nil, c.type != "streak", c.type != "range", c.aggregation != "mean", c.substrate != "project" else { return "" }
        let values = rows.compactMap { finite($0.statusCurrent ?? $0.current) }
        guard !values.isEmpty else { return "" }
        let sum = values.reduce(0, +)
        let unit: String
        if c.substrate == "time" {
            unit = ""
        } else {
            let own = c.unit(viewer)
            unit = !own.isEmpty || !c.countsEntries ? own : c.sport?.plural ?? "entries"
        }
        let figure: String
        if c.measure != nil, !c.isDaysClean {
            figure = JSFormat.formatNum(jsRound(c.display(sum, viewer) ?? 0), locale: locale)
        } else if c.substrate == "number" {
            figure = JSFormat.formatNum(jsRound(sum), locale: locale)
        } else {
            figure = format(c, kind: "reach", locale: locale, viewer: viewer)(sum)
        }
        return "\(figure)\(unit.isEmpty ? "" : " " + unit) together"
    }

    // MARK: Naming a group to choose it

    /// When a TID record key was made (ms since 1970), or nil for anything that
    /// isn't one. The first eleven of its thirteen characters are the 55 bits
    /// above the ten of its clock id.
    public static func tidTime(_ key: String?) -> Double? {
        let bytes = Array((key ?? "").utf8)
        guard bytes.count == 13 else { return nil }
        var micros: UInt64 = 0
        for (i, b) in bytes.enumerated() {
            let digit: UInt64
            switch b {
            case 0x32...0x37: digit = UInt64(b - 0x32)          // 2…7
            case 0x61...0x7A: digit = UInt64(b - 0x61) + 6      // a…z
            default: return nil
            }
            if i < 11 { micros = micros << 5 | digit }
        }
        let ms = Double(micros) / 1000
        return ms > 0 ? ms.rounded(.down) : nil
    }

    /// Your groups as choices, each named so no two read the same: its name,
    /// else "A private group"; where two would read the same, the day each was
    /// made ("Crew, made 3 October", from its TID key), else a number.
    ///
    /// `skey` falls back to the URI's last segment only when it is nil: an
    /// empty one is no key, so no day.
    public static func groupChoices(_ groups: [(uri: String, name: String?, skey: String?)], words: DateWords) -> [GroupChoice] {
        // Counted by bytes: JS keys strings by code unit, never canonically.
        func tally(_ names: [String]) -> [[UInt8]: Int] {
            names.reduce(into: [:]) { $0[Array($1.utf8), default: 0] += 1 }
        }
        let bases = groups.map { group in
            let name = JSText.trim(group.name ?? "")
            return name.isEmpty ? "A private group" : name
        }
        let shared = tally(bases)
        let labels = zip(groups, bases).map { group, base in
            guard shared[Array(base.utf8), default: 0] > 1 else { return base }
            let key = group.skey ?? group.uri.split(separator: "/", omittingEmptySubsequences: false).last.map(String.init)
            guard let made = tidTime(key), made != 0 else { return base }
            return "\(base), made \(words.string(JSEpoch.date(ms: Int(made)), .dayMonthLong))"
        }
        // Still alike (made the same day, or no date): number them in order.
        let total = tally(labels)
        var seen: [[UInt8]: Int] = [:]
        return zip(groups, labels).map { group, label in
            let key = Array(label.utf8)
            guard total[key, default: 0] > 1 else { return GroupChoice(value: group.uri, label: label) }
            seen[key, default: 0] += 1
            return GroupChoice(value: group.uri, label: "\(label) (\(seen[key, default: 0]))")
        }
    }

    /// D12's group row: "3 members · 361 km together".
    public static func groupLine(members: Int? = nil, together: String = "", running: String = "") -> String {
        let count = members.flatMap { $0 == 0 ? nil : memberWords($0) } ?? ""
        return [count, together.isEmpty ? running : together].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
