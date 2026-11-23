import Foundation

// utils/checkin.js#streak (04 §2.1.16): a check-in's streak, read from its
// occurrence records alone (D-2), so changing which trackers it asks never
// breaks it.
//
// How a period is judged. A finished occurrence has a `finishedAt` and
// counts on its own `date`, so a catch-up finished on Monday morning counts
// for Sunday:
//
//   times, random   a day is kept with at least one finished occurrence; a
//                   weekday the schedule skips is neutral
//   count / day     a day is kept with `count` finished occurrences
//   count / week    a Monday-start week is kept with `count` finished
//   anytime         a day is kept with at least one finished occurrence
//
// Today (this week) never breaks the streak while it is not kept yet, nor
// does yesterday while a `times` catch-up or a random window past midnight
// is still open. The daily kinds (times, random, count per day) forgive one
// missed day per Monday-start week ("one rest day a week"); `anytime` and
// weekly counts forgive nothing. A rest day does not add to the length.
//
// Paused periods are neutral, during the pause and after it: a day (week)
// that any pause touched never breaks the streak and does not add to it
// unless it was kept anyway. The stretches come from the check-in's
// `pauses` and the account's `opts.pauses`. A pause nothing records (a
// `paused` check-in with no open stretch, or a `pausedUntil` no account
// stretch reaches) is read as covering everything since the last period
// kept before it ended, so the streak holds at that period.

/// A check-in's streak.
public struct StreakResult: Sendable, Hashable {
    /// Periods kept in the current run. A rest day does not add to it.
    public var length: Int
    /// `week` for a weekly count, else `day`.
    public var unit: SchedulePeriod
    public var longest: Int
    /// Today (this week) is kept already.
    public var thisPeriodMet: Bool
    /// Rest days forgiven inside the current run.
    public var rested: Int

    public init(length: Int = 0, unit: SchedulePeriod = .day, longest: Int = 0, thisPeriodMet: Bool = false, rested: Int = 0) {
        self.length = length
        self.unit = unit
        self.longest = longest
        self.thisPeriodMet = thisPeriodMet
        self.rested = rested
    }
}

public extension CheckinModel {
    /// The streak on the day `today`. A day key alone has no clock, so
    /// last night's catch-up is closed unless `opts.now` says when it is.
    ///
    /// `opts.device` sharpens the catch-up's close (and the end of a
    /// random window past midnight). `opts.pausedUntil` is the
    /// account-wide pause and `opts.pauses` the account's recorded pauses.
    /// All zeros for a check-in with no valid id, a `today` that is no
    /// day, and no kept period.
    func streak(_ checkin: CheckinDef?, records: [OccurrenceRecord], today: String, opts: CheckinOptions = .init()) -> StreakResult {
        streak(checkin, records, todayKey: isDay(today) ? today : nil, now: opts.now, opts)
    }

    /// The streak at `now`, which is also the clock: last night's catch-up
    /// stays open in it until it closes.
    func streak(_ checkin: CheckinDef?, records: [OccurrenceRecord], now: Date, opts: CheckinOptions = .init()) -> StreakResult {
        streak(checkin, records, todayKey: dayKey(now), now: now, opts)
    }
}

extension CheckinModel {
    private enum Judgement {
        /// Kept.
        case met
        /// Not kept yet, and still open: today, or last night's catch-up.
        case pending
        /// Neutral: a weekday the schedule skips, or a paused period.
        case off
        case miss
    }

