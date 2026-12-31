// What a tracker's page is read with (docs/ios/port/05-utils-trackers.md
// §2.5): the day it is, the calendar and the person's units, and a number
// tracker's figures as every part of its page prints them. Internal: the
// screens call `TrackerPage`, `TrackerPageLog` and `BoardTiles`.

import Foundation

/// `n one` or `n many`, the number as it is.
func pageCount(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n == 1 ? one : many)" }

/// The day a page is drawn on, and how it reads days and figures.
struct PageReader {
    let now: Date
    let cal: JSCalendar
    let locale: Locale
    let viewer: UnitsViewer
    let dates: Dates
    /// Today's key.
    let today: String

    init(now: Date, cal: JSCalendar, locale: Locale, viewer: UnitsViewer) {
        self.now = now
        self.cal = cal
        self.locale = locale
        self.viewer = viewer
        dates = Dates(cal: cal, words: DateWords(locale: locale, cal: cal))
        today = cal.dayKey(now)
    }

    /// The same moment `weeks` weeks away, the wall clock kept, so a clock
    /// change never moves it a day.
    func weeksAway(_ weeks: Int) -> PageReader {
        guard weeks != 0 else { return self }
        let p = cal.parts(of: now)
        // Past ±10⁷ weeks JS has no such date either.
        let days = 7 * min(max(weeks, -10_000_000), 10_000_000)
        return PageReader(now: cal.make(p.year, p.month0, p.day + days, p.hour, p.minute, p.second), cal: cal,
                          locale: locale, viewer: viewer)
    }

    var goals: GoalEngine { GoalEngine(cal: cal, viewer: viewer) }
    var metrics: TrackerMetrics { TrackerMetrics(cal: cal, locale: locale, words: dates.words) }

    // MARK: Days

    /// The Monday to Sunday week `now` is in, as day keys.
    func week() -> (from: String, to: String) {
        let cols = dates.weekWindow(anchor: now, now: now).cols
        return (cols[0].key, cols[6].key)
    }

    /// `inWeek(entries, now)`: this week's entries, by their stored day.
    func inWeek(_ entries: [EntryRef]) -> [EntryRef] {
        let week = week()
        return entries.filter {
            guard case .string(let day)? = $0.value["date"] else { return false }
            return !Analytics.precedes(day, week.from) && !Analytics.precedes(week.to, day)
        }
    }

    func isToday(_ e: EntryRef) -> Bool { Units.isString(e.value["date"], today) }

    var yesterday: String { cal.dayKey(cal.addingDays(-1, to: now)) }

    /// `lastDayWord(key, now)`: "today", "yesterday", the weekday within the
    /// week ("Thursday"; a day ahead reads its weekday too), else "Oct 2"; ""
    /// for none.
    func lastDayWord(_ key: String?) -> String {
        guard let key, !key.isEmpty else { return "" }
        if JSText.utf8Equal(key, today) { return "today" }
        if JSText.utf8Equal(key, yesterday) { return "yesterday" }
        if let day = dates.parseDayKey(key), let midnight = dates.parseDayKey(today) {
            // Whole days between two local midnights: 23 and 25 hours are one.
            let gap = Double(JSEpoch.ms(midnight) - JSEpoch.ms(day)) / Double(JSEpoch.msPerDay)
            if jsRound(gap) < 7 { return dates.weekdayName(key) }
        }
        return dates.shortDate(key)
    }
}

// MARK: - Reads of an entry

extension EntryRef {
    /// The stored day, when it has one ("" and a value that isn't text are
    /// none).
    var pageDay: String? {
        guard case .string(let day)? = value["date"], !day.isEmpty else { return nil }
        return day
    }

    /// `Number(value) || 0`.
    var pageNumber: Double { Analytics.numberOr0(value["value"]) }
}

extension [EntryRef] {
    /// The latest day any of them is on; nil for none.
    var latestDay: String? {
        var last: String?
        for e in self {
            guard let day = e.pageDay else { continue }
            if last.map({ Analytics.precedes($0, day) }) ?? true { last = day }
        }
        return last
    }

    /// `valuesByDate(entries)[day]`: the day's last entry's stored number, nil
    /// for no entry, or one without a value.
    func stored(on day: String) -> Double? {
        let raw = last { Units.isString($0.value["date"], day) }?.value["value"]
        return Units.isNullish(raw) ? nil : Analytics.numberOr0(raw)
    }
}

