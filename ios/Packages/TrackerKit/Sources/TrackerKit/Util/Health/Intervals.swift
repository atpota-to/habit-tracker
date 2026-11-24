import Foundation

// Time covered by a set of intervals (20 §5.3): the pure half of a night's
// sleep. Apple Health holds a night as many samples from several sources (a
// watch, the phone, other apps) that overlap, so the time asleep is the
// length of their union, never their sum.

public enum Intervals {
    /// The seconds covered by at least one of the intervals. Two that
    /// overlap, or that meet end to start, count once; the order they are
    /// given in does not matter.
    public static func unionDuration(_ intervals: [DateInterval]) -> TimeInterval {
        var total: TimeInterval = 0
        var current: DateInterval?
        for next in intervals.sorted(by: { $0.start < $1.start }) {
            if let c = current, next.start <= c.end {
                current = DateInterval(start: c.start, end: Swift.max(c.end, next.end))
            } else {
                if let c = current { total += c.duration }
                current = next
            }
        }
        if let c = current { total += c.duration }
        return total
    }

    /// The seconds of `window` covered by at least one of the intervals:
    /// each is cut to the window first, and one outside it counts nothing.
    /// With a night's window and its asleep samples, the time asleep that
    /// night (20 §5.3 `minutesAsleep`, before its division by 60).
    public static func unionDuration(_ intervals: [DateInterval], within window: DateInterval) -> TimeInterval {
        unionDuration(intervals.compactMap { $0.intersection(with: window) })
    }

    /// The night that ends on `day`: from 18:00 the evening before to 18:00
    /// on the day, local time (C-66). A night belongs to the day the person
    /// wakes on.
    ///
    /// The two ends are wall times, so the window is 25 hours across the
    /// night the clocks go back and 23 across the one they go forward.
    /// `day` is a local day key (`YYYY-MM-DD`), read as
    /// `JSCalendar.parseLocal` reads one; nil for anything else.
    ///
    /// 20 §5.3 builds the window inside its HealthKit query. It is here so
    /// that the arithmetic is tested where there is no HealthKit, and the
    /// app's query takes its two ends from this.
    public static func nightWindow(ending day: String, cal: JSCalendar) -> DateInterval? {
        guard let end = cal.parseLocal(day: day, hour: 18) else { return nil }
        let start = cal.addingDays(-1, to: end)
        guard start <= end else { return nil }
        return DateInterval(start: start, end: end)
    }
}
