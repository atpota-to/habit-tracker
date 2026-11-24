import Foundation
import Synchronization
import Testing
import TrackerKit

/// `LogSink` (00 §3.11): where a TrackerKit type that logs writes its
/// lines, since the package has no `os`.
@Suite struct LogSinkTests {
    private final class Lines: Sendable {
        private let held = Mutex<[String]>([])

        func add(_ line: String) {
            held.withLock { $0.append(line) }
        }

        var all: [String] {
            held.withLock { $0 }
        }
    }

    @Test func aLineGoesToTheSinkWithItsLevel() {
        let lines = Lines()
        let log = LogSink { level, message in lines.add("\(level.rawValue): \(message)") }
        #expect(lines.all.isEmpty)                                              // making one writes nothing
        log(.warning, "A linked step names a tracker that is not loaded.")
        log(.debug, "")
        log(.error, "The outbox log could not be read.")
        log(.info, "Drained 3 ops.")
        #expect(lines.all == [
            "warning: A linked step names a tracker that is not loaded.", "debug: ", "error: The outbox log could not be read.", "info: Drained 3 ops.",
        ])
        // A copy writes to the same place: a type keeps the one it was handed.
        let kept = log
        kept(.info, "again")
        #expect(lines.all.count == 5)
    }

    /// `os.Logger`'s four levels, by name.
    @Test func theLevelsAreNamedAsTheLoggerNamesThem() {
        #expect([LogLevel.debug, .info, .warning, .error].map(\.rawValue) == ["debug", "info", "warning", "error"])
        #expect(LogLevel(rawValue: "fault") == nil)
    }

    @Test func theSilentSinkWritesNowhere() {
        LogSink.silent(.error, "No one hears this.")
        let log: LogSink = .silent
        log(.debug, "Or this.")
    }

    /// A sink is handed to a store on the main actor and to a service off
    /// it: it can be called from any task.
    @Test func aSinkIsCalledFromAnyTask() async {
        let lines = Lines()
        let log = LogSink { _, message in lines.add(message) }
        await withTaskGroup(of: Void.self) { group in
            for n in 0..<100 { group.addTask { log(.info, "\(n)") } }
        }
        #expect(lines.all.count == 100 && Set(lines.all) == Set((0..<100).map(String.init)))
    }
}
