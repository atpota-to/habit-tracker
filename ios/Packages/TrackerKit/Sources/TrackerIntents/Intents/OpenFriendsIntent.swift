// Opening Friends (docs/ios/port/13-screens-social-you.md §18).

#if canImport(AppIntents) && os(iOS)
import AppIntents
import Foundation
import TrackerKit

public struct OpenFriendsIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open Friends"
    public static let description = IntentDescription("Opens what your friends have logged.", categoryName: "Friends")
    public static let supportedModes: IntentModes = .foreground(.immediate)
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Dependency private var navigator: TrackerNavigator

    public init() {}

    public func perform() async throws -> some IntentResult {
        await navigator.open(Paths.friendsPath)
        return .result()
    }
}
#endif
