// "How am I doing today" (docs/ios/port/21-appintents-siri.md §7.7): said, and
// shown with what is left to tap.

#if canImport(AppIntents)
import AppIntents
import Foundation
import TrackerKit

public struct GetTodayProgressIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Today’s Progress"
    public static let description = IntentDescription("Says how many of today’s trackers are done and what’s left.", categoryName: "Progress")

    @Dependency private var backend: TrackerBackend

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<DayProgressEntity> & ProvidesDialog & ShowsSnippetIntent {
        let progress = try await backend.service.todayProgress(now: .now)
        // Fewer are said than can be read.
        let words = Self.words(progress, naming: systemContext.isVoiceOnly ? 3 : 5)
        return .result(value: DayProgressEntity(progress), dialog: IntentDialog(full: "\(words.full)", supporting: "\(words.short)"),
                       snippetIntent: TodaySnippetIntent())
    }

    static func words(_ progress: DayProgressSnapshot, naming limit: Int) -> (full: String, short: String) {
        if progress.total == 0 { return ("There are no trackers for today.", "No trackers for today") }
        let short = "\(progress.done) of \(progress.total) done"
        if progress.remaining.isEmpty { return ("All \(progress.total) done.", short) }
        let names = progress.remaining.map(\.name)
        let left = names.count > limit
            ? names.prefix(limit).joined(separator: ", ") + " and \(names.count - limit) more"
            : names.count > 1 ? names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1] : names[0]
        return ("\(short). Left: \(left).", short)
    }
}
#endif
