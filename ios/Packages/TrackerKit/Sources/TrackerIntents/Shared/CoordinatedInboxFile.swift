// The intent inbox's file, shared by the app and its extensions
// (docs/ios/port/00-conventions.md §3.17, C-16). Each append and each drain
// holds the file from the other processes, so no request is lost between them.

#if canImport(AppIntents)
import Foundation
import TrackerKit

public struct CoordinatedInboxFile: InboxFile {
    private let url: URL

    /// `StoreFiles.intentInbox`.
    public init(url: URL) { self.url = url }

    public func append(_ line: Data) throws {
        try held { url in
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: url.path) { try Data().write(to: url) }
            let file = try FileHandle(forUpdating: url)
            defer { try? file.close() }
            // An append cut short left no line break: it is unreadable, and
            // mustn't take this one with it.
            let end = try file.seekToEnd()
            var bytes = Data()
            if end > 0 {
                try file.seek(toOffset: end - 1)
                if try file.read(upToCount: 1)?.first != Self.lineBreak { bytes.append(Self.lineBreak) }
            }
            try file.seekToEnd()
            try file.write(contentsOf: bytes + line + [Self.lineBreak])
        }
    }

    public func drainAll() throws -> [Data] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try held { url in
            let data = try Data(contentsOf: url)
            if !data.isEmpty { try Data().write(to: url) }
            return data.split(separator: Self.lineBreak).map { Data($0) }
        }
    }

    private static let lineBreak = UInt8(ascii: "\n")

    private func held<T>(_ work: (URL) throws -> T) throws -> T {
        var refused: NSError?
        var result: Result<T, any Error>?
        NSFileCoordinator().coordinate(writingItemAt: url, options: [], error: &refused) { url in
            result = Result { try work(url) }
        }
        if let refused { throw refused }
        guard let result else { throw CocoaError(.fileWriteUnknown) }
        return try result.get()
    }
}
#endif