extension TrackerRef {
    /// `inputMethodOf(tracker) || fallback` as the web compares it: the raw
    /// word, so one this build doesn't know is no input it does.
    func inputWord(or fallback: String = "value") -> String {
        switch value["inputMethod"] {
        case .string(let word)? where !word.isEmpty: word
        case let raw where jsTruthy(raw): ""
        default: fallback
        }
    }

    /// `value.name || fallback`.
    public func nameWord(or fallback: String) -> String { Analytics.truthyString(value["name"]) ?? fallback }

    /// A form's column by its key, as stored; nil without one.
    func column(_ key: String) -> JSONObject? { Units.findByKey(value["fields"], key) }

    /// `goal?.type === type && goal.targetValue != null`.
    func hasTarget(_ type: String) -> Bool {
        guard let g = goal?.raw else { return false }
        return Units.isString(g["type"], type) && !Units.isNullish(g["targetValue"])
    }
}

// MARK: - A number's figures

/// A number tracker's figures as its page prints them: a measured one in the
/// reader's units, else the stored number at the tracker's own places with
/// its unit.
struct PageAmount {
    let tracker: TrackerRef
    let holder: FigureHolder
    /// `value.scale || 0`, as the printing reads it.
    let places: Double
    /// The same held to 0…6, as the arithmetic reads it.
    let scale: Int
    let unit: String
    let reader: PageReader

    init(_ t: TrackerRef, _ reader: PageReader) {
        tracker = t
        holder = FigureHolder(t)
        let raw = t.value["scale"]
        places = jsTruthy(raw) ? jsNumber(raw) : 0
        scale = Scale.clamp(raw)
        unit = Connections.text(t.value["unit"])
        self.reader = reader
    }

    /// `fromStored(Number(x) || 0, scale)`.
    func real(_ stored: JSONValue?) -> Double { fromStored(Analytics.numberOr0(stored), scale: scale) }

    /// `realOf(entry, scale)`: nil for a value that isn't a finite number.
    func real(of e: EntryRef) -> Double? {
        let v = jsNumber(e.value["value"])
        return v.isFinite ? fromStored(v, scale: scale) : nil
    }

    /// `fmtReal`: "14.2".
    func full(_ n: Double) -> String { Readings.fmtReal(n, scale: places, locale: reader.locale, viewer: reader.viewer) }
    /// `fmtShort`: "20" for 20.0.
    func short(_ n: Double) -> String { Readings.fmtShort(n, scale: places, locale: reader.locale, viewer: reader.viewer) }

    /// `text`, which prints `n`, with its unit: a count of another app's
    /// records singular for one ("1 post").
    func withUnit(_ text: String, of n: Double) -> String {
        let unit = Connections.unitFor(tracker, n)
        return unit.isEmpty ? text : "\(text) \(unit)"
    }

    /// `measuredFigure(tracker, n, opts)`: nil for free text.
    func measured(_ n: Double, trim: Bool? = nil, bare: Bool = false) -> String? {
        Figures.measuredFigure(holder, n, FigureOpts(trim: trim, bare: bare), viewer: reader.viewer)
    }

    /// `measuredChange(tracker, from, to)`: nil for free text.
    func change(from: Double, to: Double) -> MeasuredChange? {
        FigureHelpers.measuredChange(holder, from: from, to: to, viewer: reader.viewer)
    }

    /// "5.9 km" from here to there, without its sign.
    func between(_ from: Double, _ to: Double) -> String {
        change(from: from, to: to)?.text ?? withUnit(full(abs(to - from)), of: abs(to - from))
    }

    /// The unit `n` reads in: the person's for a measured one.
    func readerUnit(_ n: Double) -> String {
        Figures.isMeasured(holder) ? Figures.figureUnit(holder, viewer: reader.viewer) : Connections.unitFor(tracker, n)
    }

    /// The figure alone: "14.1".
    func bare(_ n: Double) -> String { measured(n, bare: true) ?? full(n) }

    /// A target as short as it is true: "20 km".
    func target(_ n: Double) -> String { measured(n, trim: true) ?? withUnit(short(n), of: n) }

    /// The figure and its unit.
    func counted(_ n: Double) -> String { measured(n) ?? withUnit(full(n), of: n) }
}
