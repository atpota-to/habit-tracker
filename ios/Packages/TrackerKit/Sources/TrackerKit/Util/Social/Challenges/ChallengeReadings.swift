import Foundation

// utils/challengeView.js (06 §2.25, §3.6): the words a challenge's row, card
// and page print. 13 calls it `ChallengeView`; the type is `ChallengeReadings`
// (06 §6). Nothing here works out a goal, a rank or XP (goals.js through
// the store's `challengeSelfProgress`, challenge.js and leveling.js do): it
// only turns what they answer into words, so every challenge surface says
// the same thing the same way. Durations read "1h 06m"; no em dashes.
//
// A status's figures are read as the JS reads them, `Number(status.current)`:
// a status that is nil is no figure (NaN), and a `current` or `target` that
// is nil is JS `null`, which is 0. Every status `GoalEngine` and
// `Challenge.progress` answer holds its figures that way (goals.js#shape
// writes `null`). A caller holding a figure that is no number (the JS's
// `undefined`, or a string) passes `.nan`.
//
// The window is worked out in milliseconds as the JS works it out (06 fact
// 11: `Math.round` is `jsRound`).

/// The challenge window in whole days, inclusive (challengeWindow): nil
/// where a bound is missing or the window runs backwards. `startsInDays` is
/// set only while the start is still ahead.
public struct ChallengeWindow: Sendable, Hashable {
    public var totalDays: Int?
    public var daysElapsed: Int?
    public var daysLeft: Int?
    public var startsInDays: Int?

    public init(totalDays: Int? = nil, daysElapsed: Int? = nil, daysLeft: Int? = nil, startsInDays: Int? = nil) {
        self.totalDays = totalDays
        self.daysElapsed = daysElapsed
        self.daysLeft = daysLeft
        self.startsInDays = startsInDays
    }
}

/// A standing's reading (heroReading): "268 of 400" with its unit, the bare
/// current, or nothing (`big` nil) when there is nothing to read yet.
public struct HeroReading: Sendable, Hashable {
    public var big: String?
    public var unit: String
    /// Both the current and a target read.
    public var paired: Bool

    public init(big: String?, unit: String, paired: Bool) {
        self.big = big
        self.unit = unit
        self.paired = paired
    }
}

public enum ChallengeReadings {
    private static let msPerDay = 86_400_000.0

    /// clamp01: a number held to 0...1; anything not finite reads 0, and
    /// so does -0 (`Math.max(0, -0)` is +0).
    public static func clamp01(_ n: Double) -> Double {
        n.isFinite ? jsMathMax(0, jsMathMin(1, n)) : 0
    }

    /// fmtDate: a short date in the locale ("Oct 1", en-GB "1 Oct"), with the
    /// year when asked; `""` for no date, so a caller drops the clause.
    ///
    /// A date alone is midnight UTC (06 fact 4): in New York `2026-10-01`
    /// prints `Sep 30`. A string that is no date prints `Invalid Date`, as
    /// `toLocaleDateString` does.
    public static func fmtDate(_ iso: String?, withYear: Bool = false, words: DateWords) -> String {
        fmtDate(value: iso.map(JSONValue.string), withYear: withYear, words: words)
    }

    /// windowText: "Oct 1 – Oct 31" (an en dash), one bound alone, or `""`:
    /// never a dangling dash.
    public static func windowText(_ v: ChallengeValue?, withYear: Bool = false, words: DateWords) -> String {
        guard let v else { return "" }
        return [fmtDate(value: v.raw["startDate"], withYear: withYear, words: words),
                fmtDate(value: v.raw["endDate"], withYear: withYear, words: words)]
            .filter { !$0.isEmpty }
            .joined(separator: " – ")
    }

