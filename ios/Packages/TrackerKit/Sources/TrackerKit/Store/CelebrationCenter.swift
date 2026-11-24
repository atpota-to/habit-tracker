import Observation

// state/celebrationStore.js (02 §1.17, §2.24, §3.8): the completion
// celebration waiting to be said (a haptic and a toast, 11's
// `Celebration`). 11's `GoalWatcher` fires one when a goal is met, a
// project completes or a streak milestone lands, and takes it back when the
// completion is undone or the server refuses the write.
//
// A screen a toast must not cover holds celebrations while it is up (the
// check-in's cards): what arrives meanwhile is said when the last hold is
// released.

/// `{ pending, held, retracted }`.
@MainActor @Observable public final class CelebrationCenter {
    /// A celebration not yet said: the id `celebrate` gave it, and its
    /// payload (`title`, `kind`).
    public struct Pending: Sendable, Equatable {
        public let id: Int
        public let payload: [String: String]

        public init(id: Int, payload: [String: String]) {
            self.id = id
            self.payload = payload
        }
    }

    /// The celebration to say now, until it is cleared.
    public private(set) var pending: Pending?
    /// Something is holding celebrations.
    public private(set) var held = false
    /// The last id taken back after it was said: its toast comes down if it
    /// is the one showing. Never cleared.
    public private(set) var retracted: Int?

    @ObservationIgnored private var seq = 0
    @ObservationIgnored private var holds = 0
    /// What arrived during a hold: only the last one, said on release.
    @ObservationIgnored private var deferred: Pending?

    public init() {}

    /// `celebrate`: asks for a celebration and answers its id (ids count
    /// from 1). During a hold it waits for the release, in place of any
    /// that was already waiting.
    @discardableResult
    public func celebrate(_ payload: [String: String]) -> Int {
        seq += 1
        let next = Pending(id: seq, payload: payload)
        if holds > 0 {
            deferred = next
        } else {
            pending = next
        }
        return next.id
    }

    /// `retractCelebration`: takes a completion back. One still waiting,
    /// behind a hold or as `pending`, is dropped; any other id has been
    /// said already, and is put in `retracted`. A nil id does nothing.
    public func retract(_ id: Int?) {
        guard let id else { return }
        if deferred?.id == id {
            deferred = nil
        } else if pending?.id == id {
            pending = nil
        } else if retracted != id {
            retracted = id
        }
    }

    /// `clearCelebration`: the pending one has been said.
    public func clear() {
        if pending != nil { pending = nil }
    }

    /// `holdCelebrations`: holds celebrations until the answer is called.
    /// Calling it again does nothing. Holds nest: celebrations resume when
    /// the last is released, with the one that arrived last meanwhile, or
    /// else the one that was pending before.
    public func hold() -> @MainActor () -> Void {
        holds += 1
        if !held { held = true }
        let hold = Hold()
        return { [weak self] in
            guard !hold.released else { return }
            hold.released = true
            self?.release()
        }
    }

    private func release() {
        holds = max(0, holds - 1)
        guard holds == 0 else { return }
        if let waiting = deferred {
            deferred = nil
            pending = waiting
        }
        held = false
    }

    /// Whether one hold's release has been called.
    @MainActor private final class Hold {
        var released = false
    }
}
