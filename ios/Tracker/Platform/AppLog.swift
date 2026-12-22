// Where TrackerKit's `LogSink`s write in the app (docs/ios/port/00-conventions.md
// §3.11): the system log, under the app's subsystem. Messages are written
// private, since one can name a record.

import OSLog
import TrackerKit

extension LogSink {
    nonisolated static func system(_ category: String) -> LogSink {
        let logger = Logger(subsystem: "to.atpota.tracker", category: category)
        return LogSink { level, message in
            switch level {
            case .debug: logger.debug("\(message)")
            case .info: logger.info("\(message)")
            case .warning: logger.warning("\(message)")
            case .error: logger.error("\(message)")
            }
        }
    }
}
