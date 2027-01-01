// What a pass couldn't send is tried again with nothing pressed
// (docs/ios/port/02-store.md §2.3, "Trying again"; `scripts/check-sync.mjs`,
// "a write the host couldn’t take goes by itself…" and the cases after it).
// The fake timers add nothing to a wait, so each ends on its time.

import Foundation
import Testing
@testable import TrackerKit

@MainActor struct RetryTests {
    private typealias V = StoreVectors

    private nonisolated static let down = StoreWorld.error(503, "down")
    private nonisolated static func limited(_ seconds: Int?) -> XRPCError {
        var error = StoreWorld.error(429, "Too many requests", code: "RateLimitExceeded")
        error.retryAfter = seconds
        return error
    }

    /// Lets the time pass, a second at a time, with all it starts.
    private func pass(_ seconds: Int, in world: StoreWorld) async {
        for _ in 0 ..< seconds {
            world.timers.advance(ms: 1000)
            for _ in 0 ..< 60 { await Task.yield() }
        }
        await world.settle()
    }

    /// A tracker the host turns away with `answer` until `services.answer()`,
    /// its first pass over.
    private func turnedAway(_ answer: XRPCError, sourceLocation: SourceLocation = #_sourceLocation) async -> StoreWorld {
        let world = StoreWorld()
        await world.signIn()
        world.services.forgetCalls()
        world.services.fail { $0.writes ? answer : nil }
        world.create(.number, "run")
        world.timers.advance(ms: 200)
        await world.settle()
        #expect(asked(world) == 1 && world.queued.count == 1, "turned away", sourceLocation: sourceLocation)
        return world
    }

    private func asked(_ world: StoreWorld) -> Int { world.services.writes.count }
    private func isOnHost(_ world: StoreWorld, _ rkey: String = "run") -> Bool {
        world.host.record(did: V.me, collection: TrackerCollection.number.nsid, rkey: rkey) != nil
    }

    @Test(arguments: [RetryTests.down, StoreWorld.error(nil, "lost"), RetryTests.limited(nil)])
    func lessAndLessOften(_ answer: XRPCError) async {
        let world = await turnedAway(answer)
        await pass(4, in: world)
        #expect(asked(world) == 2, "after three seconds")
        await pass(4, in: world)
        #expect(asked(world) == 2, "not as soon the next time")
        await pass(4, in: world)
        #expect(asked(world) == 3, "after six")
        await pass(3600, in: world)
        #expect((25 ... 40).contains(asked(world)), "every two minutes at most: \(asked(world))")
        #expect(world.messages.isEmpty)
        world.services.answer()
        await pass(121, in: world)
        #expect(isOnHost(world) && world.queued.isEmpty && world.sync.pending == 0)
        #expect(world.store.retryTimer == nil, "nothing left to try")
    }

    @Test func startsOverOnceOneLands() async {
        let world = await turnedAway(Self.down)
        await pass(600, in: world)
        world.services.answer()
        await world.flush()
        #expect(isOnHost(world) && world.store.retryTimer == nil)
        world.services.fail { $0.writes ? Self.down : nil }
        world.create(.number, "swim")
        world.timers.advance(ms: 200)
        await world.settle()
        let before = asked(world)
        await pass(4, in: world)
        #expect(asked(world) == before + 1)
    }

    /// As long as the host asked, an hour at most.
    @Test func aLimit() async {
        let world = await turnedAway(Self.limited(90))
        await pass(89, in: world)
        #expect(asked(world) == 1)
        world.services.answer()
        await pass(2, in: world)
        #expect(isOnHost(world))

        let long = await turnedAway(Self.limited(86400))
        await pass(3598, in: long)
        #expect(asked(long) == 1)
        await pass(3, in: long)
        #expect(asked(long) == 2)
    }

    /// Signing in again is what mends these.
    @Test func neverForASignInThatEnded() async {
        for answer in [StoreWorld.error(401, "Ended", code: "FRONTEND_SESSION_INVALID"), StoreWorld.error(401, "Ended", code: "OAUTH_SESSION_MISSING"),
                       XRPCError(status: 403, code: "SCOPE_MISSING", message: "Not allowed", base: true)] {
            let world = await turnedAway(answer)
            await pass(600, in: world)
            world.store.setOnScreen(false)
            world.store.setOnScreen(true)
            await world.settle()
            #expect(asked(world) == 1 && world.queued.count == 1, "\(answer.code ?? "")")
        }
    }

    @Test func outOfView() async {
        let world = await turnedAway(Self.down)
        world.store.setOnScreen(false)
        await pass(600, in: world)
        #expect(asked(world) == 1)
        world.services.answer()
        world.store.setOnScreen(true)
        await world.settle()
        #expect(isOnHost(world), "at once")
        // With nothing waiting, coming back asks nothing of the host.
        world.services.forgetCalls()
        world.store.setOnScreen(false)
        world.store.setOnScreen(true)
        await world.settle()
        #expect(world.services.calls.isEmpty)
    }

    @Test func offlineAndSignedOut() async {
        let world = await turnedAway(Self.down)
        world.network.isOnline = false
        world.sync.set(online: false)
        await pass(600, in: world)
        #expect(asked(world) == 1)
        world.services.answer()
        world.network.isOnline = true
        world.sync.set(online: true)
        world.store.connectivityChanged(online: true)
        await world.settle()
        #expect(isOnHost(world))

        let left = await turnedAway(Self.down)
        left.store.reset()
        await pass(600, in: left)
        #expect(asked(left) == 1)
    }

    /// Each try finds the disk full still, and says so once for one change.
    @Test func whatIsKeptNowhereIsSaidOnce() async {
        let world = StoreWorld()
        await world.signIn()
        world.device.log.failsWrites = true
        world.services.fail { $0.writes ? Self.down : nil }
        world.create(.number, "run")
        world.timers.advance(ms: 200)
        await world.settle()
        #expect(world.messages == ["Couldn’t queue an offline change."])
        world.dismissToasts()
        await pass(300, in: world)
        #expect(world.messages.isEmpty)
        world.create(.number, "swim")
        world.timers.advance(ms: 200)
        await world.settle()
        #expect(world.messages == ["Couldn’t queue an offline change."], "of another change")
    }
}
