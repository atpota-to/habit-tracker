// "What's my Run streak" (docs/ios/port/21-appintents-siri.md §7.8). Only the
// app can work one out.

#if canImport(AppIntents)
import AppIntents
import Foundation
import TrackerKit

public struct GetStreakIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Streak"
    public static let description = IntentDescription("Says the current streak for a tracker.", categoryName: "Progress")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Tracker", requestValueDialog: "Which tracker?")
    public var tracker: TrackerEntity

    @Dependency private var backend: TrackerBackend

    public init() {}

    public static var parameterSummary: some ParameterSummary {
        Summary("Get the streak for \(\.$tracker)")
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let tracker = self.tracker
        let days = try await backend.service.streak(trackerID: tracker.id, now: .now)
        let dialog: IntentDialog = days == 0
            ? "\(tracker.name) has no streak going."
            : "\(tracker.name): \(JSFormat.pluralize(days, "day"))."
        return .result(value: days, dialog: dialog)
    }
}
#endif
