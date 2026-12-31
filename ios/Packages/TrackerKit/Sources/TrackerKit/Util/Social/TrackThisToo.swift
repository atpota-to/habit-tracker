// Track this too's words (docs/ios/port/12-screens-trackers.md §9.3, §13.1;
// 13-screens-social-you.md §2.12, §20; `src/screens/friends/trackToo.js`). The
// app adds the copying itself (`TrackThisToo.copy`).

import Foundation

public enum TrackThisToo {
    /// Why it holds: a toast, and the phrase that ends the button's name.
    public struct Wait: Sendable, Hashable {
        public let toast: String
        public let label: String

        public init(toast: String, label: String) {
            self.toast = toast
            self.label = label
        }
    }

    /// `TRACK_TOO_WAITS`: until your trackers are read whole, having no copy
    /// here proves nothing, and a second one would be made. nil once they are.
    public static func waits(_ own: OwnRecordsState) -> Wait? {
        switch own {
        case .known: nil
        case .wait: Wait(toast: "Your trackers are still loading.", label: "your trackers are still loading")
        case .failed:
            Wait(toast: "Couldn’t load your trackers, so whether you track this already isn’t known.",
                 label: "your trackers couldn’t be loaded")
        case .offline:
            Wait(toast: "Your trackers load when you’re back online, and then you can track this too.",
                 label: "your trackers load when you’re back online")
        }
    }

    public static let failed = "Couldn’t copy that tracker. Try again."
    public static let failedTTL: Duration = .seconds(4)
    /// The made toast's action.
    public static let open = "Open"
    public static let madeTTL: Duration = .seconds(5)

    /// "Run is in your trackers, off your profile.": `record` the one copied,
    /// `name` what the row called it, `visibility` what the copy started with.
    public static func made(_ record: TrackerValue, name: String = "", visibility: TrackerVisibility) -> String {
        let named = Analytics.truthyString(record.raw["name"]) ?? (name.isEmpty ? "It" : name)
        return "\(named) is in your trackers, \(visibility == .public ? "public on your profile" : "off your profile")."
    }
}
