// The files a picker hands over, read whole into memory (docs/ios/port/
// 23-swiftui-xcode27.md §6.18). Nothing is copied to disk, and each file is let
// go of as soon as its bytes are in.

import Foundation
import TrackerKit

nonisolated enum PickedFiles {
    /// A larger one reads as damaged: a second-by-second track of four days is
    /// forty megabytes, and reading a file takes ten times its size in memory.
    static let maxBytes = 100 << 20

    /// Each file in the order picked, off the main actor. One that can't be
    /// read has no bytes. A cancelled task stops before the next file.
    @concurrent static func read(_ urls: [URL]) async -> [WorkoutFileBytes] {
        var files: [WorkoutFileBytes] = []
        for url in urls {
            if Task.isCancelled { break }
            // A file outside the app can be read only while its scope is held.
            let isScoped = url.startAccessingSecurityScopedResource()
            defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
            files.append(WorkoutFileBytes(name: url.lastPathComponent, bytes: await bytes(of: url)))
        }
        return files
    }

    /// Read through a coordinator: a file still in iCloud, or in another app's
    /// cloud, is fetched first, without a thread standing by for it.
    private static func bytes(of url: URL) async -> Data? {
        let read = Coordinated(url)
        return await withTaskCancellationHandler { await read.bytes() } onCancel: { read.cancel() }
    }

    /// One coordinated read. The coordinator may be cancelled from any thread,
    /// and its file is touched only where it says so.
    private final class Coordinated: @unchecked Sendable {
        private let coordinator = NSFileCoordinator()
        private let file: NSFileAccessIntent

        init(_ url: URL) { file = .readingIntent(with: url) }

        func bytes() async -> Data? {
            await withCheckedContinuation { answer in
                coordinator.coordinate(with: [file], queue: OperationQueue()) { [file] problem in
                    let size = try? file.url.resourceValues(forKeys: [.fileSizeKey]).fileSize
                    answer.resume(returning: problem == nil && size ?? 0 <= maxBytes ? try? Data(contentsOf: file.url) : nil)
                }
            }
        }

        func cancel() { coordinator.cancel() }
    }
}
