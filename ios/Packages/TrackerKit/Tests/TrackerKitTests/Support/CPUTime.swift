import Foundation

/// The processor time this thread spent on `work`, in seconds.
///
/// A test of how a cost grows measures this and not the clock on the wall:
/// a machine busy with other builds makes the wall's time any length at all,
/// and leaves this one about the same. `work` must run on the calling
/// thread, so it is not `async`.
func cpuSeconds(_ work: () throws -> Void) rethrows -> Double {
    func now() -> Double {
        var t = timespec()
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t)
        return Double(t.tv_sec) + Double(t.tv_nsec) / 1e9
    }
    let start = now()
    try work()
    return now() - start
}
