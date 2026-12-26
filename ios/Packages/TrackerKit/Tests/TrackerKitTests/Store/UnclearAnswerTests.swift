// A write answered by something in front of its host (docs/ios/port/
// 02-store.md §2.4, `isUnclear`; `check-sync.mjs` "a write answered by a bare
// 404 waits…"): nobody refused it, so it is kept, and it holds nothing else up.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct UnclearAnswerTests {
    typealias V = StoreVectors

    /// The backend's SDK gives a bare 404 this name itself.
    nonisolated static let bare = StoreWorld.error(404, "XRPC Not Supported", code: "XRPCNotSupported")

    private func onHost(_ world: StoreWorld, _ rkey: String) -> Bool {
        world.host.record(did: V.me, collection: TrackerCollection.number.nsid, rkey: rkey) != nil
    }

    @Test(arguments: [
        bare,
        StoreWorld.error(404, "Proxy call failed (404)"),
        StoreWorld.error(404, "Route POST:/xrpc/x not found", code: "Not Found"),
        StoreWorld.error(403, "no clear answer", code: "HOST_UNCLEAR"),
        StoreWorld.error(400, "no clear answer", code: "HOST_UNCLEAR"),
        StoreWorld.error(405, "Proxy call failed (405)"),
        StoreWorld.error(410, "Proxy call failed (410)"),
        StoreWorld.error(401, "Proxy call failed (401)"),
        StoreWorld.error(402, "Proxy call failed (402)"),
    ])
    func itWaits(_ away: XRPCError) async {
        let world = StoreWorld()
        await world.signIn()
        world.services.fail { $0.writes ? away : nil }
        let run = world.create(.number, "run")
        await world.flush()
        #expect(world.queuedKeys == ["put number/run"] && world.sync.pending == 1 && !world.sync.syncing)
        #expect(world.messages.isEmpty && !world.store.wasRefused(run.uri) && world.store.trackers.map(\.rkey) == ["run"])
        world.services.answer()
        await world.flush()
        #expect(world.queued.isEmpty && world.sync.pending == 0 && onHost(world, "run"))
    }

    @Test(arguments: [
        StoreWorld.error(404, "Could not find repo", code: "RepoNotFound"),
        StoreWorld.error(404, "Could not find repo", code: "InvalidRequest"),
        StoreWorld.error(404, "Record not found", code: "NotFound"),
        StoreWorld.error(403, "This account may not write here", code: "Forbidden"),
        StoreWorld.error(401, "Authentication Required", code: "AuthenticationRequired"),
        StoreWorld.error(413, "Proxy call failed (413)"),
        StoreWorld.error(400, "Record was at bafy", code: "InvalidSwap"),
    ])
    func theHostsOwnWordIsFinal(_ no: XRPCError) async {
        let world = StoreWorld()
        await world.signIn()
        world.services.fail { $0.writes ? no : nil }
        let run = world.create(.number, "run")
        await world.flush()
        #expect(world.queued.isEmpty && world.store.wasRefused(run.uri) && world.messages.count == 1)
        #expect(world.store.trackers.isEmpty)
    }

    /// Its private part waits with it, and nothing else does.
    @Test func itHoldsUpNothingButItsPart() async {
        let world = await PartsWorld.signedIn()
        world.offline()
        let rkey = world.add([("km", 40), ("hr", 177)], on: "2026-10-08")
        world.app.create(.number, "water")
        world.app.create(.number, "tea")
        world.down.rkeys = [rkey: 404]
        world.services.forgetCalls()
        await world.drain()
        #expect(onHost(world.app, "water") && onHost(world.app, "tea"))
        #expect(world.at(rkey) == PartsWorld.At(entry: false, part: false, left: ["entry", "entryPart"]))
        #expect(world.app.messages.isEmpty && world.row(rkey) != nil)
        // It is asked again when something else is, never over and over by itself.
        world.app.timers.advance(ms: 60000) // the offline writes' own flush
        await world.app.settle()
        let asked = world.services.writes.count
        world.app.timers.advance(ms: 60000)
        await world.app.settle()
        #expect(world.services.writes.count == asked)
        world.down.rkeys = [:]
        await world.drain()
        #expect(world.sent(rkey) == ["put entry", "put entryPart"] && world.app.queued.isEmpty)
        #expect(PartsWorld.words(world.hostPart(rkey)?["fields"]) == ["hr 177"])
    }

    /// A host that is away is asked about a few of them, not every one, and
    /// the next pass starts with the others.
    @Test func aFewAtATime() async {
        let world = StoreWorld()
        await world.signInThenOffline()
        for n in 1 ... 12 { world.create(.number, "t\(n)") }
        world.services.fail { $0.writes ? Self.bare : nil }
        world.services.forgetCalls()
        world.network.isOnline = true
        await world.flush()
        #expect(world.services.writes.count == 3 && world.queued.count == 12)
        await world.flush()
        #expect(Set(world.services.writes.compactMap(\.rkey)).count == 6 && world.services.writes.count == 6)
        world.services.answer()
        await world.flush()
        #expect(world.queued.isEmpty && world.host.records(did: V.me, collection: TrackerCollection.number.nsid).count == 12)
    }

    /// However many never get through, each of the others is asked.
    @Test func moreThanAFewThatNeverGoThrough() async {
        let world = StoreWorld()
        await world.signInThenOffline()
        for rkey in ["a", "b", "c", "d", "e"] { world.create(.number, rkey) }
        world.services.fail { $0.writes ? Self.bare : nil }
        world.network.isOnline = true
        for _ in 1 ... 2 { await world.flush() } // every one of them, once
        world.services.fail { $0.writes && ["a", "b", "c"].contains($0.rkey) ? Self.bare : nil }
        for _ in 1 ... 2 { await world.flush() }
        #expect(onHost(world, "d") && onHost(world, "e"))
        #expect(Set(world.queuedKeys) == ["put number/a", "put number/b", "put number/c"] && world.messages.isEmpty)
    }

    /// A space's host with no such method has said so, and one that is away hasn't.
    @Test func aSpacesHost() async {
        for (answer, isKept) in [(StoreWorld.error(501, "Method Not Implemented", code: "MethodNotImplemented"), false),
                                 (Self.bare, false), (StoreWorld.error(404, "com.atproto.space.putRecord failed (HTTP 404)"), true)] {
            let world = StoreWorld()
            world.allowSpaces()
            await world.signIn()
            world.services.fail { $0.writes ? answer : nil }
            world.store.enqueue([V.op("a", "number", "pulse", ["name": "Pulse"], space: V.personal, ts: 1)])
            await world.flush()
            #expect(world.queued.count == (isKept ? 1 : 0), "\(answer.message)")
        }
    }

    /// Kept by a phone that can't store it either: that is said, as for one
    /// the host never answered.
    @Test func onAFullDisk() async {
        let world = StoreWorld()
        await world.signIn()
        world.device.log.failsWrites = true
        world.services.fail { $0.writes ? Self.bare : nil }
        world.create(.number, "run")
        #expect(world.messages.isEmpty)
        await world.flush()
        #expect(world.messages == ["Couldn’t queue an offline change."] && world.queuedKeys == ["put number/run"])
    }
}
