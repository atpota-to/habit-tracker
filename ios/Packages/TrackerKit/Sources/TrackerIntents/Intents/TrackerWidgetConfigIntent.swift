// How a tracker's own widget and the Log widget are set up (docs/ios/port/
// 21-appintents-siri.md §10.4, §10.5): which tracker and what a tap on it
// does, and which trackers to log.

#if canImport(AppIntents)
import AppIntents
import TrackerKit

/// What a tap on a tracker's widget does.
public enum WidgetTapChoice: String, AppEnum {
    case log, open

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "When Tapped"
    public static let caseDisplayRepresentations: [WidgetTapChoice: DisplayRepresentation] = [
        .log: DisplayRepresentation(title: "Log it", subtitle: nil, image: .init(systemName: "plus.circle")),
        .open: DisplayRepresentation(title: "Open its page", subtitle: nil, image: .init(systemName: "arrow.up.forward.app")),
    ]

    public var tap: TrackerGlance.Tap {
        switch self {
        case .log: .log
        case .open: .open
        }
    }
}

public struct TrackerWidgetConfigIntent: WidgetConfigurationIntent {
    public static let title: LocalizedStringResource = "Tracker"
    public static let description = IntentDescription("Shows one tracker: where it stands, and a tap to log it.")

    /// None shows the account's first.
    @Parameter(title: "Tracker")
    public var tracker: TrackerEntity?

    @Parameter(title: "When Tapped", default: .log)
    public var tap: WidgetTapChoice

    public init() {}
}

public struct QuickLogWidgetConfigIntent: WidgetConfigurationIntent {
    public static let title: LocalizedStringResource = "Log"
    public static let description = IntentDescription("Trackers to log with one tap each. Choose which, or leave it to show what’s still to do today.")

    /// None shows every tracker logged by hand, what is still to do first.
    @Parameter(title: "Trackers")
    public var trackers: [TrackerEntity]?

    public init() {}
}
#endif
