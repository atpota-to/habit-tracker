// A check-in's streak (docs/ios/port/04-utils-core.md §2.1.13, §3.11; vectors
// §5.3; `src/utils/checkin.js#streak`), read from its occurrence records alone
// (D-2), so changing which trackers it asks never breaks it.
//
// WHAT KEEPS A PERIOD. A finished occurrence counts on its own date, so a
// catch-up finished on Monday morning counts for Sunday. `times`, `random` and
// `anytime` keep a day with one, a count with `count` of them, per day or per
// Monday-start week. A weekday the schedule skips is neutral.
//
// WHAT DOESN'T BREAK IT. Today (this week) while it isn't kept yet, nor
// yesterday while its catch-up, or a random window past midnight, is still
// open. The daily kinds forgive one missed day a Monday-start week, which adds
// nothing to the length; `anytime` and a weekly count forgive nothing.
//
// PAUSES are neutral, during and after: a period a pause touched never breaks
// the streak, and adds to it only when it was kept anyway. A pause nothing
// recorded (a paused check-in with no open stretch, or a `pausedUntil` no
// account stretch reaches) reads as covering everything since the last period
// kept before it ended, so the streak holds there.

import Foundation

public struct StreakResult: Sendable, Hashable {
    public var length: Int
    public var unit: SchedulePeriod
    public var longest: Int
    /// Today (this week) is kept already.
    public var thisPeriodMet: Bool
    /// Rest days forgiven inside the current run.
    public var rested: Int

    public init(length: Int = 0, unit: SchedulePeriod = .day, longest: Int = 0, thisPeriodMet: Bool = false,
                rested: Int = 0) {
        self.length = length
        self.unit = unit
        self.longest = longest
        self.thisPeriodMet = thisPeriodMet
        self.rested = rested
    }
}

public extension CheckinModel {
    /// The streak as of a day. Last night's catch-up stays open only when
    /// `opts.now` says what time it is.
    func streak(_ c: CheckinDef?, records: [OccurrenceRecord], today: String, opts: CheckinOptions = .init())
        -> StreakResult {
        streak(c, records, Self.number(ofDay: today), opts.now, opts)
    }

    /// The streak at a moment: `today` is its local day.
    func streak(_ c: CheckinDef?, records: [OccurrenceRecord], now: Date, opts: CheckinOptions = .init())
        -> StreakResult {
        streak(c, records, Self.number(ofDay: dayKey(now)), now, opts)
    }
}

/// How one period counts.
private enum Verdict { case met, pending, off, miss }

private extension CheckinModel {
    func streak(_ c: CheckinDef?, _ records: [OccurrenceRecord], _ today: Int?, _ now: Date?, _ opts: CheckinOptions)
        -> StreakResult {
        let s = Self.normalizeSchedule(c?.schedule)
        let weekly = s.isWeekly
        let empty = StreakResult(unit: weekly ? .week : .day)
        guard let c, let id = c.id, isValidCheckinId(id), let today else { return empty }

        // Periods are day numbers: the day, or its week's Monday.
        func period(_ day: Int) -> Int { weekly ? Self.monday(of: day) : day }
        var kept: [Int: Int] = [:]
        for o in occurrences(in: records, of: id) where o.finished {
            guard let day = Self.number(ofDay: o.date), day <= today else { continue }
            kept[period(day), default: 0] += 1
        }
        guard let earliest = kept.keys.min() else { return empty }

        let need = s.kind == .count ? s.count : 1
        let restAllowed = !weekly && s.kind != .anytime
        let step = weekly ? 7 : 1
        let current = period(today)
        var pending: Set<Int> = [current]
        if s.kind == .times || s.kind == .random, let now,
           JSEpoch.ms(now) < JSEpoch.ms(close(id, s, opts.device, today - 1)) {
            pending.insert(today - 1)
        }
        func start(_ k: Int) -> Int { JSEpoch.ms(midnight(k)) }
        func unpaused(_ k: Int) -> Verdict {
            if kept[k, default: 0] >= need { return .met }
            if pending.contains(k) { return .pending }
            return !weekly && !Self.runs(s, k) ? .off : .miss
        }

        // The paused stretches, recorded and inferred. An unrecorded one
        // ending at `end` starts where the last period kept before the one it
        // ended in finishes.
        let own = pauseSpans(c.pauses)
        let account = pauseSpans(opts.pauses)
        var spans = own + account
        func inferred(_ end: Double) -> PauseSpan {
            var k = current
            if end.isFinite, let day = Self.number(ofDay: dayKey(JSEpoch.date(ms: Int(end) - 1))) {
                k = min(period(day), current)
            }
            k -= step
            while k >= earliest, unpaused(k) != .met { k -= step }
            return PauseSpan(start: Double(start(k + step)), end: end)
        }
        if c.paused == true, !own.contains(where: { $0.end == .infinity }) { spans.append(inferred(.infinity)) }
        if let until = JSDate.parseMs(opts.pausedUntil, cal: cal),
           !account.contains(where: { $0.start < until && $0.end >= until }) {
            spans.append(inferred(until > Double(now.map(JSEpoch.ms) ?? start(today)) ? .infinity : until))
        }

        let paused = PauseSpan.joined(spans)
        func judge(_ k: Int) -> Verdict {
            let verdict = unpaused(k)
            return verdict == .miss && PauseSpan.touch(paused, start(k), start(k + step)) ? .off : verdict
        }
        // The run ending at `from`, walking back.
        func run(endingAt from: Int) -> (length: Int, rested: Int) {
            var length = 0
            var rested = 0
            var restsSinceKept = 0
            var restedWeeks = Set<Int>()
            var k = from
            while k >= earliest {
                switch judge(k) {
                case .met:
                    length += 1
                    rested += restsSinceKept
                    restsSinceKept = 0
                case .miss:
                    guard restAllowed, restedWeeks.insert(Self.monday(of: k)).inserted else { return (length, rested) }
                    restsSinceKept += 1
                case .pending, .off:
                    break
                }
                k -= step
            }
            return (length, rested)
        }

        // The longest run ending at any period, in one pass on from the first
        // kept: `fresh` is the run ending where the pass has got to, `spent`
        // the same run once its week's rest day has gone to a later day. (The
        // JS walks back from every run's end, so a long pause over scattered
        // answers costs their product; a profile reads a stranger's.)
        var (fresh, spent, longest) = (0, 0, 0)
        for k in stride(from: earliest, through: current, by: step) {
            if Self.monday(of: k) == k { spent = fresh }
            switch judge(k) {
            case .met:
                (fresh, spent) = (fresh + 1, spent + 1)
                longest = max(longest, fresh)
            case .miss:
                (fresh, spent) = (restAllowed ? spent : 0, 0)
            case .pending, .off:
                break
            }
        }

        let now = run(endingAt: current)
        return StreakResult(length: now.length, unit: empty.unit, longest: longest, thisPeriodMet: judge(current) == .met,
                            rested: now.rested)
    }
}
