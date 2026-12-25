// The categories of the time tracker picked beside it
// (docs/ios/port/21-appintents-siri.md §7.4).

#if canImport(AppIntents) && os(iOS)
import AppIntents

public struct TimeCategoryOptions: DynamicOptionsProvider {
    @IntentParameterDependency<StartTimerIntent>(\.$tracker) var intent

    public init() {}

    public func results() async throws -> [String] { intent?.tracker?.categories ?? [] }
}
#endif
