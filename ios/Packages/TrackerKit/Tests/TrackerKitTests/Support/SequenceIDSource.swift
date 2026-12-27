// Record keys and op ids that count up, the same on every run
// (docs/ios/port/00-conventions.md §3.8, §4.6). A helper, not a suite.

import Foundation
import Synchronization
@testable import TrackerKit

/// `tid()` is a real TID a microsecond after the last, from `start`;
/// `opId()` is `op-1`, `op-2`, ….
final class SequenceIDSource: IDSource {
    private struct Counts { var tids = 0; var ops = 0 }

    private let start: Int
    private let opPrefix: String
    private let counts = Mutex(Counts())

    /// 2026-10-18T19:20:00Z, the fixtures' evening, unless told otherwise. A
    /// second launch needs op ids of its own: the first's may still be queued.
    init(startMicros: Int = 1_792_351_200_000_000, opPrefix: String = "op-") {
        start = startMicros
        self.opPrefix = opPrefix
    }

    func tid() -> String {
        let n = counts.withLock { c in
            c.tids += 1
            return c.tids
        }
        return TID.encode(micros: UInt64(start + n), clockId: 0)
    }

    func opId() -> String {
        counts.withLock { c in
            c.ops += 1
            return "\(opPrefix)\(c.ops)"
        }
    }
}
