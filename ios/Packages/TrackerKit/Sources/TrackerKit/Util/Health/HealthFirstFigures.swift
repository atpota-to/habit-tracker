// What a tracker shows of Apple Health the moment it is linked (docs/ios/port/
// 25-health-opt-in.md §4.7): today's figure and the week's bars, or a workout
// tracker's latest one.

import Foundation

public struct HealthFirstFigures: Sendable, Hashable {
    /// The seven days ending today, less those before the first it fills in.
    public struct Week: Sendable, Hashable {
        /// Real amounts, nil for a day with none; a time tracker's are seconds.
        public var values: [Double?]
        /// The letters under the bars.
        public var letters: [String]
        /// "Last 7 days: Mon 12: 1,250 ml, Tue 13: none".
        public var label: String
    }

    /// "1,250 ml"; "10.2 km · 52:10 · 5:07 /km". nil: none yet.
    public var figure: String?
    /// nil for what no bar can stand for, and where every day is empty.
    public var week: Week?

    /// - Parameter entries: with Apple Health's among them
    ///   (`TrackerStore.readEntries`).
    /// - Parameter since: the first day it fills in from (26 §1.5): one before
    ///   it has no bar and no word, rather than "none". nil: it isn't said.
    public init(_ t: TrackerRef, entries: [EntryRef], now: Date, cal: JSCalendar, locale: Locale, viewer: UnitsViewer,
                since: String? = nil) {
        func newest(_ rows: [EntryRef]) -> String? {
            let line = TrackerPage.historyItems(t, rows, now: now, limit: 1, cal: cal, locale: locale, viewer: viewer).first
            return line.flatMap { $0.reading.isEmpty ? nil : $0.reading }
        }
        guard !Workout.isWorkout(t) else {
            figure = newest(entries)
            return
        }
        let today = cal.dayKey(now), isTimed = t.substrate == .time, model = CheckinModel(cal: cal)
        let days = (0 ..< 7).reversed().compactMap { model.addDays(today, Double(-$0)) }
            .filter { day in since.map { !Analytics.precedes(day, $0) } ?? true }
        let byDay = Dictionary(grouping: entries) { $0.pageDay ?? "" }
        func words(_ day: String) -> String? {
            guard let rows = byDay[day] else { return nil }
            return isTimed ? DurationText.formatDuration(rows.map(\.pageNumber).reduce(0, +)) : newest(rows)
        }
        figure = words(today)
        guard isTimed || t.substrate == .number else { return }
        let values = days.map { day in
            byDay[day].map { rows in rows.map { isTimed ? $0.pageNumber : fromStored($0.entry.value ?? 0, scale: t.tracker.effectiveScale) }.reduce(0, +) }
        }
        guard values.contains(where: { $0 != nil }) else { return }
        let dates = Dates(cal: cal, words: DateWords(locale: locale, cal: cal))
        week = Week(
            values: values, letters: days.map { String(dates.dayName($0).prefix(1)) },
            label: "\(HealthWords.lastDays): " + days.map { "\(dates.dayName($0)): \(words($0) ?? "none")" }.joined(separator: ", "))
    }
}
