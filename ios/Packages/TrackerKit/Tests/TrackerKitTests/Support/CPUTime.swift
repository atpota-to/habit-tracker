import Foundation
import Testing
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// The calling thread's CPU clock, for the tests that bound how long a
/// piece of work takes (a guard that tells linear work from quadratic).
///
/// A wall clock also counts the time the thread waits for a core. The
/// package is built and tested on shared machines, several runs at once:
/// 2k's 1,095-day goal rate used 0.4 s of CPU and read 3.1 s on the wall
/// clock at a load of 30, so a wall-clock bound fails for reasons that are
/// not the code's. This reads POSIX `CLOCK_THREAD_CPUTIME_ID`, on Darwin and
/// Linux alike. Read it only around synchronous work: with no suspension
/// between two readings, both are of the same thread.
enum CPUTime {
    /// This thread's CPU time so far. The clock does not fail on Darwin or
    /// Linux; if it ever did, the test records an issue and the reading is
    /// zero.
    static func now() -> Duration {
        var t = timespec()
        guard clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t) == 0 else {
            Issue.record("This thread's CPU clock could not be read.")
            return .zero
        }
        return .seconds(t.tv_sec) + .nanoseconds(t.tv_nsec)
    }

    /// The CPU time this thread spent in `body`, which is synchronous and so
    /// stays on the thread that is measured.
    static func measure(_ body: () throws -> Void) rethrows -> Duration {
        let start = now()
        try body()
        return now() - start
    }
}
