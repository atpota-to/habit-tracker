// Opening the notifications, and saying how many are new
// (docs/ios/port/13-screens-social-you.md §18).

#if canImport(AppIntents) && os(iOS)
import AppIntents
import Foundation
import TrackerKit

public struct OpenNotificationsIntent: AppIntent {
    public static let title: LocalizedStringResource = "Open Notifications"
    public static let description = IntentDescription("Opens your notifications and says how many are new.", categoryName: "Friends")
    public static let supportedModes: IntentModes = .foreground(.immediate)
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Dependency private var backend: TrackerBackend
    @Dependency private var navigator: TrackerNavigator

    public init() {}

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        await navigator.open(Paths.notificationsPath)
        let words = Self.words(try await backend.service.newNotifications())
        return .result(dialog: "\(words)")
    }

    /// Not having heard yet is never "nothing new".
    static func words(_ count: Int?) -> String {
        switch count {
        case nil: "Here are your notifications."
        case 0?: "Nothing new."
        case let count?: "You have \(JSFormat.pluralize(count, "new notification"))."
        }
    }
}
#endif
