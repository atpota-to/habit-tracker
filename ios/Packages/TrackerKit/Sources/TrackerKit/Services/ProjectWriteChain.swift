// The one queue every direct project write waits in (docs/ios/port/
// 03-services.md §3.8; `trackerService.js`' `_projectWriteChain`).

import Foundation

/// Runs one write at a time, in the order asked. An actor alone doesn't: it
/// takes the next call at every `await`, so two read-change-writes would
/// interleave and lose one. A run that fails doesn't stop the next.
actor ProjectWriteChain {
    static let shared = ProjectWriteChain()

    private var tail: Task<Void, Never>?

    func run<T: Sendable>(_ write: @escaping @Sendable () async throws -> T) async throws -> T {
        let before = tail
        let task = Task { () async throws -> T in
            await before?.value
            return try await write()
        }
        tail = Task { _ = try? await task.value }
        return try await task.value
    }
}
