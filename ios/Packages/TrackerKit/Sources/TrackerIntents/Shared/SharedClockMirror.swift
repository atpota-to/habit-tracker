// The running clock, where a widget or a control can read it at once
// (docs/ios/port/21-appintents-siri.md §3.3): the App Group's `runningClock`.
// It is the clock of the account you're in, or none.

#if canImport(AppIntents)
import Foundation
import TrackerKit
import WidgetKit

public enum SharedClockMirror {
    static let key = "runningClock"

    private static var defaults: UserDefaults? { UserDefaults(suiteName: SharedContainer.groupID) }

    public static func read() -> RunningClockSnapshot? {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(RunningClockSnapshot.self, from: $0) }
    }

    /// Writes it and has the timer control and the Today widget draw again;
    /// the clock already there asks for nothing.
    @MainActor
    public static func write(_ clock: RunningClockSnapshot?) {
        guard clock != read() else { return }
        if let clock, let data = try? JSONEncoder().encode(clock) {
            defaults?.set(data, forKey: key)
        } else {
            defaults?.removeObject(forKey: key)
        }
        ControlCenter.shared.reloadControls(ofKind: WidgetKinds.timerControl)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKinds.today)
    }
}
#endif
