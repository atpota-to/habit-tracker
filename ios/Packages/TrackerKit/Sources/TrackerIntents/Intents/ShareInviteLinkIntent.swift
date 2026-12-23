// A link to pass on, as a value a shortcut can send
// (docs/ios/port/13-screens-social-you.md §18): to a challenge, or your own
// invite to the app.

#if canImport(AppIntents)
import AppIntents
import Foundation
import TrackerKit

public struct ShareInviteLinkIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Invite Link"
    public static let description = IntentDescription("Gives your invite link, or a challenge’s link to join by.", categoryName: "Friends")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Challenge", description: "Leave it out for your own invite.")
    public var challenge: ChallengeEntity?

    @Dependency private var backend: TrackerBackend

    public init() {}

    public static var parameterSummary: some ParameterSummary {
        Summary("Get the invite link") { \.$challenge }
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<URL> {
        guard let link = try await backend.service.inviteLink(challengeID: challenge?.id) else { throw IntentFailure.noInvite }
        return .result(value: link)
    }
}
#endif
