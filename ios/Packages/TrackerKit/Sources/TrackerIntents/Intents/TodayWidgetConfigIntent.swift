// Which area the Today widget shows (docs/ios/port/21-appintents-siri.md §10.1);
// none for every tracker.

#if canImport(AppIntents)
import AppIntents

public struct TodayWidgetConfigIntent: WidgetConfigurationIntent {
    public static let title: LocalizedStringResource = "Today"
    public static let description = IntentDescription("Shows today’s trackers, all of them or one area’s.")

    @Parameter(title: "Area")
    public var folder: FolderEntity?

    public init() {}
}
#endif
