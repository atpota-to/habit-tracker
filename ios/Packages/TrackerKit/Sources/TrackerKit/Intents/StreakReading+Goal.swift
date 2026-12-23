// The streak a tracker's goal is on (docs/ios/port/21-appintents-siri.md §7.8;
// `src/utils/goals.js`, a streak goal's). A forgiving one's goal reads a share
// of its days, but a streak is still how many in a row.

import Foundation

public extension StreakReading {
    init(_ t: TrackerRef, entries: [EntryRef], now: Date, cal: JSCalendar) {
        guard Units.isString(t.value["goal"]?.objectValue?["type"], "streak") else {
            self.init(count: 0)
            return
        }
        // A number's entries are its counts; anything else counts what was
        // logged that day.
        let series = t.substrate == .number ? entries.map(\.dayValue) : Analytics.dailyItemCounts(entries), period = Metrics.habitPeriod(t)
        self.init(count: Metrics(cal: cal).habitStreak(series, period: period, target: Metrics.habitTarget(t), now: now),
                  period: Metrics.periodLabel[period] ?? "day")
    }
}
