// A tracker's month and a number's week on its page (docs/ios/port/
// 05-utils-trackers.md §2.5.3, §2.5.4; `src/utils/trackerPage.js#monthModel`,
// `#weekStats`): the calendar of days logged with the month's total beside its
// name ("47.6 km · 7 days"), and the week's rows ("Total", "Best day").

import Foundation

/// One month of a tracker: what `MonthGridModel` draws, and its heading.
public struct MonthModel: Sendable, Hashable {
    /// "2026-10".
    public var key: String
    /// "October", in English as the web has it.
    public var name: String
    public var year: Int
    /// How many days it has.
    public var days: Int
    /// The 1st's column, 0 for Monday.
    public var startWeekday: Int
    /// The days of the month that count as logged, in order.
    public var done: [Int]
    /// Today's day of the month; nil for a month wholly past, 0 for one ahead.
    public var today: Int?
    /// "47.6 km · 7 days"; "" for a tracker with nothing ever logged, whose
    /// head and history say so already.
    public var meta: String
    /// Something was logged before it.
    public var hasPrev: Bool
    /// It is before this month.
    public var hasNext: Bool

    public init(key: String, name: String, year: Int, days: Int, startWeekday: Int, done: [Int], today: Int?, meta: String,
                hasPrev: Bool, hasNext: Bool) {
        self.key = key
        self.name = name
        self.year = year
        self.days = days
        self.startWeekday = startWeekday
        self.done = done
        self.today = today
        self.meta = meta
        self.hasPrev = hasPrev
        self.hasNext = hasNext
    }
}

/// A label and its figure: "Best day", "8.0 km".
public struct StatRow: Sendable, Hashable {
    public var label: String
    public var value: String

    public init(label: String, value: String) {
        self.label = label
        self.value = value
    }
}

// MARK: - The month

