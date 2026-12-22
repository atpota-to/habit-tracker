// A challenge in words (docs/ios/port/06-utils-social.md §2.25, §3.6; vectors
// §5.15; `src/utils/challengeView.js`): the window, the pace, a standing's
// reading, and how its figures are written. It derives no goal and no rank
// (`GoalEngine`, `Challenge`): it only turns what they return into words, so
// every challenge surface says the same thing the same way.
//
// THE WINDOW IS MILLISECONDS between local noons and now, not `Groups`' whole
// local days: the two answer differently within a day, and both are kept
// (fact 5).
//
// THE UNITS ARE THE TEMPLATE'S: it has no uri, so every viewer reads their own
// system and never someone's pin (D-25).

import Foundation

/// A window, in days as `challengeWindow` counts them. nil where a bound is
/// missing or they are inverted, so callers skip the pace instead of dividing
/// by zero.
public struct ChallengeWindow: Sendable, Hashable {
    public var totalDays: Int?
    /// Held to 1…total.
    public var daysElapsed: Int?
    public var daysLeft: Int?
    /// Set only while the start is still ahead.
    public var startsInDays: Int?

    public init(totalDays: Int? = nil, daysElapsed: Int? = nil, daysLeft: Int? = nil, startsInDays: Int? = nil) {
        self.totalDays = totalDays
        self.daysElapsed = daysElapsed
        self.daysLeft = daysLeft
        self.startsInDays = startsInDays
    }
}

/// A standing's figure: "268 of 400" and "km". `big` nil: nothing to read yet.
public struct HeroReading: Sendable, Hashable {
    public var big: String?
    public var unit: String
    /// The current beside its target.
    public var paired: Bool

    public init(big: String?, unit: String = "", paired: Bool = false) {
        self.big = big
        self.unit = unit
        self.paired = paired
    }
}

/// How a challenge's reading is written.
public struct ReadingFormat: Sendable {
    public var fmt: @Sendable (Double) -> String
    /// The target's: a measured one drops its trailing zeros.
    public var target: @Sendable (Double) -> String
    /// nil: the status's own.
    public var unit: String?

    public init(fmt: @escaping @Sendable (Double) -> String, target: @escaping @Sendable (Double) -> String,
                unit: String? = nil) {
        self.fmt = fmt
        self.target = target
        self.unit = unit
    }
}

public enum ChallengeReadings {
    private static let day = 86_400_000.0

    /// A number held to 0…1; anything not finite reads as 0.
    public static func clamp01(_ n: Double) -> Double { n.isFinite ? max(0, min(1, n)) : 0 }

    /// A short date ("Oct 1", "1 Oct"), optionally with the year; '' when there
    /// is none, so callers drop the clause. A date with no time is UTC midnight
    /// (fact 4): the day before, west of Greenwich.
    public static func fmtDate(_ iso: String?, withYear: Bool = false, words: DateWords) -> String {
        guard let iso, !iso.isEmpty else { return "" }
        guard let date = JSDate.parse(iso, cal: words.cal) else { return JSFormat.invalidDate }
        return words.string(date, withYear ? .monthDayYearShort : .monthDayShort)
    }

    /// "Jul 1 – Aug 1" (an en dash range), one bound alone, or '': never a
    /// dangling dash.
    public static func windowText(_ v: ChallengeValue?, withYear: Bool = false, words: DateWords) -> String {
        [v?.startDate, v?.endDate].map { fmtDate($0, withYear: withYear, words: words) }.filter { !$0.isEmpty }
            .joined(separator: " – ")
    }

    /// Local noon of a datetime's date part, so the day math can't slip a day
    /// across zones or a clock change; nil for one that names no day.
    private static func noon(_ iso: String?, _ cal: JSCalendar) -> Double? {
        guard let iso, !iso.isEmpty else { return nil }
        return JSDate.parse(JSText.utf16Prefix(iso, 10) + "T12:00:00", cal: cal).map { Double(JSEpoch.ms($0)) }
    }

