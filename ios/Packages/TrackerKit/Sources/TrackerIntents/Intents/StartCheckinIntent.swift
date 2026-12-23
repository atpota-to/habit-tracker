// Opening a check-in (docs/ios/port/21-appintents-siri.md §7.6). The app moves
// to it in `.onAppIntentExecution`, which the system runs before this.

#if canImport(AppIntents) && os(iOS)
import AppIntents
import Foundation

public struct StartCheckinIntent: AppIntent, TargetContentProvidingIntent {
    public static let title: LocalizedStringResource = "Start Check-in"
    public static let description = IntentDescription("Opens a check-in and walks through its trackers one card at a time.", categoryName: "Check-ins")
    public static let supportedModes: IntentModes = .foreground(.immediate)
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Check-in", description: "Defaults to the one that’s due.")
    public var checkin: CheckinEntity?

    public init() {}

    public init(checkin: CheckinEntity?) { self.checkin = checkin }

    public static var parameterSummary: some ParameterSummary {
        Summary("Start \(\.$checkin)")
    }

    public func perform() async throws -> some IntentResult { .result() }
}
#endif
