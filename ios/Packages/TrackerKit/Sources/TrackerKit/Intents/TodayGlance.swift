// What the Today widget shows (docs/ios/port/21-appintents-siri.md §10.1, §12):
// how much of today is done, and the trackers to do it with, of the whole
// account or of one area.

import Foundation

public struct TodayGlance: Sendable, Hashable {
    /// One tracker of it.
    public struct Row: Sendable, Hashable, Identifiable {
        public var tracker: TrackerSnapshot
        public var isDone: Bool

        public var id: String { tracker.id }
        /// One tap logs it; anything else is opened.
        public var isHabit: Bool { tracker.isHabit }

        public init(tracker: TrackerSnapshot, isDone: Bool) {
            self.tracker = tracker
            self.isDone = isDone
        }
    }

    /// The area it is of; nil for every tracker.
    public var area: FolderSnapshot?
    public var done: Int
    public var total: Int
    /// The yes or no trackers, done or not, then what else has nothing today
    /// yet. Each in the area's order, or the account's.
    public var rows: [Row]

    public init(area: FolderSnapshot? = nil, done: Int, total: Int, rows: [Row]) {
        self.area = area
        self.done = done
        self.total = total
        self.rows = rows
    }

    /// - Parameters:
    ///   - areas: the ones asked for, first to last: the widget's own, then the
    ///     Focus's. One that isn't this account's, is gone, or has nothing to
    ///     log is passed over, so a widget is never empty for it.
    ///   - now: a day the app hasn't been open on starts with nothing done.
    public init(_ snapshot: WidgetSnapshot, areas: [String?] = [], now: Date, cal: JSCalendar) {
        let known = Dictionary(snapshot.trackers.map { ($0.id, $0) }) { first, _ in first }
        func members(_ folder: FolderSnapshot) -> [TrackerSnapshot] {
            folder.memberIDs.compactMap { known[$0] }.filter { $0.substrate != .project }
        }
        area = areas.lazy.compactMap { id in id.flatMap { id in snapshot.folders.first { $0.id == id } } }
            .first { members($0).contains { !$0.fillsIn } }
        let progress = snapshot.progress(now: now, cal: cal), left = Set(progress.remaining.map(\.id))
        let held = area.map(members) ?? snapshot.trackers
        if area == nil {
            (done, total) = (progress.done, progress.total)
        } else {
            // One that fills itself in is only counted once it has.
            let counted = held.filter { !$0.fillsIn || snapshot.isDone($0.id, now: now, cal: cal) }
            total = counted.count
            done = counted.count { !left.contains($0.id) }
        }
        let habits = held.filter(\.isHabit).map { Row(tracker: $0, isDone: snapshot.isDone($0.id, now: now, cal: cal)) }
        rows = habits + held.filter { !$0.isHabit && left.contains($0.id) }.map { Row(tracker: $0, isDone: false) }
    }

    /// The rows there is room for, in their order: what is still to do before
    /// what is done, and a yes or no before anything that has to be opened.
    public func rows(limit: Int) -> [Row] {
        guard rows.count > limit else { return rows }
        func rank(_ row: Row) -> Int { row.isHabit ? row.isDone ? 1 : 0 : 2 }
        let kept = Set(rows.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.prefix(limit).map(\.element.id))
        return rows.filter { kept.contains($0.id) }
    }
}
