// The intent inbox's file, shared by the app and its extensions
// (docs/ios/port/00-conventions.md §3.17, C-16). Each append and each taking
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

    public func take(where isTaken: (Data) -> Bool) throws -> [Data] {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try held { url in
            clearHalfWritten(beside: url)
            let lines = try Data(contentsOf: url).split(separator: Self.lineBreak).map { Data($0) }
            var taken: [Data] = [], left = Data()
            for line in lines {
                if isTaken(line) { taken.append(line) } else { left += line + [Self.lineBreak] }
            }
            guard !taken.isEmpty else { return [] }
            if left.isEmpty {
                // Cut short in place, which a full disk doesn't stop.
                try left.write(to: url)
            } else {
                try left.write(to: url, options: .atomic)
            }
            return taken
        }
    }

    /// What another file beside it is: a taking stopped before the lines left
    /// were in place. Nobody is writing one while this one is held.
    private func clearHalfWritten(beside url: URL) {
        let manager = FileManager.default
        for other in (try? manager.contentsOfDirectory(at: url.deletingLastPathComponent(), includingPropertiesForKeys: nil)) ?? []
        where other.lastPathComponent.hasPrefix(url.lastPathComponent + ".") {
            try? manager.removeItem(at: other)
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