extension TrackerPage {
    private static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September",
                                 "October", "November", "December"]

    /// `monthModel(tracker, entries, anchor, now, { withoutTotal, ctx })`: the
    /// month `anchor` is in. `withoutTotal` is `metricYields(…).monthTotal`: a
    /// tile prints this month's total, so its heading keeps only the days. A
    /// workout's distance goes too while its private values aren't read
    /// (`context`'s parts state).
    public static func monthModel(_ t: TrackerRef, _ entries: [EntryRef], anchor: Date, now: Date, cal: JSCalendar,
                                  locale: Locale, withoutTotal: Bool = false, context: ProjectContext? = nil,
                                  viewer: UnitsViewer) -> MonthModel {
        let page = PageReader(now: now, cal: cal, locale: locale, viewer: viewer)
        let at = cal.parts(of: anchor)
        let key = "\(at.year)-\(JSEpoch.pad2(at.month0 + 1))"
        let nowKey = JSText.utf16Prefix(page.today, 7)
        let current = JSText.utf8Equal(key, nowKey)
        let past = Analytics.precedes(key, nowKey)

        let yesNo = t.substrate == .number && t.inputWord() == "toggle"
        var inMonth: [EntryRef] = [], logged: [EntryRef] = []
        var done: Set<Int> = []
        var earliest = page.today
        var any = false
        for e in entries {
            guard let day = e.pageDay else { continue }
            any = true
            if Analytics.precedes(day, earliest) { earliest = day }
            guard day.utf8.prefix(7).elementsEqual(key.utf8) else { continue }
            inMonth.append(e)
            // A yes/no's recorded miss is no day logged.
            guard !yesNo || e.pageNumber > 0 else { continue }
            logged.append(e)
            let n = jsNumber(string: String(decoding: day.utf8.dropFirst(8).prefix(2), as: UTF8.self))
            if let n = Int(exactly: n) { done.insert(n) }
        }

        let bare = withoutTotal && current
        let meta = !any ? ""
            : Workout.isWorkout(t)
            ? workoutMonthMeta(t, inMonth, bare: bare || heldColumn(t, entries, "distance", context), page)
            : monthMeta(t, inMonth, logged, days: done.count, bare: bare, page)
        return MonthModel(key: key, name: months[at.month0], year: at.year,
                          days: cal.parts(of: cal.make(at.year, at.month0 + 1, 0)).day,
                          startWeekday: (cal.parts(of: cal.make(at.year, at.month0, 1)).weekday0 + 6) % 7,
                          done: done.sorted(), today: current ? cal.parts(of: now).day : past ? nil : 0, meta: meta,
                          hasPrev: Analytics.precedes(JSText.utf16Prefix(earliest, 7), key), hasNext: past)
    }

    /// The month's total in words; `bare` leaves the total out and keeps the
    /// day count.
    private static func monthMeta(_ t: TrackerRef, _ inMonth: [EntryRef], _ logged: [EntryRef], days n: Int, bare: Bool,
                                  _ page: PageReader) -> String {
        let days = pageCount(n, "day", "days")
        switch t.substrate {
        case .time?:
            if n == 0 { return "Nothing yet" }
            if bare { return days }
            return "\(DurationText.formatDurationPadded(inMonth.reduce(0) { $0 + $1.pageNumber })) · \(days)"
        case .list?:
            let words = listWords(t)
            return inMonth.isEmpty ? String(words.none.dropLast()) : pageCount(inMonth.count, words.one, words.many)
        case .dataset?: return n == 0 ? "No sessions yet" : pageCount(n, "session", "sessions")
        case .game?: return inMonth.isEmpty ? "No matches yet" : "\(inMonth.count) played"
        case .project?: return ""
        case .number?, nil: break
        }
        if n == 0 { return "Nothing yet" }
        let input = t.inputWord()
        if input == "toggle" { return "\(days) done" }
        let amount = PageAmount(t, page)
        let values = logged.compactMap(amount.real(of:))
        let sum = values.reduce(0, +)
        let mean = sum / Double(max(values.count, 1))
        if input == "rating" {
            return "Average \(JSFormat.formatNum(jsRound(mean * 10) / 10, locale: page.locale)) · \(days)"
        }
        if addsUp(t) { return bare ? days : "\(amount.counted(sum)) · \(days)" }
        if let average = amount.measured(mean) { return "Average \(average) · \(days)" }
        // One place at least, so an average of whole numbers isn't rounded away.
        let places = max(amount.places, 1)
        let k = pow(10, places)
        let average = Readings.fmtShort(jsRound(mean * k) / k, scale: places, locale: page.locale, viewer: page.viewer)
        return "Average \(average)\(amount.unit.isEmpty ? "" : " \(amount.unit)") · \(days)"
    }

    /// A workout's heading: "63.2 km · 9 runs"; "9 runs" when `bare`, when the
    /// column is off or when no row this month says a distance.
    private static func workoutMonthMeta(_ t: TrackerRef, _ inMonth: [EntryRef], bare: Bool, _ page: PageReader) -> String {
        let sport = Workout.sportEntry(of: t)
        if inMonth.isEmpty { return "No \(sport.plural) yet" }
        let count = Workout.countWords(Double(inMonth.count), sport, locale: page.locale)
        if bare || t.column("distance") == nil { return count }
        let distances = inMonth.compactMap { e -> Double? in
            let stored = Units.findByKey(e.value["fields"], "distance")?["value"]
            let n = Units.isNullish(stored) ? .nan : jsNumber(stored)
            return n.isFinite ? n : nil
        }
        guard !distances.isEmpty,
              let figure = Figures.measuredFigureStored(FigureHolder(t), distances.reduce(0, +), distanceColumn, viewer: page.viewer),
              !figure.isEmpty else { return count }
        return "\(figure) · \(count)"
    }

    /// `shiftMonth(key, delta)`: the first day of the month `delta` months
    /// from "2026-10"; nil for a key that isn't a month's.
    public static func shiftMonth(_ key: String, by delta: Int, cal: JSCalendar) -> Date? {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.count >= 2, let year = parts[0], let month = parts[1] else { return nil }
        return cal.make(year, month - 1 + delta, 1)
    }

    // MARK: A number's week

    /// `weekStats(tracker, entries, now)`: a rating averages, a yes/no counts
    /// the days done, an amount that adds up totals with its best day, and a
    /// measurement averages with its span; none for a tracker that isn't a
    /// number.
    public static func weekStats(_ t: TrackerRef, _ entries: [EntryRef], now: Date, cal: JSCalendar, locale: Locale,
                                 viewer: UnitsViewer) -> [StatRow] {
        guard t.substrate == .number else { return [] }
        let page = PageReader(now: now, cal: cal, locale: locale, viewer: viewer)
        let window = page.dates.weekWindow(anchor: now, now: now)
        let figures = Readings(cal: cal, locale: locale, words: page.dates.words, viewer: viewer)
            .weekNumberFigures(t, entries: entries, window: window, now: now)
        let week = page.inWeek(entries)
        let logged = "\(week.count) of \(figures.days)"
        let mean = figures.mean.flatMap { $0.isEmpty ? nil : $0 } ?? "Nothing yet"
        switch t.inputWord() {
        case "toggle":
            let kept = week.count { $0.pageNumber > 0 }
            return [StatRow(label: "Days done", value: "\(kept) of \(figures.days)"),
                    StatRow(label: "Days missed", value: "\(week.count - kept)")]
        case "rating":
            return [StatRow(label: "Average", value: mean), StatRow(label: "Days rated", value: logged)]
        default:
            break
        }
        let amount = PageAmount(t, page)
        let values = week.compactMap(amount.real(of:))
        var rows: [StatRow]
        if addsUp(t, limit: true) {
            rows = [StatRow(label: "Total", value: amount.counted(values.reduce(0, +)))]
            if let best = values.max() { rows.append(StatRow(label: "Best day", value: amount.counted(best))) }
        } else {
            rows = [StatRow(label: "Average", value: mean)]
            if values.count > 1, let low = values.min(), let high = values.max() {
                let to = amount.measured(high) ?? amount.withUnit(amount.full(high), of: high)
                rows.append(StatRow(label: "Lowest to highest", value: "\(amount.bare(low)) to \(to)"))
            }
        }
        rows.append(StatRow(label: "Days logged", value: logged))
        return rows
    }
}
