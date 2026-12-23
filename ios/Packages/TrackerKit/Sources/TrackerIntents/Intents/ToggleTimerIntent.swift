// The timer control's switch (docs/ios/port/21-appintents-siri.md §7.4, §10.2).

#if canImport(AppIntents) && os(iOS)
import AppIntents
import Foundation
import TrackerKit

public struct ToggleTimerIntent: SetValueIntent, LiveActivityIntent {
    public static let title: LocalizedStringResource = "Start or Stop Timer"
    public static let isDiscoverable = false
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    /// nil on a control nobody has set up, or set up in another account: it
    /// then does nothing either way.
    @Parameter(title: "Tracker")
    public var tracker: TimeTrackerEntity?

    @Parameter(title: "Running")
    public var value: Bool

    @Dependency private var backend: TrackerBackend

    public init() {}

    public init(tracker: TimeTrackerEntity?) { self.tracker = tracker }

    public func perform() async throws -> some IntentResult {
        guard let tracker else { return .result() }
        let service = backend.service
        if value {
            let change = try await service.startClock(trackerID: tracker.id, category: nil)
            await TimerActivityController.shared.show(change.started, accountDID: change.accountDID)
            await SharedClockMirror.write(change.started)
        } else {
            // A control drawn before another clock was started must not stop
            // that one.
            let running = try await service.runningClock()
            if let running, running.trackerID != tracker.id { return .result() }
            _ = try await service.stopClock()
            await TimerActivityController.shared.end()
            await SharedClockMirror.write(nil)
        }
        return .result()
    }
}
#endif
