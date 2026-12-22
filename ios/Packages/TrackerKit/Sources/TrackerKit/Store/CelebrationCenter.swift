// The small celebration of a completion (docs/ios/port/02-store.md §1.17,
// §2.24, §3.8; `src/state/celebrationStore.js`): a goal met, a project
// finished, a streak's milestone. The watchers celebrate; the app says it
// with a haptic and a toast.
//
// A screen a toast mustn't cover (the check-in's cards) holds celebrations
// while it is up: one that arrives meanwhile waits for the last release, and
// only the newest is said. One taken back (an undo, a refused write) is
// dropped if it hasn't been said, else named in `retracted` so its toast
// comes down.

import Foundation
import Observation

@MainActor @Observable public final class CelebrationCenter {
    public struct Pending: Sendable, Equatable {
        public let id: Int
        /// The words and what they are about (`title`, `kind`, …).
        public let payload: [String: String]

        public init(id: Int, payload: [String: String]) {
            self.id = id
            self.payload = payload
        }
    }

    /// The celebration to say now.
    public private(set) var pending: Pending?
    /// Something is holding celebrations.
    public private(set) var held = false
    /// The last one taken back after it was said.
    public private(set) var retracted: Int?

    @ObservationIgnored private var lastId = 0
    @ObservationIgnored private var lastHold = 0
    /// The holds still out.
    @ObservationIgnored private var holds: Set<Int> = []
    /// What arrived during a hold: the newest replaces an earlier one.
    @ObservationIgnored private var deferred: Pending?

    public init() {}

    /// Says `payload` now, or once the last hold is released. Answers its id
    /// either way.
    @discardableResult
    public func celebrate(_ payload: [String: String]) -> Int {
        lastId += 1
        let next = Pending(id: lastId, payload: payload)
        if holds.isEmpty { pending = next } else { deferred = next }
        return next.id
    }

    /// `retractCelebration(id)`: nil does nothing.
    public func retract(_ id: Int?) {
        guard let id else { return }
        if deferred?.id == id {
            deferred = nil
        } else if pending?.id == id {
            pending = nil
        } else {
            retracted = id
        }
    }

    /// `clearCelebration`: it has been said. One still waiting on a hold stays.
    public func clear() {
        pending = nil
    }

    /// An account change (P9.1): nothing pending, waiting or retracted is said
    /// to the next account. The holds stay with the screens that took them.
    public func reset() {
        pending = nil
        deferred = nil
        retracted = nil
    }

    /// `holdCelebrations()`: until the returned release is called (twice is
    /// once). Holds nest; the last release says what waited, else what was
    /// pending before the hold.
    public func hold() -> @MainActor () -> Void {
        lastHold += 1
        let hold = lastHold
        holds.insert(hold)
        if !held { held = true }
        return { [weak self] in self?.release(hold) }
    }

    private func release(_ hold: Int) {
        guard holds.remove(hold) != nil, holds.isEmpty else { return }
        if let waiting = deferred {
            deferred = nil
            pending = waiting
        }
        held = false
    }
}
