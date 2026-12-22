// The running clock as a Live Activity (docs/ios/port/21-appintents-siri.md
// §11.1). There is one clock, so starting another changes the same activity:
// everything about it is state. The widget extension draws it.

#if canImport(AppIntents) && os(iOS)
import ActivityKit
import Foundation
import TrackerKit

public struct TimerActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var trackerID: String
        public var trackerName: String
        public var category: String?
        public var startedAt: Date
        public var labelID: TrackerLabel

        public init(_ clock: RunningClockSnapshot) {
            trackerID = clock.trackerID
            trackerName = clock.trackerName
            category = clock.category
            startedAt = clock.startedAt
            labelID = clock.labelID
        }
    }

    /// Whose clock it is, for as long as it lives.
    public var accountDID: String

    public init(accountDID: String) { self.accountDID = accountDID }
}
#endif
