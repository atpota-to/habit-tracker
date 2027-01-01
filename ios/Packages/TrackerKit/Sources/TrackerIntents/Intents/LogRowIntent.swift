// A row of a form from one line, "Reps=10, Weight=60 kg", for Shortcuts
// (docs/ios/port/21-appintents-siri.md §7.9): each form has columns of its
// own, which an intent can't ask for one by one. Only the app's store may place
// a row, since a column of it may be private.

#if canImport(AppIntents)
import AppIntents
import Foundation
import TrackerKit

public struct LogRowIntent: AppIntent {
    public static let title: LocalizedStringResource = "Log a Form"
    public static let description = IntentDescription(
        "Logs a row of a form, like a set of lifts or a meal. Write each column and its value with a comma between them: Exercise=Squat, Reps=8, Weight=82.5 kg. Entries are public records on your PDS unless the tracker lives in a space.",
        categoryName: "Logging")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Form", requestValueDialog: "Which form?")
    public var tracker: DatasetTrackerEntity

    @Parameter(title: "Values", description: "Like Exercise=Squat, Reps=8, Weight=82.5 kg.", inputOptions: String.IntentInputOptions(keyboardType: .default, multiline: true),
               requestValueDialog: "What goes in each column?")
    public var values: String

    @Parameter(title: "Note", inputOptions: String.IntentInputOptions(keyboardType: .default, multiline: true))
    public var note: String?

    @Parameter(title: "Date", description: "Defaults to today.", kind: .date)
    public var date: Date?

    @Dependency private var backend: TrackerBackend

    public init() {}

    public init(tracker: DatasetTrackerEntity) { self.tracker = tracker }

    public static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$values) to \(\.$tracker)") {
            \.$note
            \.$date
        }
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let row = try await backend.service.logRow(trackerID: tracker.id, values: values, note: note, day: date ?? .now)
        return .result(dialog: "Logged the \(row.noun) to \(row.trackerName): \(row.line).")
    }
}
#endif
