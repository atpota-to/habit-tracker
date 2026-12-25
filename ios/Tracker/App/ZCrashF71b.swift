// Scratch (f71-b): never committed.
import Foundation
nonisolated(unsafe) private var fd: Int32 = -1
nonisolated func zCrashWatch() {
    let root = "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/f71-b"
    freopen(root + "/stderr.txt", "a", stderr)
    fd = open(root + "/crash.txt", O_WRONLY | O_CREAT | O_APPEND, 0o644)
    NSSetUncaughtExceptionHandler { e in
        let words = "\n=== \(e.name) \(e.reason ?? "")\n" + e.callStackSymbols.joined(separator: "\n")
        _ = words.withCString { write(fd, $0, strlen($0)) }
    }
    for s in [SIGTRAP, SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGFPE] {
        signal(s) { n in
            var frames = [UnsafeMutableRawPointer?](repeating: nil, count: 80)
            let count = backtrace(&frames, 80)
            _ = "\n=== signal\n".withCString { write(fd, $0, strlen($0)) }
            backtrace_symbols_fd(&frames, count, fd)
            signal(n, SIG_DFL); raise(n)
        }
    }
}