    /// The window in days: noon to noon, and noon to the instant it is now.
    public static func challengeWindow(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> ChallengeWindow {
        let start = noon(v?.startDate, cal), end = noon(v?.endDate, cal), now = Double(JSEpoch.ms(now))
        let startsIn = start.flatMap { now < $0 ? Int(max(0, (($0 - now) / day).rounded(.up))) : nil }
        guard let start, let end, end >= start else { return ChallengeWindow(startsInDays: startsIn) }
        let total = max(1, jsRound((end - start) / day) + 1)
        return ChallengeWindow(totalDays: Int(total), daysElapsed: Int(min(total, max(1, ((now - start) / day).rounded(.down) + 1))),
                               daysLeft: Int(max(0, jsRound((end - now) / day))), startsInDays: startsIn)
    }

    /// The standing's reading: "{current} of {target}" when both resolve, the
    /// bare current otherwise, and nothing before there is a standing.
    ///
    /// A target of 0 is not a target ("42,750 of 0 ml"). A tracker that stopped
    /// counting (P8.3) reads nothing: its line is `Challenge.stoppedWords`.
    /// `target` nil writes the target as `fmt`; `unit` nil is the status's own
    /// (and "" stays "").
    public static func heroReading(_ s: GoalStatus?, fmt: (Double) -> String, target: ((Double) -> String)? = nil,
                                   unit: String? = nil) -> HeroReading {
        guard let s, s.stopped == nil else { return HeroReading(big: nil) }
        // The JS reads a status's null figure as 0.
        let current = s.current ?? 0, aim = s.target ?? 0
        guard current.isFinite else { return HeroReading(big: nil) }
        let unit = unit ?? s.unit
        guard aim.isFinite, aim > 0 else { return HeroReading(big: fmt(current), unit: unit) }
        let aimed = target.map { $0(aim) } ?? fmt(aim)
        return HeroReading(big: "\(fmt(current)) of \(aimed)", unit: unit, paired: true)
    }

    /// The same reading as one string, unit included ("268 of 400 km"), or ''.
    public static func readingText(_ s: GoalStatus?, fmt: (Double) -> String, target: ((Double) -> String)? = nil,
                                   unit: String? = nil) -> String {
        let r = heroReading(s, fmt: fmt, target: target, unit: unit)
        guard let big = r.big else { return "" }
        return r.unit.isEmpty ? big : "\(big) \(r.unit)"
    }

    /// The reading as `readingFormat` writes it.
    public static func readingText(_ s: GoalStatus?, format: ReadingFormat) -> String {
        readingText(s, fmt: format.fmt, target: format.target, unit: format.unit)
    }

    /// A challenge's pace (D-30), under your figure on its page and after the
    /// gap on Home's card: "On pace, 462 km at this rate." or "Behind the pace,
    /// 10.2 km a day gets you there." (Home's card, `withTarget`, names the
    /// target: "… reaches 400 km."), in the challenge's own nouns and units.
    /// '' when it says nothing: outside its window, once the figure reaches the
    /// target, a figure stopped or not known yet, or a goal that isn't a total
    /// counting up from nothing.
    public static func paceLine(_ v: ChallengeValue?, status s: GoalStatus?, lifecycle: ChallengeLifecycle, now: Date,
                                withTarget: Bool = false, cal: JSCalendar, locale: Locale, viewer: UnitsViewer) -> String {
        guard let s, !s.indeterminate, s.stopped == nil, lifecycle == .active, s.type == "reach", s.direction != "decrease",
              s.met != true else { return "" }
        let goal = v?.raw["goal"]?.objectValue, substrate = v?.raw["substrate"]?.stringValue
        let counts = Units.isString(goal?["basis"], "count") || substrate == "list" || substrate == "game"
        guard counts || Units.isString(goal?["aggregation"], "sum") else { return "" }
        let start = Groups.startDay(v), end = Groups.endDay(v)
        guard !start.isEmpty, !end.isEmpty else { return "" }
        let fig = Groups.challengeFigure(v, locale: locale, viewer: viewer)
        // The JS reads a status's null figure as 0.
        let target = s.target ?? 0
        return GoalPace.challengePaceWords(current: s.current ?? 0, target: target, startDay: start, endDay: end, now: now,
                                           fig: fig, whole: counts, reaches: withTarget ? fig(target) : "", cal: cal)
    }

    /// How a challenge's figures are written: a time's as durations in the
    /// spec's voice ("1h 06m"), while a streak's and the days-clean limit's (a
    /// unit of 'days') stay plain numbers. Given the challenge's `template`
    /// (and its `goal` for a form), a measured amount reads in the viewer's
    /// unit at its places, with no unit ("14.10"); without one, nothing
    /// converts.
    public static func valueFormatter(substrate: String?, status: GoalStatus?, template: JSONObject? = nil,
                                      goal: Goal? = nil, locale: Locale, viewer: UnitsViewer) -> @Sendable (Double) -> String {
        if let template {
            var goal = goal?.raw
            if goal == nil, substrate == "number", let type = status?.type, ["reach", "range", "limit"].contains(type) {
                goal = ["type": .string(type)]
            }
            if let opts = readingOpts(substrate, template, goal, status) {
                return measured(FigureHolder(jsObject: template), opts, trim: false, viewer)
            }
        }
        if substrate == "time", let status, status.unit.isEmpty, status.type == "reach" || status.type == "limit" {
            return { DurationText.formatDurationPadded($0) }
        }
        return { JSFormat.formatNum($0, locale: locale) }
    }

    private static func measured(_ holder: FigureHolder, _ opts: FigureOpts, trim: Bool,
                                 _ viewer: UnitsViewer) -> @Sendable (Double) -> String {
        var opts = opts
        opts.bare = true
        opts.trim = trim
        let options = opts
        return { Figures.measuredFigure(holder, $0, options, viewer: viewer) ?? "" }
    }

    /// The figures opts a challenge's reading converts through, or nil when it
    /// doesn't (D-24, D-25): a number goal on a measured amount, a form's goal
    /// on a measured column or total, or a measured amount with no goal (its
    /// latest). A streak, the days-clean limit and a count never convert.
    private static func readingOpts(_ substrate: String?, _ template: JSONObject?, _ goal: JSONObject?,
                                    _ status: GoalStatus?) -> FigureOpts? {
        guard let template, let status, substrate == "number" || substrate == "dataset" else { return nil }
        let holder = FigureHolder(jsObject: template)
        if jsTruthy(goal?["type"]) { return FigureHelpers.statusFigureOpts(holder, status: status, goal: goal) }
        return substrate == "number" && status.type == "none" && Figures.isMeasured(holder) ? FigureOpts() : nil
    }

    /// How a challenge's reading is written, for `heroReading` and
    /// `readingText`: a measured one in the viewer's unit at its places, the
    /// target trimmed ("14.10 of 20 km", "8.76 of 12.43 mi"); anything else as
    /// `valueFormatter` writes it, in the status's own unit.
    public static func readingFormat(_ v: ChallengeValue?, status: GoalStatus?, locale: Locale,
                                     viewer: UnitsViewer) -> ReadingFormat {
        let substrate = v?.raw["substrate"]?.stringValue, template = v?.raw["template"]?.objectValue
        if let template, let opts = readingOpts(substrate, template, v?.raw["goal"]?.objectValue, status) {
            let holder = FigureHolder(jsObject: template)
            return ReadingFormat(fmt: measured(holder, opts, trim: false, viewer), target: measured(holder, opts, trim: true, viewer),
                                 unit: Figures.figureUnit(holder, opts, viewer: viewer))
        }
        let fmt = valueFormatter(substrate: substrate, status: status, locale: locale, viewer: viewer)
        return ReadingFormat(fmt: fmt, target: fmt)
    }

    /// "3 challenges · 2 running · 1 joined".
    public static func challengeCount(total: Int, active: Int, joined: Int) -> String {
        var bits = [JSFormat.pluralize(total, "challenge")]
        if active != 0 { bits.append("\(active) running") }
        if joined != 0 { bits.append("\(joined) joined") }
        return bits.joined(separator: " · ")
    }

    /// When a challenge runs: "Starts in 2 days", "13 days left", "Ends today",
    /// or nil when the window can't say (an ended one, a missing bound).
    public static func whenText(_ lifecycle: ChallengeLifecycle, _ w: ChallengeWindow?) -> String? {
        if lifecycle == .upcoming, let days = w?.startsInDays { return "Starts in \(JSFormat.pluralize(days, "day"))" }
        if lifecycle == .active, let left = w?.daysLeft { return left == 0 ? "Ends today" : "\(JSFormat.pluralize(left, "day")) left" }
        return nil
    }
}
