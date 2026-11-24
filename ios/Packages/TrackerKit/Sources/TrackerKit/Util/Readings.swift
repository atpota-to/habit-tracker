import Foundation

// utils/readings.js (04 §1.11, §2.11, §3.6): the figure every tracker prints
// under its name, in the tracker's own voice.
//
// This first cut (unit 2g) holds only what the knot of 04, 05 and 06 needs
// before the rest of readings.js can be ported: `ProjectContext`, which
// project.js and kept.js take, and the two number voices `fmtReal` and
// `fmtShort` (04 §2.11.1), which checkinFlow.js imports. Unit 2g2 adds the
// readers (`trackerReading`, `runningTotal`, `soloFigure` and the rest) to
// this file.

/// What a reader of a project needs to resolve its linked steps: the
/// trackers they may point at and those trackers' entries (05's
/// `TrackerContext`, 00 §5). JS `{ trackers, entriesByTracker, now }`.
///
/// A reader handed no context (`nil`) reads a linked step as not done and
/// warns once (`ProjectModel.missingLinkCtx`). An entry list missing from
/// `entriesByTracker` is "not loaded": a goal-carrying tracker's step then
/// reads as indeterminate, never as done.
public struct ProjectContext: Sendable, Hashable {
    public var trackers: [TrackerRef]
    public var entriesByTracker: [String: [EntryRef]]
    /// The moment a linked goal is judged at, where the reader takes it
    /// from the context (projectSteps.js#stepsModel, exportData.js). The
    /// JS reads its own clock when this is absent.
    public var now: Date?

    public init(trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:], now: Date? = nil) {
        self.trackers = trackers
        self.entriesByTracker = entriesByTracker
        self.now = now
    }
}

/// readings.js in one time zone and locale.
public struct Readings: Sendable {
    public let cal: JSCalendar
    public let locale: Locale
    /// Date words in `cal`'s zone and `locale`.
    public let words: DateWords

    /// `words` defaults to `DateWords(locale:cal:)`; pass one only to share
    /// it, and make it with the same locale and calendar.
    public init(cal: JSCalendar, locale: Locale, words: DateWords? = nil) {
        self.cal = cal
        self.locale = locale
        self.words = words ?? DateWords(locale: locale, cal: cal)
    }

    /// readings.js#fmtReal: a real number in the tracker's own voice
    /// (`14.2`, `1,250`). With `scale` above 0 it is `toFixed(min(scale, 3))`,
    /// which rounds the exact binary value and groups nothing (`1234.5` at
    /// scale 1 is `1234.5`; `1.005` at 2 is `1.00`); at scale 0 it is
    /// `formatNum`, which groups (`1,250`). `""` for nil and for what is not
    /// finite (JS `n == null || !Number.isFinite(Number(n))`).
    public func fmtReal(_ n: Double?, scale: Int = 0) -> String {
        Self.fmtReal(n, scale: scale, locale: locale)
    }

    /// `fmtReal` in `locale` alone, for a caller with no calendar to make a
    /// `Readings` from (`ChartFormat.text`): the voice reads no date.
    public static func fmtReal(_ n: Double?, scale: Int = 0, locale: Locale) -> String {
        guard let n, n.isFinite else { return "" }
        guard let digits = fixedDigits(scale) else { return JSFormat.formatNum(n, locale: locale) }
        return jsToFixed(n, digits)
    }

    /// readings.js#fmtShort: a target as short as it is true (`20`, not
    /// `20.0`): `fmtReal` with the zeros after its point dropped, and the
    /// point when nothing is left after it.
    ///
    /// 00 I-28's default is applied: the zeros are dropped from a `toFixed`
    /// figure only. In en-US that is every input the JS strips (`formatNum`
    /// never ends in a zero after its point); in a locale that groups with a
    /// full stop the JS reads `1.000` (a thousand) as `1`, and this does not
    /// (04 §6 question 2). The rule is goalText.js#fmtShort's too, and one
    /// function serves both.
    public func fmtShort(_ n: Double?, scale: Int = 0) -> String {
        guard let n else { return "" }
        return GoalText.fmtShort(n, digits: Self.fixedDigits(scale), locale: locale)
    }

    /// The decimals `toFixed` writes for `scale`: `Math.min(scale, 3)` when
    /// `scale > 0`, nil for the `formatNum` path.
    static func fixedDigits(_ scale: Int) -> Int? {
        scale > 0 ? min(scale, 3) : nil
    }
}
