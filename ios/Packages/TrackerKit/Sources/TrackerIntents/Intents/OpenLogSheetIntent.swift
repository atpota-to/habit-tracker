// Opening a tracker's log sheet (docs/ios/port/21-appintents-siri.md §10.4,
// §10.5): what a widget's own button for logging runs. A small widget is one
// link, so a button in it that goes somewhere of its own has to be an intent.

#if canImport(AppIntents) && os(iOS)
import AppIntents
import Foundation
import TrackerKit

public struct OpenLogSheetIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open a Tracker’s Log Sheet"
    public static let description = IntentDescription("Opens a tracker ready to log.", categoryName: "Trackers")
    public static let supportedModes: IntentModes = .foreground(.immediate)
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }
    /// A widget's button, not a shortcut: Log Value and the rest log without
    /// the app.
    public static let isDiscoverable = false

    @Parameter(title: "Tracker")
    public var tracker: TrackerEntity

    @Dependency private var navigator: TrackerNavigator

    public init() {}

    public init(tracker: TrackerEntity) { self.tracker = tracker }

    public func perform() async throws -> some IntentResult {
        await navigator.open(Paths.trackerPath(tracker.id, suffix: TrackerSuffix.log.rawValue))
        return .result()
    }
}
#endif
