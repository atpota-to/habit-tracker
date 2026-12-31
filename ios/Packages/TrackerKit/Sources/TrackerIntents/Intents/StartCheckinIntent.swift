// Opening a check-in (docs/ios/port/21-appintents-siri.md §7.6).

#if canImport(AppIntents) && os(iOS)
import AppIntents
import Foundation
import TrackerKit

public struct StartCheckinIntent: AppIntent {
    public static let title: LocalizedStringResource = "Start Check-in"
    public static let description = IntentDescription("Opens a check-in and walks through its trackers one card at a time.", categoryName: "Check-ins")
    public static let supportedModes: IntentModes = .foreground(.immediate)
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Check-in", description: "Defaults to the one that’s due.")
    public var checkin: CheckinEntity?

    @Dependency private var backend: TrackerBackend
    @Dependency private var navigator: TrackerNavigator

    public init() {}

    public init(checkin: CheckinEntity?) { self.checkin = checkin }

    public static var parameterSummary: some ParameterSummary {
        Summary("Start \(\.$checkin)")
    }

    public func perform() async throws -> some IntentResult {
        var id = checkin?.id
        if id == nil { id = try? await backend.service.nextCheckin(now: .now)?.id }
        // With none to do it is where they are set up.
        await navigator.open(id.map(Paths.checkinPath) ?? Paths.checkinsPath)
        return .result()
    }
}
#endif
