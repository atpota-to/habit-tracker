// What is shown with today's progress (docs/ios/port/21-appintents-siri.md
// §7.7). The system runs it again after each of its buttons, so it reads
// afresh and changes nothing itself.

#if canImport(AppIntents)
import AppIntents
import SwiftUI
import TrackerKit

public struct TodaySnippetIntent: SnippetIntent {
    public static let title: LocalizedStringResource = "Today"
    public static let isDiscoverable = false

    @Dependency private var backend: TrackerBackend

    public init() {}

    public func perform() async throws -> some IntentResult & ShowsSnippetView {
        let progress = try await backend.service.todayProgress(now: .now)
        return .result(view: TodaySnippetView(progress: progress))
    }
}
#endif