    private func streak(_ checkin: CheckinDef?, _ records: [OccurrenceRecord], todayKey: String?, now: Date?,
                        _ opts: CheckinOptions) -> StreakResult {
        let schedule = Self.normalizeSchedule(checkin?.schedule)
        let weekly = schedule.isWeekly
        let empty = StreakResult(unit: weekly ? .week : .day)
        guard let checkin, let id = checkin.id, isValidCheckinId(id), let todayKey else { return empty }

        // Finished occurrences by period, future ones left out.
        var kept = JSStringMap<Int>()
        for occurrence in occurrencesOf(records, id) {
            if !occurrence.finished || jsTextAfter(occurrence.date, todayKey) { continue }
            // A week the JS's own keys cannot name is kept under a null key
            // there, which no walk reaches: it is left out here.
            guard let period = weekly ? weekStart(occurrence.date) : occurrence.date else { continue }
            kept.update(period, default: 0) { $0 += 1 }
        }
        guard let earliest = kept.keys.min(by: { $0.utf16.lexicographicallyPrecedes($1.utf16) }) else { return empty }

        let need = schedule.kind == .count ? schedule.count : 1
        let restAllowed = !weekly && schedule.kind != .anytime
        let step = weekly ? 7.0 : 1.0
        let current = weekly ? weekStart(todayKey) : todayKey
        var pending = [current]
        if schedule.kind == .times || schedule.kind == .random, let now, let yesterday = addDays(todayKey, -1),
           let close = closeOf(checkin, device: opts.device, date: yesterday), JSTime.ms(now) < JSTime.ms(close) {
            // A catch-up, or a late window, is still open.
            pending.append(yesterday)
        }

        func startOf(_ key: String?) -> Double? {
            key.flatMap { parseDay($0) }.map(JSTime.ms)
        }
        func endOf(_ key: String?) -> Double? {
            key.flatMap { addDays($0, step) }.flatMap { parseDay($0) }.map(JSTime.ms)
        }
        func isPending(_ key: String?) -> Bool {
            pending.contains { other in
                switch (other, key) {
                case (nil, nil): true
                case let (other?, key?): JSText.utf8Equal(other, key)
                default: false
                }
            }
        }
        func unpaused(_ key: String?) -> Judgement {
            if let key, (kept[key] ?? 0) >= need { return .met }
            if isPending(key) { return .pending }
            if !weekly, !(key.map { runsOn(checkin, $0) } ?? false) { return .off }
            return .miss
        }
        /// The period before `key`, or nil where the walk ends: no key, or
        /// one that does not move back. (In a zone that left a day out
        /// whole, the JS's `addDays(key, -1)` from the day after answers
        /// `key` again, and its loop never ends.)
        func before(_ key: String?) -> String? {
            guard let key, let previous = addDays(key, -step), jsTextAfter(key, previous) else { return nil }
            return previous
        }

        // The paused stretches, recorded and inferred. An unrecorded pause
        // ending at `end` (infinity: still paused) starts where the last
        // period kept before the one it ended in finishes.
        let own = pauseSpans(checkin.pauses)
        let account = pauseSpans(opts.pauses)
        var spans = own + account
        let nowRef = now.map(JSTime.ms) ?? startOf(todayKey) ?? 0
        func inferred(_ end: Double) -> PauseSpan {
            var key = current
            if end.isFinite {
                let day = dayKey(JSTime.date(ms: end - 1))
                key = weekly ? weekStart(day) : day
            }
            if let found = key, let current, jsTextAfter(found, current) { key = current }
            key = before(key)
            while let candidate = key, jsTextAtLeast(candidate, earliest) {
                if unpaused(candidate) == .met { break }
                key = before(candidate)
            }
            // With no key left the JS holds a null start, which compares as 0.
            return (endOf(key) ?? 0, end)
        }
        if checkin.raw["paused"] == .bool(true), !own.contains(where: { $0.end == .infinity }) {
            spans.append(inferred(.infinity))
        }
        if let until = time(opts.pausedUntil), !account.contains(where: { $0.start < until && $0.end >= until }) {
            spans.append(inferred(until > nowRef ? .infinity : until))
        }

        func judge(_ key: String?) -> Judgement {
            let judgement = unpaused(key)
            return judgement == .miss && Self.overlaps(spans, startOf(key), endOf(key)) ? .off : judgement
        }
        /// The run ending at `from`, walking back.
        func walk(_ from: String?) -> (length: Int, rested: Int) {
            var length = 0
            var rested = 0
            var restsSinceKept = 0
            var usedWeeks: [String?] = []
            var key = from
            while let period = key, jsTextAtLeast(period, earliest) {
                switch judge(period) {
                case .met:
                    length += 1
                    rested += restsSinceKept
                    restsSinceKept = 0
                case .miss:
                    let week = weekStart(period)
                    let used = usedWeeks.contains { other in
                        switch (other, week) {
                        case (nil, nil): true
                        case let (other?, week?): JSText.utf8Equal(other, week)
                        default: false
                        }
                    }
                    if !restAllowed || used { return (length, rested) }
                    usedWeeks.append(week)
                    restsSinceKept += 1
                case .pending, .off:
                    break
                }
                key = before(period)
            }
            return (length, rested)
        }

        let run = walk(current)
        // A run can only be longest at its last kept period (one whose next
        // is not kept).
        var longest = run.length
        for period in kept.keys where judge(period) == .met && judge(addDays(period, step)) != .met {
            longest = max(longest, walk(period).length)
        }
        return StreakResult(length: run.length, unit: weekly ? .week : .day, longest: longest,
                            thisPeriodMet: judge(current) == .met, rested: run.rested)
    }
}
