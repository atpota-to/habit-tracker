// What a control says of the tracker it was set up with (docs/ios/port/
// 21-appintents-siri.md §10.2). Its setting outlives the account it was made
// in, so the tracker is looked up in the snapshot each time: one of another
// account, archived or gone reads as none, and is not named.

import Foundation

public struct HabitControlReading: Sendable, Hashable {
    /// nil: nothing to mark, and nothing to say.
    public var habit: TrackerSnapshot?
    public var isDone: Bool

    public init(habit: TrackerSnapshot? = nil, isDone: Bool = false) {
        self.habit = habit
        self.isDone = isDone
    }

    public init(_ snapshot: WidgetSnapshot?, habitID: String?, now: Date, cal: JSCalendar) {
        self.init()
        guard let snapshot, let habit = snapshot.tracker(habitID), habit.isHabit else { return }
        self.habit = habit
        isDone = snapshot.isDone(habit.id, now: now, cal: cal)
    }
}

public struct TimerControlReading: Sendable, Hashable {
    public var tracker: TrackerSnapshot?
    public var isRunning: Bool

    public init(tracker: TrackerSnapshot? = nil, isRunning: Bool = false) {
        self.tracker = tracker
        self.isRunning = isRunning
    }

    /// - Parameter running: the one clock, whichever tracker's it is.
    public init(_ snapshot: WidgetSnapshot?, trackerID: String?, running: RunningClockSnapshot?) {
        self.init()
        guard let tracker = snapshot?.tracker(trackerID), tracker.substrate == .time else { return }
        self.tracker = tracker
        isRunning = running?.trackerID == tracker.id
    }
}

extension WidgetSnapshot {
    /// One of this account's, while anybody is signed in.
    func tracker(_ id: String?) -> TrackerSnapshot? {
        guard did != nil, let id else { return nil }
        return trackers.first { $0.id == id }
    }
}