    /// challengeWindow: the window in whole days at `now`. Each bound is the
    /// local noon of its date part (the first ten characters), so
    /// `2026-11-01T00:00:00.000Z` and `2026-11-01` start the same day, and the
    /// day count cannot slip across a zone or a clock change. Elapsed is held
    /// to 1...total.
    public static func challengeWindow(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> ChallengeWindow {
        let start = parseDay(v?.raw["startDate"], cal: cal).map(JSTime.ms)
        let end = parseDay(v?.raw["endDate"], cal: cal).map(JSTime.ms)
        let nowMs = JSTime.ms(now)
        var startsInDays: Int?
        if let start, nowMs < start {
            startsInDays = Swift.max(0, jsInt(saturating: ((start - nowMs) / msPerDay).rounded(.up)))
        }
        guard let start, let end, end >= start else { return ChallengeWindow(startsInDays: startsInDays) }
        let total = Swift.max(1, jsInt(saturating: jsRound((end - start) / msPerDay)) + 1)
        let elapsed = Swift.min(total, Swift.max(1, jsInt(saturating: ((nowMs - start) / msPerDay).rounded(.down)) + 1))
        let left = Swift.max(0, jsInt(saturating: jsRound((end - nowMs) / msPerDay)))
        return ChallengeWindow(totalDays: total, daysElapsed: elapsed, daysLeft: left, startsInDays: startsInDays)
    }

    /// heroReading: "{current} of {target}" when both read, the bare current
    /// otherwise, and nothing when there is no reading. A target of 0 is no
    /// target, so a goal without one never reads "42,750 of 0 ml".
    public static func heroReading(_ s: GoalStatus?, fmt: (Double) -> String) -> HeroReading {
        let cur = current(s)
        let tgt = target(s)
        if cur.isFinite, tgt.isFinite, tgt > 0 {
            return HeroReading(big: "\(fmt(cur)) of \(fmt(tgt))", unit: s?.unit ?? "", paired: true)
        }
        if cur.isFinite { return HeroReading(big: fmt(cur), unit: s?.unit ?? "", paired: false) }
        return HeroReading(big: nil, unit: "", paired: false)
    }

    /// readingText: the same reading as one string, unit included
    /// ("268 of 400 km"), or `""`.
    public static func readingText(_ s: GoalStatus?, fmt: (Double) -> String) -> String {
        let r = heroReading(s, fmt: fmt)
        guard let big = r.big else { return "" }
        return r.unit.isEmpty ? big : "\(big) \(r.unit)"
    }

    /// paceLine: the pace sentence, or nil. A projection means something only
    /// for a goal that climbs to a target (a reach that does not go down, a
    /// project's milestones); before the start there is nothing to project
    /// from, and an ended challenge reads its final figure.
    public static func paceLine(_ s: GoalStatus?, lifecycle: ChallengeLifecycle, window: ChallengeWindow?,
                                fmt: (Double) -> String) -> String? {
        guard let s, !s.indeterminate else { return nil }
        let cur = current(s)
        switch lifecycle {
        case .ended: return cur.isFinite ? "Ended, final \(fmt(cur))" : "Ended"
        case .upcoming: return nil
        case .active: break
        }
        if s.met == true { return "Goal met" }
        let tgt = target(s)
        let cumulative = (s.type == "reach" && s.direction != "decrease") || s.type == "project"
        guard cumulative, cur.isFinite, tgt.isFinite, tgt > 0 else { return nil }
        // `!win?.totalDays`: none, or 0.
        guard let window, let total = window.totalDays, total != 0 else { return nil }
        // Math.max(1, null) is 1: a day count that is nil is JS null.
        let projection = cur / Double(Swift.max(1, window.daysElapsed ?? 0)) * Double(total)
        let perDay = jsMathMax(0, tgt - cur) / Double(Swift.max(1, window.daysLeft ?? 0))
        let verb = projection >= tgt ? "stay ahead" : "hit it"
        return "On pace for \(fmt(round2(projection))) · \(fmt(round2(perDay)))/day to \(verb)"
    }

    /// valueFormatter: how a challenge's figures are written. A time
    /// challenge's reach or limit reads in seconds (goals.js sums seconds a
    /// day, with no unit), so it is a duration ("1h 06m"); a streak, and a
    /// limit counted in days, stay plain numbers.
    public static func valueFormatter(substrate: String?, status: GoalStatus?, locale: Locale) -> (Double) -> String {
        if substrate == "time", let status, status.unit.isEmpty, status.type == "reach" || status.type == "limit" {
            return { DurationText.formatDurationPadded($0) }
        }
        return { JSFormat.formatNum($0, locale: locale) }
    }

    /// challengeCount: "3 challenges · 2 running · 1 joined", each part after
    /// the first only when it is not 0.
    public static func challengeCount(total: Int, active: Int, joined: Int) -> String {
        var bits = ["\(total) challenge\(total == 1 ? "" : "s")"]
        if active != 0 { bits.append("\(active) running") }
        if joined != 0 { bits.append("\(joined) joined") }
        return bits.joined(separator: " · ")
    }

    /// whenText: when a challenge runs, from now ("Starts in 2 days",
    /// "13 days left", "Ends today"), or nil where the window cannot say.
    public static func whenText(_ lifecycle: ChallengeLifecycle, _ w: ChallengeWindow?) -> String? {
        if lifecycle == .upcoming, let n = w?.startsInDays { return "Starts in \(days(n))" }
        if lifecycle == .active, let n = w?.daysLeft { return n == 0 ? "Ends today" : "\(days(n)) left" }
        return nil
    }

    // MARK: - Underneath

    private static func days(_ n: Int) -> String {
        "\(n) day\(n == 1 ? "" : "s")"
    }

    /// `Math.round((Number(n) || 0) * 100) / 100`.
    private static func round2(_ n: Double) -> Double {
        jsRound(jsNumberOrZero(n) * 100) / 100
    }

    /// `Number(status?.current)`: NaN with no status, 0 for a null figure.
    private static func current(_ s: GoalStatus?) -> Double {
        guard let s else { return .nan }
        return s.current ?? 0
    }

    /// `Number(status?.target)`, the same way.
    private static func target(_ s: GoalStatus?) -> Double {
        guard let s else { return .nan }
        return s.target ?? 0
    }

    /// fmtDate of a record's value: `""` for one that is falsy, else
    /// `new Date(x)` in the words' zone and locale.
    static func fmtDate(value: JSONValue?, withYear: Bool, words: DateWords) -> String {
        guard jsTruthy(value) else { return "" }
        guard let date = Challenge.jsNewDate(value, cal: words.cal) else { return "Invalid Date" }
        return words.string(date, withYear ? .monthDayYearShort : .monthDayShort)
    }

    /// parseDay: `` new Date(`${String(iso).slice(0, 10)}T12:00:00`) ``, the
    /// local noon of the date part, or nil.
    private static func parseDay(_ iso: JSONValue?, cal: JSCalendar) -> Date? {
        guard jsTruthy(iso) else { return nil }
        return cal.parseLocal(day: JSText.utf16Prefix(jsString(iso), 10), hour: 12)
    }
}
