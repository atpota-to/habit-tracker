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

    /// `once()`: a message said before is dropped, whatever its level, by this
    /// sink and each copy of it; another `once()` starts afresh.
    @Test func onceSaysEachMessageOnce() {
        let lines = Mutex<[String]>([])
        let all = LogSink { _, message in lines.withLock { $0.append(message) } }
        let once = all.once(), copy = once
        for message in ["a", "b", "a"] { once(.warning, message) }
        copy(.error, "b")
        copy(.error, "c")
        #expect(lines.withLock { $0 } == ["a", "b", "c"])
        all.once()(.warning, "a")
        #expect(lines.withLock { $0 } == ["a", "b", "c", "a"])
    }
}
