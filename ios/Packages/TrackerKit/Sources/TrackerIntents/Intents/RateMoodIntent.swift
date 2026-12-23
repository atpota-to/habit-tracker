// "Log a good mood" (docs/ios/port/21-appintents-siri.md §7.3): five words
// spread over the tracker's own scale.

#if canImport(AppIntents)
import AppIntents
import Foundation
import TrackerKit

public struct RateMoodIntent: AppIntent {
    public static let title: LocalizedStringResource = "Rate Mood"
    public static let description = IntentDescription("Logs how you feel on your mood tracker’s scale.", categoryName: "Logging")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Mood", requestValueDialog: "How are you feeling?")
    public var level: MoodLevel

    @Parameter(title: "Tracker", description: "Defaults to your mood tracker.")
    public var tracker: NumberTrackerEntity?

    @Dependency private var backend: TrackerBackend

    public init() {}

    public static var parameterSummary: some ParameterSummary {
        Summary("Rate mood \(\.$level)") { \.$tracker }
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<Int> & ProvidesDialog {
        let service = backend.service, target: NumberTrackerEntity
        if let tracker {
            target = tracker
        } else {
            guard await service.accountDID() != nil else { throw IntentFailure.signedOut }
            guard let mood = try await service.trackers().first(where: \.isMood) else { throw IntentFailure.noMoodTracker }
            target = NumberTrackerEntity(snapshot: mood)
        }
        // "Good" is no number of glasses.
        guard target.inputMethod == InputMethod.rating.rawValue else {
            throw IntentFailure.refused(.wrongKind(name: target.name, expected: "rating"))
        }
        let range = target.ratingRange ?? 1 ... 5
        let rating = level.rating(in: range)
        _ = try await service.logNumber(trackerID: target.id, value: Double(rating), unit: nil, day: .now)
        return .result(value: rating, dialog: "Mood \(rating) of \(range.upperBound).")
    }
}
#endif
