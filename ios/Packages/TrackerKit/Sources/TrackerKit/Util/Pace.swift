// A project's pace (docs/ios/port/04-utils-core.md §1.14, §2.15, §3.8;
// `src/utils/pace.js`): the share of its steps done against the share of
// its days gone, start to finish-by. A goal's pace toward its date,
// checkpoints and all, is `GoalPace` (`goalPace.js`, D-30).
//
// DAYS. `daysBetween` is the JS's raw millisecond arithmetic on local
// midnights (`setHours(0, 0, 0, 0)`, then `Math.round(ms / 86400000)`), so
// a 23- or 25-hour day still counts one (04 §2.0.1's list of such places).
// The JS takes a Date or an ISO string; here the caller parses a stored
// date first (`JSDate.parse`), so every input is a real instant.
//
// THE CLOCK. The JS defaults `today = new Date()`; here `today:` has no
// default (04 §0 fact 15, C-31).

import Foundation

/// `projectPace`'s result: `{ hasPace, onPace, expectedPct }`. With no
/// start or no finish-by there is no pace (`onPace` and `expectedPct` nil).
public struct ProjectPaceResult: Sendable, Hashable {
    public var hasPace: Bool
    public var onPace: Bool?
    /// The share of the days gone, 0…1.
    public var expectedPct: Double?

    public init(hasPace: Bool, onPace: Bool?, expectedPct: Double?) {
        self.hasPace = hasPace
        self.onPace = onPace
        self.expectedPct = expectedPct
    }
}

/// `pace.js` in one zone (`cal`).
public struct Pace: Sendable {
    public let cal: JSCalendar

    public init(cal: JSCalendar) {
        self.cal = cal
    }

    /// `daysBetween(a, b)`: whole local days from `a`'s midnight to `b`'s,
    /// negative when `b` is earlier. The milliseconds between the two
    /// midnights over 86,400,000, rounded (ties toward +∞), so a DST day
    /// reads as one.
    public func daysBetween(_ a: Date, _ b: Date) -> Int {
        let ms = JSEpoch.ms(cal.startOfDay(b)) - JSEpoch.ms(cal.startOfDay(a))
        return Int(jsRound(Double(ms) / Double(JSEpoch.msPerDay)))
    }

    /// `projectPace({ startDate, targetDate, actualPct, today })`: the share
    /// of the days from start to finish-by gone today (at least one day in
    /// all, held to 0…1), and whether the share done (`actualPct`) keeps up
    /// with it. No start or no finish-by: no pace.
    public func projectPace(startDate: Date?, targetDate: Date?, actualPct: Double = 0,
                            today: Date) -> ProjectPaceResult {
        guard let startDate, let targetDate else {
            return ProjectPaceResult(hasPace: false, onPace: nil, expectedPct: nil)
        }
        let totalDays = Swift.max(1, daysBetween(startDate, targetDate))
        let elapsed = Swift.max(0, Swift.min(totalDays, daysBetween(startDate, today)))
        let expectedPct = Double(elapsed) / Double(totalDays)
        // `actualPct >= expectedPct`: a NaN share done never keeps up, as in JS.
        return ProjectPaceResult(hasPace: true, onPace: actualPct >= expectedPct, expectedPct: expectedPct)
    }
}
