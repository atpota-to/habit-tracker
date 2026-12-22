// Writes the host turned down for good, and the toast that says so
// (docs/ios/port/02-store.md vectors §5.23, but for the drain and the reload
// round them, which are the store's).

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct RefusedWritesTests {
    typealias V = StoreVectors

    /// A store's refusals and the toasts it shows.
    @MainActor private final class Session {
        var refused = RefusedWrites()
        let toasts = ToastCenter(timers: ManualStoreTimers())

        var showing: [String] { toasts.toasts.filter { !$0.leaving }.map(\.message) }

        /// A pass that dropped these.
        func pass(_ ops: OutboxOp...) {
            refused.say(ops.map { refused.note($0) }, in: toasts)
        }

        func claim(_ uri: String) -> Bool { refused.claim(uri, in: toasts) }
    }

    private let it = Session()
    static let one = "A change couldn’t be saved and was reverted."
    static func many(_ n: Int) -> String { "\(n) changes couldn’t be saved and were reverted." }

    private func tracker(_ rkey: String, _ kind: String = "number") -> OutboxOp { V.op(rkey, kind, rkey) }
    private func uri(_ rkey: String, _ kind: String = "number") -> String { V.uri(kind, rkey) }

    /// Steps 1 to 8, 11 and 12.
    @Test func aSession() {
        it.pass(tracker("t1"))
        #expect(it.refused.uris == [uri("t1")] && it.refused.wasRefused(uri("t1")) && !it.refused.wasRefused(nil))
        #expect(it.showing == [Self.one] && it.toasts.toasts.first?.kind == .error)

        #expect(it.claim(uri("t1")) && it.showing.isEmpty, "it counted only that one")
        #expect(it.claim(uri("t1")) && it.showing.isEmpty)
        #expect(!it.claim(uri("nope")))

        it.pass(tracker("t2"), V.op("f", "folder", "mornings"))
        #expect(it.showing == [Self.many(2)] && !it.refused.wasRefused(uri("mornings", "folder")))

        it.pass(tracker("t3", "list"))
        #expect(it.showing == [Self.many(3)], "one takes the last one's place")
        #expect(it.refused.uris == [uri("t1"), uri("t2"), uri("t3", "list")])

        #expect(it.claim(uri("t2")) && it.showing == [Self.many(2)])
        #expect(it.claim(uri("t3", "list")) && it.showing == [Self.one], "the folder")

        it.toasts.clear()
        it.pass(tracker("t4"))
        #expect(it.showing == [Self.one])
        it.toasts.clear()
        #expect(it.claim(uri("t4")) && it.showing.isEmpty, "closed already")

        it.refused.clear(tracker("t4"))
        #expect(!it.refused.wasRefused(uri("t4")))
        #expect(it.refused.uris == [uri("t1"), uri("t2"), uri("t3", "list")])

        it.pass(tracker("t5"))
        #expect(it.refused.wasRefused(uri("t5")))
        it.refused.forget(uri("t5"))
        #expect(!it.refused.wasRefused(uri("t5")) && !it.refused.uris.contains(uri("t5")))

        it.refused = RefusedWrites()
        #expect(it.refused.uris.isEmpty)
    }

    /// Step 10: deleted while its put was in flight.
    @Test func deletedMeanwhile() {
        it.refused.forget(uri("gone"))
        it.pass(tracker("gone"))
        #expect(!it.refused.wasRefused(uri("gone")) && it.refused.uris.isEmpty)
        #expect(it.showing == [Self.one], "counted, and nobody can claim it")
        #expect(!it.claim(uri("gone")) && it.showing == [Self.one])
    }

    /// check-shell: a page claims it before the next op of the pass is refused.
    @Test func claimedMidPass() {
        let tracker = it.refused.note(tracker("t"))
        #expect(tracker == uri("t") && it.claim(uri("t")))
        let folder = it.refused.note(V.op("f", "folder", "f"))
        #expect(folder == nil)
        it.refused.say([tracker, folder], in: it.toasts)
        #expect(it.showing == [Self.one])

        let alone = Session()
        let claimed = alone.refused.note(self.tracker("t"))
        _ = alone.claim(uri("t"))
        alone.refused.say([claimed], in: alone.toasts)
        alone.refused.say([], in: alone.toasts)
        #expect(alone.showing.isEmpty)
    }

    /// Refused again after a page said so: it is said again.
    @Test func refusedAgain() {
        it.pass(tracker("t"))
        _ = it.claim(uri("t"))
        it.pass(tracker("t"))
        #expect(it.refused.uris == [uri("t")] && it.showing == [Self.one])
    }

    @Test func whatIsATracker() {
        let notes = [it.refused.note(V.delete("a", "number", "a")), it.refused.note(V.op("b", "entry", "b")),
                     it.refused.note(V.op("c", "project", "c", space: V.personal))]
        #expect(notes == [nil, nil, V.uri(in: V.personal, "project", "c")])
        #expect(RefusedWrites.droppedWords(1) == Self.one && RefusedWrites.droppedWords(12) == Self.many(12))
    }
}
