// A yes or no, done or not today (docs/ios/port/21-appintents-siri.md §7.2):
// one intent for Siri, a widget's button and the control.

#if canImport(AppIntents)
import AppIntents
import Foundation
import TrackerKit

public struct MarkHabitDoneIntent: SetValueIntent, UndoableIntent {
    public static let title: LocalizedStringResource = "Mark Habit Done"
    public static let description = IntentDescription("Marks a yes or no tracker done, or not done, for today.", categoryName: "Logging")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Habit", requestValueDialog: "Which habit?")
    public var habit: HabitEntity

    @Parameter(title: "Done", default: true, displayName: .init(true: "done", false: "not done"))
    public var value: Bool

    @Dependency private var backend: TrackerBackend

    public init() {}

    public init(habit: HabitEntity, value: Bool = true) {
        self.habit = habit
        self.value = value
    }

    public static var parameterSummary: some ParameterSummary {
        Summary("Mark \(\.$habit) as \(\.$value)")
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let habit = self.habit, done = value, service = backend.service
        let wasDone = try await !service.todayProgress(now: .now).remaining.contains { $0.id == habit.id }
        try await service.setDone(trackerID: habit.id, done: done, day: .now)
        // Only a change can be undone: one said twice is still done.
        if wasDone != done {
            await undoManager?.registerUndo(withTarget: backend) { backend in
                Task { try? await backend.service.setDone(trackerID: habit.id, done: !done, day: .now) }
            }
        }
        return .result(dialog: done ? "\(habit.name) is done for today." : "\(habit.name) is cleared for today.")
    }
}
#endif
