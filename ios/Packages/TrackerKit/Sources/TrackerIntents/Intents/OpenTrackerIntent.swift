// Opening a tracker's page (docs/ios/port/21-appintents-siri.md §7.10): what a
// Spotlight result opens. One open intent for each kind of entity.

#if canImport(AppIntents) && os(iOS)
import AppIntents
import Foundation
import TrackerKit

@AppIntent(schema: .system.open)
public struct OpenTrackerIntent: OpenIntent {
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    public var target: TrackerEntity

    @Dependency private var navigator: TrackerNavigator

    public init() {}

    public func perform() async throws -> some IntentResult {
        await navigator.open(Paths.trackerPath(target.id))
        return .result()
    }
}
#endif
