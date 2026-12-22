// The time a set of samples covers (docs/ios/port/20-healthkit.md §5.3): a
// night's sleep from a watch, a phone and another app is counted once.

import Foundation

public enum Intervals {
    /// Seconds covered by at least one interval, in any order.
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
}
