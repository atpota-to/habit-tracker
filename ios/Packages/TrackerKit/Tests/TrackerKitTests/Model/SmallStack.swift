import Foundation

/// Runs `body` on a thread of its own with a stack of `kilobytes`, waits for
/// it, and gives back what it returned or threw. Not a suite.
///
/// A thread on Linux has 8 MB of stack, and so has the one a test runs on
/// there. Every thread of an iPhone but the main one has 512 KB (the main
/// one 1 MB), and the app decodes what it loads on those. So a recursion
/// that Linux never notices can end the app, and a test of one runs it here.
///
/// A stack that runs out cannot be caught: it ends the whole test process.
/// No expectation is recorded from inside `body` (the thread is no part of
/// the test's task); return what is to be checked.
func onThread<T: Sendable>(stackKilobytes kilobytes: Int, _ body: @escaping @Sendable () throws -> T) throws -> T {
    let outcome = ThreadOutcome<T>()
    let thread = Thread {
        let result = Result { try body() }
        outcome.finished.lock()
        outcome.result = result
        outcome.finished.signal()
        outcome.finished.unlock()
    }
    thread.stackSize = kilobytes * 1024
    thread.start()

    outcome.finished.lock()
    defer { outcome.finished.unlock() }
    while true {
        if let result = outcome.result { return try result.get() }
        outcome.finished.wait()
    }
}

/// The stack of every thread of an iPhone but the main one, in KB.
let iPhoneThreadStackKilobytes = 512

/// `result` is read and written only with `finished` locked.
private final class ThreadOutcome<T>: @unchecked Sendable {
    let finished = NSCondition()
    var result: Result<T, any Error>?
}
