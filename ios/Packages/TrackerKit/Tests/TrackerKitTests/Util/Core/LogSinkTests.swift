// LogSink (docs/ios/port/00-conventions.md §3.11, C-72): the one way pure code
// logs, passed in explicitly.

import Synchronization
import Testing
@testable import TrackerKit

@Suite struct LogSinkTests {
    @Test func passesEachMessageOnInOrder() {
        let lines = Mutex<[String]>([])
        let log = LogSink { level, message in lines.withLock { $0.append("\(level.rawValue): \(message)") } }
        log(.debug, "one")
        log(.error, "two")
        #expect(lines.withLock { $0 } == ["debug: one", "error: two"])
    }

    @Test func silentDropsEverythingAndLevelsKeepTheirNames() {
        LogSink.silent(.warning, "nothing hears this")
        let levels: [LogLevel] = [.debug, .info, .warning, .error]
        #expect(levels.map(\.rawValue) == ["debug", "info", "warning", "error"])
    }
}
