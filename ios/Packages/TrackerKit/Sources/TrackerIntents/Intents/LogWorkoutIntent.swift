// A run, a ride or another workout, by its distance and time
// (docs/ios/port/21-appintents-siri.md §7.12). Only the app's store may place a
// row, since a column of it may be private.

#if canImport(AppIntents)
import AppIntents
import Foundation
import TrackerKit

public struct LogWorkoutIntent: AppIntent {
    public static let title: LocalizedStringResource = "Log a Workout"
    public static let description = IntentDescription(
        "Logs a run, ride, swim, walk, hike or row with its distance and moving time. Entries are public records on your PDS unless the tracker lives in a space.",
        categoryName: "Logging")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Workout", requestValueDialog: "Which workout?")
    public var tracker: WorkoutTrackerEntity

    @Parameter(title: "Distance")
    public var distance: Double?

    @Parameter(title: "Distance unit")
    public var distanceUnit: IntentUnit?

    @Parameter(title: "Moving time", description: "Like 52:10, 1:02:05 or 52 min.")
    public var moving: String?

    @Parameter(title: "Elevation gain")
    public var elevation: Double?

    @Parameter(title: "Elevation unit")
    public var elevationUnit: IntentUnit?

    @Parameter(title: "Date", description: "Defaults to today.", kind: .date)
    public var date: Date?

    @Dependency private var backend: TrackerBackend

    public init() {}

    public init(tracker: WorkoutTrackerEntity) { self.tracker = tracker }

    public static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$distance) \(\.$distanceUnit) in \(\.$moving) to \(\.$tracker)") {
            \.$elevation
            \.$elevationUnit
            \.$date
        }
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let row = try await backend.service.logWorkout(
            trackerID: tracker.id, distance: distance, distanceUnit: distanceUnit?.rawValue, moving: moving, elevation: elevation,
            elevationUnit: elevationUnit?.rawValue, day: date ?? .now)
        return .result(dialog: "Logged the \(row.noun) to \(row.trackerName): \(row.line).")
    }
}
#endif
