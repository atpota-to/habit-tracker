// Logging from pure code (docs/ios/port/00-conventions.md §3.11, C-72).
// TrackerKit never imports `os`: a type that logs (04's `missingLinkCtx`, the
// outbox drain, the Health device store, the intent inbox) takes a `LogSink`
// passed in explicitly, never a global. The app passes one backed by
// `Logger(subsystem: "to.atpota.tracker", category: …)`; tests pass `.silent`
// or one that records.

import Foundation

public enum LogLevel: String, Sendable { case debug, info, warning, error }

public struct LogSink: Sendable {
    private let write: @Sendable (LogLevel, String) -> Void

    public init(_ write: @escaping @Sendable (LogLevel, String) -> Void) {
        self.write = write
    }

    /// Drops every message.
    public static let silent = LogSink { _, _ in }

    public func callAsFunction(_ l: LogLevel, _ m: String) {
        write(l, m)
    }
}
