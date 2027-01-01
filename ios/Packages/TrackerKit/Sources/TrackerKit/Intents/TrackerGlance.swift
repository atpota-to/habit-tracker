// What a tracker's own widget and the Log widget show (docs/ios/port/
// 21-appintents-siri.md §10.4, §10.5): one tracker with the head of its page,
// and a handful of trackers to log with one press each. Both are read from the
// snapshot alone, and both lead to the log sheet, not only to the page.

import Foundation

/// One tracker, on a widget of its own.
public struct TrackerGlance: Sendable, Hashable {
    /// What a press on the widget does.
    public enum Tap: String, Sendable, Hashable, CaseIterable {
        /// Opens its log sheet.
        case log
        /// Opens its page.
        case open
    }

    public var tracker: TrackerSnapshot
    /// nil for one whose figures show only in the app, and in a file from
    /// before there were any.
    public var figure: GlanceFigure?
    public var isDone: Bool
    /// Its last seven days, today last, for a widget with room for them; nil
    /// for a project and for one whose figures show only in the app.
    public var week: [GlanceDay]?
    public var tap: Tap

    public init(tracker: TrackerSnapshot, figure: GlanceFigure? = nil, isDone: Bool = false, week: [GlanceDay]? = nil, tap: Tap = .log) {
        self.tracker = tracker
        self.figure = figure
        self.isDone = isDone
        self.week = week
        self.tap = tap
    }

    /// One tap logs it where it stands.
    public var isHabit: Bool { tracker.isHabit }

    /// Where a press leads: its log sheet, or its page when that was asked for
    /// or there is no sheet to open.
    public var path: String { tap == .log ? tracker.logPath : Paths.trackerPath(tracker.id) }

    /// The whole widget in one breath: "Run. This week, 14.1 of 20 km. 5.9 km
    /// to go this week."
    public var spoken: String {
        [tracker.name, figure?.spoken ?? ""].filter { !$0.isEmpty }.joined(separator: ". ")
    }
}

public extension TrackerSnapshot {
    /// Is it logged by hand through its log sheet? A project's steps are
    /// ticked on its page, and one that logs itself takes no hand log.
    var takesLog: Bool { substrate != .project && !isConnected && !isArchived }

    /// Its page with the log sheet open; the page alone where there is none.
    var logPath: String { Paths.trackerPath(id, suffix: takesLog ? TrackerSuffix.log.rawValue : nil) }
}

/// The Log widget: trackers to log, each one press away.
public struct QuickLogGlance: Sendable, Hashable {
    public struct Item: Sendable, Hashable, Identifiable {
        public var tracker: TrackerSnapshot
        public var isDone: Bool

        public var id: String { tracker.id }
        /// One tap logs it; anything else opens its log sheet.
        public var isHabit: Bool { tracker.isHabit }

        public init(tracker: TrackerSnapshot, isDone: Bool = false) {
            self.tracker = tracker
            self.isDone = isDone
        }
    }

    /// Those chosen, in the order they were chosen; with none chosen, every
    /// tracker logged by hand, what is still to do today first.
    public var items: [Item]

    public init(items: [Item]) { self.items = items }

    /// - Parameter ids: the trackers the widget was set up with. One that is
    ///   gone, archived or another account's is passed over.
    public init(_ snapshot: WidgetSnapshot, ids: [String] = [], now: Date, cal: JSCalendar) {
        let known = Dictionary(snapshot.trackers.map { ($0.id, $0) }) { first, _ in first }
        func item(_ tracker: TrackerSnapshot) -> Item { Item(tracker: tracker, isDone: snapshot.isDone(tracker.id, now: now, cal: cal)) }
        var seen: Set<String> = []
        let chosen = ids.compactMap { known[$0] }.filter { seen.insert($0.id).inserted }
        if !chosen.isEmpty {
            items = chosen.map(item)
            return
        }
        let left = Set(snapshot.progress(now: now, cal: cal).remaining.map(\.id))
        let byHand = snapshot.trackers.filter(\.takesLog)
        items = (byHand.filter { left.contains($0.id) } + byHand.filter { !left.contains($0.id) }).map(item)
    }
}
