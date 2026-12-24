// Searching the Trackers list (docs/ios/port/21-appintents-siri.md §7.10): what
// Spotlight opens when it found more than it shows.

#if canImport(AppIntents) && os(iOS)
import AppIntents
import Foundation

@AppIntent(schema: .system.searchInApp)
public struct SearchTrackersIntent: ShowInAppSearchResultsIntent {
    public static let searchScopes: [StringSearchScope] = [.general]
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    public var criteria: StringSearchCriteria

    @Dependency private var navigator: TrackerNavigator

    public init() {}

    public func perform() async throws -> some IntentResult {
        await navigator.search(criteria.term)
        return .result()
    }
}
#endif
