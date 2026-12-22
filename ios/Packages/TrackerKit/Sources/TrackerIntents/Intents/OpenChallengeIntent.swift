// Opening a challenge (docs/ios/port/13-screens-social-you.md §18).

#if canImport(AppIntents) && os(iOS)
import AppIntents
import Foundation

public struct OpenChallengeIntent: OpenIntent, TargetContentProvidingIntent {
    public static let title: LocalizedStringResource = "Open Challenge"
    public static let description = IntentDescription("Opens one of your challenges.", categoryName: "Friends")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Challenge", requestValueDialog: "Which challenge?")
    public var target: ChallengeEntity

    public init() {}

    public func perform() async throws -> some IntentResult { .result() }
}
#endif
