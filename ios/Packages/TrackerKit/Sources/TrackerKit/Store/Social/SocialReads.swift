// The two things every social model does with what it reads (docs/ios/port/
// 13-screens-social-you.md §1.3): keep only the last answer asked for, and
// only for the account that asked; and work a figure out once for the state it
// comes from.

import Foundation

/// One read of a screen's, over and over: the last one asked is the one that
/// counts. An answer that comes back to a newer read, a stopped screen or
/// another account changes nothing.
@MainActor final class LatestRead {
    private var last = 0
    /// The one asked and not yet answered.
    private var out: Int?

    var isOut: Bool { out != nil }

    /// - Parameter proof: whether the answer has something in it, which proves
    ///   the AppView is up whoever is still waiting for it.
    /// - Returns: done once this read has come back.
    @discardableResult func run<Answer: Sendable>(_ cx: SocialContext, proof: @escaping @MainActor (Answer) -> Bool = { _ in false },
                               _ read: @escaping @MainActor () async -> Answer,
                               land: @escaping @MainActor (Answer) -> Void) -> Task<Void, Never> {
        last += 1
        let id = last
        let ticket = cx.ticket
        out = id
        return Task {
            let answer = await read()
            if id == last { out = nil }
            guard cx.holds(ticket) else { return }
            if proof(answer) { cx.appView.markLive() }
            if id == last { land(answer) }
        }
    }

    /// Nobody waits for what is out any more.
    func drop() {
        last += 1
        out = nil
    }
}

/// A figure worked out from state, kept until the state it was worked out from
/// changes (`useMemo`).
@MainActor final class Memo<Key: Equatable, Value> {
    private var held: (key: Key, value: Value)?

    func value(for key: Key, _ make: () -> Value) -> Value {
        if let held, held.key == key { return held.value }
        let value = make()
        held = (key, value)
        return value
    }
}
