// What each widget has to draw, and when it is drawn again (docs/ios/port/
// 21-appintents-siri.md §10; 11-screens-home-checkin.md §3.9;
// 13-screens-social-you.md §18), read from the snapshot alone: the app may not
// have been open for days.

import Foundation

/// What a widget has, or why it has nothing.
public enum GlanceReading<Value: Sendable & Hashable>: Sendable, Hashable {
    case ready(Value)
    /// In a few words, and where a tap leads.
    case nothing(String, path: String)

    public var value: Value? {
        if case .ready(let value) = self { value } else { nil }
    }
}

/// One drawing of a widget, from `date` on.
public struct GlanceMoment<Value: Sendable & Hashable>: Sendable, Hashable {
    public var date: Date
    public var reading: GlanceReading<Value>

    public init(date: Date, reading: GlanceReading<Value>) {
        self.date = date
        self.reading = reading
    }
}

public enum GlanceTimeline {
    /// When the day after `now`'s begins. Not a day after this one's start,
    /// which is one in the morning where the clocks go forward at midnight.
    public static func nextDay(after now: Date, cal: JSCalendar) -> Date { cal.startOfDay(cal.addingDays(1, to: now)) }

    /// Today, and tomorrow with nothing done yet.
    ///
    /// - Parameter areas: as `TodayGlance` takes them.
    public static func today(_ snapshot: WidgetSnapshot?, areas: [String?] = [], now: Date, cal: JSCalendar) -> [GlanceMoment<TodayGlance>] {
        let days = [now, nextDay(after: now, cal: cal)]
        return timeline(snapshot, at: days) { snapshot, at in
            let glance = TodayGlance(snapshot, areas: areas, now: at, cal: cal)
            return glance.total == 0 && glance.rows.isEmpty ? .nothing("There are no trackers for today.", path: Paths.trackersPath) : .ready(glance)
        }
    }

    /// The check-in there is to start, for as far ahead as is known.
    public static func nextCheckin(_ snapshot: WidgetSnapshot?, now: Date) -> [GlanceMoment<NextCheckinSnapshot>] {
        timeline(snapshot, at: [now] + (snapshot?.checkinMoments ?? []).map(\.from).filter { $0 > now }) { snapshot, at in
            if let next = snapshot.nextCheckin(at: at) { return .ready(next) }
            let words = if snapshot.checkins.isEmpty {
                snapshot.checkinsRead ? "No check-ins yet." : "Your check-ins haven’t loaded yet."
            } else {
                snapshot.pausedUntil.map { $0 > at } == true ? "Check-ins are paused." : "Nothing to ask right now."
            }
            return .nothing(words, path: Paths.checkinsPath)
        }
    }

    public static func challenge(_ snapshot: WidgetSnapshot?, now: Date, cal: JSCalendar) -> [GlanceMoment<ChallengeGlance>] {
        timeline(snapshot, at: [now] + (snapshot?.challenge?.changes(after: now, cal: cal) ?? [])) { snapshot, at in
            guard let standing = snapshot.challenge else {
                // In none, or none that the app has read yet: it can't tell which.
                return .nothing("The challenge you’re in that ends soonest shows here.", path: Paths.groupsPath)
            }
            return .ready(ChallengeGlance(standing, now: at, cal: cal))
        }
    }

    /// One tracker: now, at midnight, and whenever its figure turns into
    /// another one with nothing more logged.
    ///
    /// - Parameter id: the tracker the widget was set up with; nil shows the
    ///   account's first, so a widget just placed is never empty.
    public static func tracker(_ snapshot: WidgetSnapshot?, id: String?, tap: TrackerGlance.Tap = .log, now: Date,
                               cal: JSCalendar) -> [GlanceMoment<TrackerGlance>] {
        func chosen(_ snapshot: WidgetSnapshot) -> TrackerSnapshot? {
            guard let id else { return snapshot.trackers.first }
            return snapshot.trackers.first { $0.id == id }
        }
        let turns = snapshot.flatMap { s in chosen(s).map { s.figureTurns(of: $0.id, after: now) } } ?? []
        let dates = [now] + Set(turns + [nextDay(after: now, cal: cal)]).sorted()
        return timeline(snapshot, at: dates) { snapshot, at in
            guard let tracker = chosen(snapshot) else {
                return id == nil
                    ? .nothing("No trackers yet.", path: Paths.newTrackerPath)
                    : .nothing("This tracker is archived or gone. Edit the widget to choose another.", path: Paths.listPath)
            }
            return .ready(TrackerGlance(tracker: tracker, figure: snapshot.figure(of: tracker.id, at: at),
                                        isDone: snapshot.isDone(tracker.id, now: at, cal: cal),
                                        week: snapshot.week(of: tracker.id, at: at, cal: cal), tap: tap))
        }
    }

    /// The trackers to log, today and tomorrow with nothing done yet.
    public static func quickLog(_ snapshot: WidgetSnapshot?, ids: [String] = [], now: Date, cal: JSCalendar) -> [GlanceMoment<QuickLogGlance>] {
        timeline(snapshot, at: [now, nextDay(after: now, cal: cal)]) { snapshot, at in
            let glance = QuickLogGlance(snapshot, ids: ids, now: at, cal: cal)
            return glance.items.isEmpty ? .nothing("No trackers to log yet.", path: Paths.newTrackerPath) : .ready(glance)
        }
    }

    private static func timeline<Value>(_ snapshot: WidgetSnapshot?, at dates: [Date],
                                        _ reading: (WidgetSnapshot, Date) -> GlanceReading<Value>) -> [GlanceMoment<Value>] {
        guard let snapshot, snapshot.did != nil else {
            return [GlanceMoment(date: dates[0], reading: .nothing("Open the app and sign in first.", path: Paths.homePath))]
        }
        guard snapshot.isRead else {
            return [GlanceMoment(date: dates[0], reading: .nothing("Your trackers haven’t loaded yet.", path: Paths.homePath))]
        }
        return dates.map { GlanceMoment(date: $0, reading: reading(snapshot, $0)) }
    }
}
