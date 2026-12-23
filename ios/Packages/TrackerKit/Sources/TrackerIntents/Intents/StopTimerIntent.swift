// Stopping the clock that runs (docs/ios/port/21-appintents-siri.md §7.4), from
// Siri, the Live Activity's button or a shortcut.

#if canImport(AppIntents)
import AppIntents
import Foundation
import TrackerKit

/// "20 seconds", "1 hour, 2 minutes": never "1:02", which is heard as a time
/// of day.
func spokenDuration(_ seconds: Int) -> String {
    Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide, maximumUnitCount: 2))
}

#if os(iOS)
public struct StopTimerIntent: LiveActivityIntent {
    public static let title: LocalizedStringResource = "Stop Timer"
    public static let description = IntentDescription("Stops the running clock and logs the session.", categoryName: "Timer")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Dependency private var backend: TrackerBackend

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let session = try await backend.service.stopClock()
        await TimerActivityController.shared.end()
        await SharedClockMirror.write(nil)
        guard let session else { throw IntentFailure.noClock }
        return .result(value: session.seconds, dialog: "Logged \(spokenDuration(session.seconds)) of \(session.trackerName).")
    }
}
#endif
#endif
