// A line in a journal, or a choice (docs/ios/port/21-appintents-siri.md §7.5).
// No photo: one is uploaded first, and a space takes none at all.

#if canImport(AppIntents)
import AppIntents
import Foundation
import TrackerKit

public struct AddNoteIntent: AppIntent {
    public static let title: LocalizedStringResource = "Add a Note"
    public static let description = IntentDescription(
        "Adds an entry to a list tracker. Nothing is overwritten: a day can hold many entries. Entries are public records on your PDS unless the tracker lives in a space.",
        categoryName: "Logging")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Tracker", requestValueDialog: "Which list?")
    public var tracker: ListTrackerEntity

    @Parameter(title: "Text", inputOptions: String.IntentInputOptions(keyboardType: .default, multiline: true),
               requestValueDialog: "What should it say?")
    public var text: String

    @Parameter(title: "Title")
    public var title: String?

    @Parameter(title: "Choice", optionsProvider: ListChoiceOptions())
    public var choice: String?

    @Dependency private var backend: TrackerBackend

    public init() {}

    public static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$text) to \(\.$tracker)") {
            \.$title
            \.$choice
        }
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let tracker = self.tracker
        try await backend.service.addListEntry(trackerID: tracker.id, text: text, title: title, choice: choice)
        return .result(dialog: "Added to \(tracker.name).")
    }
}
#endif
