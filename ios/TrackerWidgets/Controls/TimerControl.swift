// Starts or stops one time tracker's clock, from Control Centre, the Lock
// Screen or the Action button (docs/ios/port/21-appintents-siri.md §10.2).

import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit
import WidgetKit

struct TimerControl: ControlWidget {
    static let kind = WidgetKinds.timerControl

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: Self.kind, provider: TimerControlProvider()) { state in
            ControlWidgetToggle(isOn: state.isRunning, action: ToggleTimerIntent(tracker: state.tracker.map(TimeTrackerEntity.init(snapshot:)))) {
                Label(state.tracker?.name ?? "Timer", systemImage: "stopwatch")
            } valueLabel: { isOn in
                Text(isOn ? "Running" : "Stopped")
            }
            .tint(state.tracker?.labelID.palette.solid)
            .privacySensitive()
        }
        .displayName("Timer")
        .description("Start or stop a time tracker.")
        .promptsForUserConfiguration()
    }
}

nonisolated struct TimerControlProvider: AppIntentControlValueProvider {
    func previewValue(configuration: SelectTimerControlIntent) -> TimerControlReading { TimerControlReading() }

    func currentValue(configuration: SelectTimerControlIntent) async throws -> TimerControlReading {
        TimerControlReading(GlanceFile.read(), trackerID: configuration.tracker?.id, running: SharedClockMirror.read())
    }
}
