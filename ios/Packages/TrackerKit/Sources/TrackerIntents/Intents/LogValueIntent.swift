// "Log 5 to Run" (docs/ios/port/21-appintents-siri.md §7.1). The service reads
// the figure in the unit said, or in the one the tracker reads in, and says
// back what was stored.

#if canImport(AppIntents)
import AppIntents
import Foundation
import TrackerKit

public struct LogValueIntent: AppIntent {
    public static let title: LocalizedStringResource = "Log a Value"
    public static let description = IntentDescription(
        "Records today’s value for a number tracker. Logging the same day again replaces it. Entries are public records on your PDS unless the tracker lives in a space.",
        categoryName: "Logging")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Tracker", requestValueDialog: "Which tracker?")
    public var tracker: NumberTrackerEntity

    @Parameter(title: "Value", requestValueDialog: "How much?")
    public var value: Double

    @Parameter(title: "Unit", description: "Leave it out to log in the unit the tracker reads in.")
    public var unit: IntentUnit?

    @Parameter(title: "Date", description: "Defaults to today.", kind: .date)
    public var date: Date?

    @Dependency private var backend: TrackerBackend

    public init() {}

    public init(tracker: NumberTrackerEntity, value: Double, unit: IntentUnit? = nil) {
        self.tracker = tracker
        self.value = value
        self.unit = unit
    }

    public static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$value) \(\.$unit) to \(\.$tracker)") { \.$date }
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<Double> & ProvidesDialog {
        let tracker = self.tracker
        let logged = try await backend.service.logNumber(trackerID: tracker.id, value: value, unit: unit?.rawValue, day: date ?? .now)
        return .result(value: logged.value, dialog: "Logged \(logged.text) to \(tracker.name).")
    }
}
#endif
