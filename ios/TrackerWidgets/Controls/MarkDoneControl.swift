// Marks one yes or no tracker done for today (docs/ios/port/
// 21-appintents-siri.md §10.2). One said twice is still done.

import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit
import WidgetKit

struct MarkDoneControl: ControlWidget {
    static let kind = WidgetKinds.markDoneControl

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: Self.kind, provider: MarkDoneProvider()) { state in
            ControlWidgetButton(action: Self.action(state)) {
                Label(state.habit?.name ?? "Mark done", systemImage: state.isDone ? "checkmark.circle.fill" : "circle")
                if state.habit != nil { Text(state.isDone ? "Done today" : "Not done yet") }
            }
            .tint(state.habit?.labelID.palette.solid)
            .disabled(state.habit == nil)
            .privacySensitive()
        }
        .displayName("Mark done")
        .description("Mark a yes or no tracker done for today.")
        .promptsForUserConfiguration()
    }

    /// With none chosen there is nothing to press it for.
    private static func action(_ state: HabitControlReading) -> MarkHabitDoneIntent {
        state.habit.map { MarkHabitDoneIntent(habit: HabitEntity(snapshot: $0)) } ?? MarkHabitDoneIntent()
    }
}

nonisolated struct MarkDoneProvider: AppIntentControlValueProvider {
    func previewValue(configuration: SelectHabitControlIntent) -> HabitControlReading { HabitControlReading() }

    func currentValue(configuration: SelectHabitControlIntent) async throws -> HabitControlReading {
        HabitControlReading(GlanceFile.read(), habitID: configuration.habit?.id, now: .now, cal: .current)
    }
}
