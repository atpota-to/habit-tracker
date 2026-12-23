// Searching the Trackers list (docs/ios/port/21-appintents-siri.md §7.10): what
// Spotlight opens when it found more than it shows. The app types the words in
// `.onAppIntentExecution`.

#if canImport(AppIntents) && os(iOS)
import AppIntents
import Foundation

@AppIntent(schema: .system.searchInApp)
public struct SearchTrackersIntent: ShowInAppSearchResultsIntent, TargetContentProvidingIntent {
    public static let searchScopes: [StringSearchScope] = [.general]
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    public var criteria: StringSearchCriteria

    public init() {}

    public func perform() async throws -> some IntentResult { .result() }
}
#endif
