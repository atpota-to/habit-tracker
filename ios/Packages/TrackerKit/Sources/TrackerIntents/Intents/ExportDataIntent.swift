// Your data as a file (docs/ios/port/21-appintents-siri.md §13). It can wait on
// the private values, so it runs longer than an intent otherwise may, and can
// be stopped.

#if canImport(AppIntents)
import AppIntents
import Foundation
import TrackerKit
import UniformTypeIdentifiers

public struct ExportDataIntent: LongRunningIntent, CancellableIntent {
    public static let title: LocalizedStringResource = "Export My Data"
    public static let description = IntentDescription("Makes one file of everything in your account.", categoryName: "Your data")
    public static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Dependency private var backend: TrackerBackend

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> & ProvidesDialog {
        let service = backend.service, progress = self.progress
        let export = try await performBackgroundTask {
            // Nothing says how far the private values are read, and an intent
            // that reports nothing is taken for stuck.
            progress.totalUnitCount = 100
            let moving = Task {
                while !Task.isCancelled, progress.completedUnitCount < 90 {
                    try? await Task.sleep(for: .seconds(1))
                    progress.completedUnitCount += 1
                }
            }
            defer { moving.cancel() }
            let export = try await service.exportAll(now: .now)
            try Task.checkCancellation()
            return export
        } onCancel: { _ in }
        progress.completedUnitCount = 100
        let words = export.note ?? "Here’s your data."
        return .result(value: IntentFile(data: export.file.data, filename: export.file.name, type: .json), dialog: "\(words)")
    }
}
#endif
