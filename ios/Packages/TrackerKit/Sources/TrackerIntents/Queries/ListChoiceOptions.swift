// What the choice picked beside it can be; none for a journal
// (docs/ios/port/21-appintents-siri.md §7.5).

#if canImport(AppIntents)
import AppIntents

public struct ListChoiceOptions: DynamicOptionsProvider {
    @IntentParameterDependency<AddNoteIntent>(\.$tracker) var intent

    public init() {}

    public func results() async throws -> [String] { intent?.tracker.vocabulary ?? [] }
}
#endif
