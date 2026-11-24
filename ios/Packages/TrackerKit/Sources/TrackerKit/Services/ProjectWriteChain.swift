// trackerService.js's `_projectWriteChain` (03 §3.8, 00 C-29, §6.2): the
// one queue every direct-to-PDS project write waits in, so two quick edits
// of a project's steps cannot each read the record before the other has
// written it. One chain for all projects, as the JS has one for the page.
//
// An actor on its own does not serialize this: it is re-entrant at every
// `await`, so two runs that each read and then write interleave (a-read,
// b-read, b-write, a-write; 03 §3.8 has the run that showed it). Each run is
// a task that first waits for the one before it, and `tail` is always the
// newest such task. Swapping `tail` happens inside the actor with no
// `await` between reading it and setting it, so the order runs join in is
// the order they run in.
//
// A run that fails rejects only its own caller. The chain goes on: the
// task the next run waits for is one that cannot fail (the JS
// `run.then(() => {}, () => {})`).
//
// The store's own project writes go through the outbox (02 `putProject`),
// not through here; this is `TrackerService.mutateProject`'s path.

actor ProjectWriteChain {
    /// The module's one chain (the JS module global).
    static let shared = ProjectWriteChain()

    /// The newest run's settled-or-not marker: the next run waits for it.
    private var tail: Task<Void, Never>?
    /// Told each time a run has joined the chain, before it waits: how a
    /// test knows a run is queued behind one it holds, with no clock.
    private let joined: (@Sendable () -> Void)?

    init(joined: (@Sendable () -> Void)? = nil) {
        self.joined = joined
    }

    /// Runs `op` once every run that joined before it has settled, and
    /// answers what it answered or throws what it threw. What a run before
    /// it did, success or failure, is not looked at.
    func run<T: Sendable>(_ op: @escaping @Sendable () async throws -> T) async throws -> T {
        let previous = tail
        let task = Task { () async throws -> T in
            await previous?.value
            return try await op()
        }
        tail = Task { _ = try? await task.value }
        joined?()
        return try await task.value
    }
}
