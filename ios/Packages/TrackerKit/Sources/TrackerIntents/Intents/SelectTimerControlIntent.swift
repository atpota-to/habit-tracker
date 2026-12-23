// Which clock the timer control starts (docs/ios/port/21-appintents-siri.md
// §10.2).

#if canImport(AppIntents)
import AppIntents

public struct SelectTimerControlIntent: ControlConfigurationIntent {
    public static let title: LocalizedStringResource = "Choose Timer"
    public static let isDiscoverable = false

    @Parameter(title: "Tracker")
    public var tracker: TimeTrackerEntity?

    public init() {}
}
#endif
