// "What's my rank in Autumn kilometres" (docs/ios/port/13-screens-social-you.md
// §18): where you stand, never who else is in it.

#if canImport(AppIntents)
import AppIntents
import Foundation
import TrackerKit

public struct ChallengeStandingIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Challenge Standing"
    public static let description = IntentDescription("Says where you stand in a challenge.", categoryName: "Progress")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Challenge", requestValueDialog: "Which challenge?")
    public var challenge: ChallengeEntity

    @Dependency private var backend: TrackerBackend

    public init() {}

    public static var parameterSummary: some ParameterSummary {
        Summary("Get the standing in \(\.$challenge)")
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<Int?> & ProvidesDialog {
        guard let standing = try await backend.service.challengeStanding(id: challenge.id, now: .now) else { throw IntentFailure.gone }
        return .result(value: standing.rank, dialog: "\(standing.spoken)")
    }
}
#endif
