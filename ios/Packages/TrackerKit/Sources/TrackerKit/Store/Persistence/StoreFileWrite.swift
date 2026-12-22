// How the store's files are written (docs/ios/port/02-store.md §3.6; 00 I-57):
// the snapshots and the outbox hold what is in a private space in clear, so
// both say outright that they can be read once the phone has been unlocked
// since it started, and not before. That is the system's own default; a drain
// in the background still reads the outbox with the phone locked.

import Foundation

extension StoreFiles {
    /// Replaces the file at `url` in one step, so a crash leaves the old one or
    /// the new one, and makes its folder if it isn't there yet.
    static func replace(_ url: URL, with data: Data) throws {
        var options: Data.WritingOptions = .atomic
        #if canImport(Darwin)
        options.insert(.completeFileProtectionUntilFirstUserAuthentication)
        #endif
        do {
            try data.write(to: url, options: options)
        } catch {
            let folder = url.deletingLastPathComponent()
            guard !FileManager.default.fileExists(atPath: folder.path) else { throw error }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: url, options: options)
        }
    }
}
