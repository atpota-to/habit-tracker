// Opening a tracker's page (docs/ios/port/21-appintents-siri.md §7.10): what a
// Spotlight result opens. One open intent for each kind of entity.

#if canImport(AppIntents) && os(iOS)
import AppIntents
import Foundation

@AppIntent(schema: .system.open)
public struct OpenTrackerIntent: OpenIntent, TargetContentProvidingIntent {
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    public var target: TrackerEntity

    public init() {}

    public func perform() async throws -> some IntentResult { .result() }
}
#endif
