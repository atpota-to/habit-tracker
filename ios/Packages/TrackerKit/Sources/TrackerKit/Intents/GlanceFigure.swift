// What a tracker's own widget says of it (docs/ios/port/21-appintents-siri.md
// §10.4): the head of its page, in words, with how far its goal has got. The
// app works it out and a widget only reads it (`WidgetSnapshot.figures`), so
// the widget and the page never disagree.
//
// The app may not be opened for days, and a figure for "today" or "this week"
// is another one tomorrow or on Monday. So each tracker has its figure from
// now on, while nothing more is logged: today's, then whatever it turns into
// at the start of each of the next seven days, of next month and of next year.

import Foundation

/// The head of a tracker's page as its widget draws it.
public struct GlanceFigure: Sendable, Hashable, Codable {
    /// "This week"; "Today", "Latest", "Streak", "Steps".
    public var label: String
    /// "14.1"; nil when there is nothing to print yet.
    public var value: String?
    /// "of 20 km".
    public var unit: String
    /// "5.9 km to go this week."
    public var note: String
    /// How far a goal has got, 0 to 1; nil where the head draws no bar.
    public var progress: Double?
    /// Where the goal's plan stands today, 0 to 1 (D-30).
    public var mark: Double?

    public init(label: String, value: String? = nil, unit: String = "", note: String = "", progress: Double? = nil, mark: Double? = nil) {
        self.label = label
        self.value = value
        self.unit = unit
        self.note = note
        self.progress = progress
        self.mark = mark
    }

    public init(_ hero: HeroModel) {
        self.init(label: hero.label, value: hero.value, unit: hero.unit, note: hero.note)
        guard let bar = hero.progress, bar.max > 0, bar.value.isFinite, bar.max.isFinite else { return }
        progress = Swift.min(1, Swift.max(0, bar.value / bar.max))
        mark = bar.mark.map { Swift.min(1, Swift.max(0, $0)) }
    }

    /// "14.1 of 20 km"; nil with no figure.
    public var line: String? {
        guard let value, !value.isEmpty else { return nil }
        return unit.isEmpty ? value : "\(value) \(unit)"
    }

    /// The note without its full stop, for a place with one line: "5.9 km to
    /// go this week".
    public var shortNote: String { note.hasSuffix(".") ? String(note.dropLast()) : note }

    /// All of it in one breath: "This week, 14.1 of 20 km. 5.9 km to go this
    /// week."
    public var spoken: String {
        let head = [label, line].compactMap { $0.flatMap { $0.isEmpty ? nil : $0 } }.joined(separator: ", ")
        return [head, note].filter { !$0.isEmpty }.joined(separator: head.hasSuffix(".") ? " " : ". ")
    }
}

/// A tracker's figure from a moment on.
public struct GlanceFigureMoment: Sendable, Hashable, Codable {
    public var from: Date
    public var figure: GlanceFigure

    public init(from: Date, figure: GlanceFigure) {
        self.from = from
        self.figure = figure
    }
}

extension GlanceFigure {
    /// When a figure may be another one though nothing is logged: the start of
    /// today, of each of the next seven days, of next month and of next year.
    /// The first is the day's start, not `now`, so two snapshots of one day
    /// say the same.
    static func turns(after now: Date, cal: JSCalendar) -> [Date] {
        let today = cal.startOfDay(now), parts = cal.parts(of: now)
        let days = (1 ... 7).map { cal.startOfDay(cal.addingDays($0, to: today)) }
        let later = [cal.make(parts.year, parts.month0 + 1, 1), cal.make(parts.year + 1, 0, 1)]
        return [today] + Set(days + later).filter { $0 > today }.sorted()
    }

    /// The figure from each of `turns` on, less those that say what the one
    /// before them does. The first, the day's start, is read at `now`: the
    /// day so far is over, and what the page says now is what counts.
    static func moments(at turns: [Date], now: Date, _ figure: (Date) -> GlanceFigure) -> [GlanceFigureMoment] {
        var out: [GlanceFigureMoment] = []
        for (index, turn) in turns.enumerated() {
            let next = figure(index == 0 ? now : turn)
            if out.last?.figure != next { out.append(GlanceFigureMoment(from: turn, figure: next)) }
        }
        return out
    }
}

public extension WidgetSnapshot {
    /// What a tracker's widget says at `now`, however long ago this was
    /// written; nil for one with no figure here.
    func figure(of trackerID: String, at now: Date) -> GlanceFigure? {
        guard let moments = figures?[trackerID], !moments.isEmpty else { return nil }
        return (moments.last { $0.from <= now } ?? moments[0]).figure
    }

    /// When a tracker's figure next turns into another one, after `now`.
    func figureTurns(of trackerID: String, after now: Date) -> [Date] {
        (figures?[trackerID] ?? []).map(\.from).filter { $0 > now }
    }
}

// MARK: - The week

/// One of a tracker's last seven days, as its widget draws them.
public struct GlanceDay: Sendable, Hashable {
    /// "M".
    public var letter: String
    /// Was anything logged on it? For a yes or no, was it a yes: what
    /// `WidgetSnapshot.doneToday` says of today.
    public var isLogged: Bool

    public init(letter: String, isLogged: Bool) {
        self.letter = letter
        self.isLogged = isLogged
    }

    /// The seven days that end on `at`'s, oldest first.
    ///
    /// - Parameter logged: the day keys something was logged on.
    static func week(endingAt at: Date, logged: Set<String>, cal: JSCalendar) -> [GlanceDay] {
        let days = CheckinModel(cal: cal), today = cal.dayKey(at)
        return (0 ..< 7).compactMap { index in
            guard let key = days.addDays(today, Double(index - 6)), let weekday = days.isoWeekday(key) else { return nil }
            return GlanceDay(letter: letters[weekday - 1], isLogged: logged.contains(key))
        }
    }

    /// Monday first.
    private static let letters = ["M", "T", "W", "T", "F", "S", "S"]

    /// "Logged on 5 of the last 7 days."
    public static func spoken(_ week: [GlanceDay]) -> String {
        "Logged on \(week.filter(\.isLogged).count) of the last \(week.count) days."
    }
}

public extension WidgetSnapshot {
    /// A tracker's last seven days at `now`, today last, however long ago
    /// this was written: a day since then has nothing logged. nil for one
    /// with no days here (`loggedDays`).
    func week(of trackerID: String, at now: Date, cal: JSCalendar) -> [GlanceDay]? {
        guard let days = loggedDays?[trackerID] else { return nil }
        return GlanceDay.week(endingAt: now, logged: Set(days), cal: cal)
    }
}
