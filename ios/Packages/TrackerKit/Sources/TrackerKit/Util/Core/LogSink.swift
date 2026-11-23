// Logging without `os` (00 §3.11, C-72).
//
// TrackerKit never imports `os`, which Linux does not have. A type that
// logs (04's `project.missingLinkCtx`, the store's drain, the Health and
// inbox stores) takes a `LogSink`; the app passes one backed by
// `Logger(subsystem: "to.atpota.tracker", category: …)`.

/// How much a line matters, in `os.Logger`'s words.
public enum LogLevel: String, Sendable {
    case debug, info, warning, error
}

/// Somewhere to write a line: `log(.warning, "…")`.
public struct LogSink: Sendable {
    private let write: @Sendable (LogLevel, String) -> Void

    public init(_ write: @escaping @Sendable (LogLevel, String) -> Void) {
        self.write = write
    }

    /// Writes nowhere: tests, previews, and any caller with nothing to say.
    public static let silent = LogSink { _, _ in }

    public func callAsFunction(_ l: LogLevel, _ m: String) {
        write(l, m)
    }
}
