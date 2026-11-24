import Synchronization
import Testing
@testable import TrackerKit

/// An `IDSource` whose record keys are the ones a test hands it, in order,
/// and whose op ids are counted (`op-1`, `op-2`, …): a writer's TIDs and an
/// outbox op's id are then known before the call is made (00 §4.6).
///
/// A TID drawn after the list has run out is recorded as an `Issue` (the
/// code drew a key the test did not expect) and answered with a stand-in,
/// so the test goes on to say what else it saw.
final class SequenceIDSource: IDSource {
    private let left: Mutex<(tids: [String], ops: Int)>

    init(_ tids: [String]) {
        left = Mutex((tids, 0))
    }

    func tid() -> String {
        let next = left.withLock { held -> String? in held.tids.isEmpty ? nil : held.tids.removeFirst() }
        guard let next else {
            Issue.record("a TID was drawn that the test did not hand out")
            return "3ktidmissing2"
        }
        return next
    }

    func opId() -> String {
        left.withLock { held in
            held.ops += 1
            return "op-\(held.ops)"
        }
    }
}
