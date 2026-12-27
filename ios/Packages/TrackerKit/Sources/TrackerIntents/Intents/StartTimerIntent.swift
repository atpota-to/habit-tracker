// Starting a clock (docs/ios/port/21-appintents-siri.md §7.4, §14). There is one
// for the whole account: the one that runs is stopped and logged first.

#if canImport(AppIntents) && os(iOS)
import AppIntents
import Foundation
import TrackerKit

public struct StartTimerIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Start Timer"
    public static let description = IntentDescription(
        "Starts the clock on a time tracker. A clock that’s already running stops and is logged first.", categoryName: "Timer")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Tracker", requestValueDialog: "Which timer?")
    public var tracker: TimeTrackerEntity?

    @Parameter(title: "Category", optionsProvider: TimeCategoryOptions())
    public var category: String?

    @Dependency private var backend: TrackerBackend

    public init() {}

    public init(tracker: TimeTrackerEntity, category: String? = nil) {
        self.tracker = tracker
        self.category = category
    }

    public static var parameterSummary: some ParameterSummary {
        Summary("Start \(\.$tracker)") { \.$category }
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let tracker = try await named()
        let change = try await backend.service.startClock(trackerID: tracker.id, category: category)
        await TimerActivityController.shared.follow(backend.service)
        if let before = change.stoppedPrevious {
            return .result(dialog: "Stopped \(before.trackerName) after \(spokenDuration(before.seconds)). \(tracker.name) is running.")
        }
        return .result(dialog: "\(tracker.name) is running.")
    }

    /// Only "Start a timer" was said: the usual one, and it asks which when
    /// there is none (C-27).
    private func named() async throws -> TimeTrackerEntity {
        if let tracker { return tracker }
        if let usual = try await backend.service.usualTimer() { return TimeTrackerEntity(snapshot: usual) }
        return try await $tracker.requestValue("Which timer?")
    }
}
#endif
