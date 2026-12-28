// Counting your Bluesky follows and blocks here, live (docs/ios/port/
// 27-bluesky-graph.md §3; `scripts/check-bsky-graph.mjs`, the store): what is read,
// what is written, and what a read that fails, or comes late, leaves.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, two = "did:plc:two"
private let mira = "did:plc:mira", jo = "did:plc:jo", kim = "did:plc:kim", far = "did:plc:far", rude = "did:plc:rude"

extension StoreWorld {
    /// The account's Bluesky lists, in the order Bluesky gives them, and who of
    /// everyone uses this app.
    func bluesky(follows: [String] = [], blocks: [String] = [], here: Set<String>?, of did: String = StoreWorld.me) {
        for (kind, list) in [(BskyGraph.Kind.follow, follows), (.block, blocks)] {
            for row in host.records(did: did, collection: kind.nsid) { host.remove(did: did, collection: kind.nsid, rkey: row.rkey) }
            for (i, subject) in list.enumerated() {
                host.put(["subject": .string(subject)], did: did, collection: kind.nsid, rkey: "3k\(1999 - i)")
            }
        }
        services.sayHere(here)
    }

    func prefer(_ graph: JSONValue, of did: String = StoreWorld.me) {
        host.put(["$type": .string(TrackerCollection.preferences.nsid), "theme": "dark", "bskyGraph": graph, "createdAt": "2026-01-01T00:00:00.000Z"],
                 did: did, collection: TrackerCollection.preferences.nsid, rkey: "self")
    }

    /// What the host has of the setting.
    func keptGraph(of did: String = StoreWorld.me) -> JSONValue? {
        host.record(did: did, collection: TrackerCollection.preferences.nsid, rkey: "self")?.value["bskyGraph"]
    }

    var graph: [Set<String>] { [Set(store.graph.follows), Set(store.graph.blocks)] }
    /// The Bluesky lists read, in order.
    var listsRead: [String] { services.calls.filter { $0.collection.hasPrefix("app.bsky.graph.") }.map { "\($0.did) \($0.collection.dropFirst(15))" } }
    func hasGraph(of did: String = StoreWorld.me) -> Bool { device.kv.string(forKey: "tracker-bsky-graph-\(did)") != nil }
}

@MainActor @Suite struct BskyGraphStoreTests {
    static let both: JSONValue = ["follows": true, "blocks": true]

    /// Turned on, followed, blocked and undone here, and nothing of Bluesky's
    /// written.
    @Test func followedAndUndoneHere() async throws {
        let world = StoreWorld(), store = world.store
        world.host.put(["theme": "dark", "createdAt": "2026-01-01T00:00:00.000Z"], did: me, collection: TrackerCollection.preferences.nsid, rkey: "self")
        world.host.put(["subject": .string(kim)], did: me, collection: TrackerCollection.follow.nsid, rkey: "a")
        world.bluesky(follows: [mira, jo, far], blocks: [rude], here: [mira, jo, kim, rude])
        await world.signIn()
        #expect(world.graph == [[kim], []] && world.listsRead.isEmpty, "off: Bluesky isn’t asked")

        #expect(await store.setBskyGraph(follows: true, blocks: true, read: .init(follows: [mira, jo, far], blocks: [rude], here: [mira, jo, kim, rude])))
        #expect(world.graph == [[jo, kim, mira], [rude]], "on: at once, from what the screen had read")
        #expect(store.isFollowing(far) && store.isBlocked(rude) && store.blockedDids == [rude], "and about one person")
        #expect(store.blueskyHas(.follow, mira) && !store.blueskyHas(.follow, kim))
        await world.flush()
        #expect(world.keptGraph() == Self.both && store.preferences?.value["theme"] == "dark", "the rest of the settings stay")

        store.unfollowHere(mira, who: "Mira")
        #expect(world.graph[0] == [jo, kim])
        #expect(world.toasts.toasts.map(\.message) == ["Unfollowed Mira here. You still follow them on Bluesky."])
        store.unfollowHere(kim, who: nil)
        #expect(world.graph[0] == [jo] && world.toasts.toasts.count == 1, "one of this app’s own: nothing to say")
        store.unblockUser(rude)
        #expect(world.graph[1].isEmpty && !store.isBlocked(rude))
        await world.flush()
        #expect(world.keptGraph() == ["follows": true, "blocks": true, "unfollowed": [.string(mira)], "unblocked": [.string(rude)]])
        #expect(world.host.records(did: me, collection: TrackerCollection.follow.nsid).isEmpty)

        store.followUser(mira)
        store.blockUser(rude)
        await world.flush()
        #expect(world.graph == [[jo, mira], [rude]] && world.keptGraph() == Self.both, "taken back")
        #expect(store.follows.isEmpty && store.blocks.isEmpty, "no record of our own needed")

        store.blockUser(jo)
        await world.flush()
        #expect(world.graph == [[mira], [jo, rude]] && store.blocks.map { $0.value["subject"] } == [.string(jo)], "blocked here: the follow goes too")
        store.unblockUser(jo)
        await world.flush()
        #expect(world.graph == [[mira], [rude]], "and doesn’t come back with the unblock")
        #expect(world.services.writes.count > 5 && world.services.writes.allSatisfy { $0.collection.hasPrefix("app.ethogram.") })

        await store.setBskyGraph(follows: false, blocks: false)
        await world.flush()
        #expect(world.graph == [[], []] && store.bsky == nil && !world.hasGraph(), "off: this device lets go of the lists")
        #expect(world.keptGraph()?.objectValue?["unfollowed"] == [.string(jo)], "and who you unfollowed here is remembered")
    }

    /// Read again at each start, and a failure never taken for "nobody".
    @Test func aReadThatFailsKeepsWhatWasHeld() async throws {
        let first = StoreWorld()
        first.prefer(["follows": true, "blocks": true, "unfollowed": [.string(jo)]])
        first.bluesky(follows: [mira, jo], blocks: [rude], here: [mira, jo, rude])
        await first.signIn()
        await first.settle { first.store.bskyAt != nil }
        #expect(first.graph == [[mira], [rude]] && first.listsRead.sorted() == ["\(me) block", "\(me) follow"])
        #expect(first.hasGraph() && first.store.ownGraph(.follow) == .known && first.store.ownGraph(.block, fresh: true) == .known)

        // The next day, their host is away.
        let world = StoreWorld(on: first.device, services: first.services, launch: 1), store = world.store
        world.services.forgetCalls()
        world.bluesky(follows: [mira, kim], blocks: [], here: nil)
        world.services.fail { $0.collection.hasPrefix("app.bsky.graph.") ? StoreWorld.error(502) : nil }
        await world.signIn()
        await world.settle { store.bskyFailed }
        #expect(world.graph == [[mira], [rude]] && store.bskyAt == nil, "what this device had stays")
        #expect(store.ownGraph(.block) == .known && store.ownGraph(.block, fresh: true) == .failed, "and isn’t called whole where a new one matters")
        world.services.answer()
        await store.syncBskyGraph()
        #expect(world.graph == [[mira], []] && !store.bskyFailed, "read again; an AppView that can’t say keeps who was here")
        #expect(store.isFollowing(kim), "and someone new is followed")
        world.services.forgetCalls()
        await store.syncBskyGraph()
        #expect(world.listsRead.isEmpty, "not again at once")
        world.clock.advance(seconds: 31 * 60)
        await store.syncBskyGraph()
        #expect(world.listsRead.count == 2, "but after a while")
    }

    /// A read that comes back after another account signed in gives it nothing.
    @Test func aReadThatComesTooLate() async throws {
        let world = StoreWorld(), store = world.store
        world.prefer(Self.both)
        world.bluesky(follows: [mira], blocks: [rude], here: [mira, rude, jo])
        world.prefer(["follows": true, "blocks": false], of: two)
        world.bluesky(follows: [jo], here: [mira, rude, jo], of: two)
        let gate = world.services.hold { $0.did == me && $0.collection == BskyGraph.Kind.follow.nsid }
        await world.signIn()
        await world.settle { gate.isWaiting }
        store.reset()
        await world.signIn(two)
        await world.settle { store.bskyAt != nil }
        gate.open()
        await world.settle()
        #expect(world.graph == [[jo], []] && !world.hasGraph() && world.hasGraph(of: two))
    }

    /// The lists aren't in the snapshot, and signing out for good takes them.
    @Test func whatThisDeviceKeeps() async throws {
        let world = StoreWorld(), store = world.store
        world.prefer(Self.both)
        world.bluesky(follows: [mira], blocks: [rude], here: [mira])
        await world.signIn()
        await world.settle { store.bskyAt != nil }
        await store.setBskyGraph(follows: true, blocks: false, read: .init(follows: [mira], blocks: [rude], here: [mira]))
        await world.settle()
        #expect(world.graph == [[mira], []] && !store.isBlocked(rude))
        #expect(world.device.kv.string(forKey: "tracker-bsky-graph-\(me)")?.contains(rude) == false, "only the list that counts is kept")
        store.persistNow()

        let next = StoreWorld(on: world.device, services: world.services, launch: 1)
        next.network.isOnline = false
        next.sync.set(online: false)
        next.store.initialize(did: me, handle: "me.test")
        await next.settle()
        #expect(next.store.graph.follows == [mira], "drawn before anything is read")
        next.store.reset(forgetSnapshot: true)
        #expect(!next.hasGraph())
    }

    @Test func offlineItWaits() async throws {
        let world = StoreWorld(), store = world.store
        world.prefer(Self.both)
        world.bluesky(follows: [mira], blocks: [], here: [mira])
        await world.signIn()
        await world.settle { store.bskyAt != nil }
        world.network.isOnline = false
        world.sync.set(online: false)
        store.unfollowUser(mira)
        #expect(world.graph == [[], []] && world.queuedKeys == ["put preferences/self"])
    }

    // MARK: Offering them

    @Test func whetherItIsOffered() async throws {
        let world = StoreWorld(), store = world.store
        world.bluesky(follows: [mira], blocks: [], here: nil)
        await world.signIn()
        await store.askGraphOffered()
        #expect(!store.isGraphOffered && world.listsRead.isEmpty)
        #expect(await store.findBskyGraph() == .unavailable && world.listsRead.isEmpty, "no list is read for nothing")
        world.services.sayHere([])
        await store.askGraphOffered()
        #expect(store.isGraphOffered)
    }

    @Test func whatWasFoundStandsAWhile() async throws {
        let world = StoreWorld(), store = world.store
        world.bluesky(follows: [mira, far], blocks: [], here: [mira])
        await world.signIn()
        let found = BskyGraph.Found.found(.init(follows: [mira, far], blocks: [], here: [mira]))
        #expect(await store.findBskyGraph() == found && store.isGraphOffered)
        world.services.forgetCalls()
        #expect(await store.findBskyGraph() == found && world.listsRead.isEmpty)
        world.bluesky(here: [mira])
        world.clock.advance(seconds: 6 * 60)
        #expect(await store.findBskyGraph() == .nobody)
    }

    @Test func aListThatCouldNotBeRead() async throws {
        let world = StoreWorld(), store = world.store
        world.bluesky(follows: [mira], blocks: [rude], here: [mira])
        await world.signIn()
        world.services.fail { $0.collection == BskyGraph.Kind.block.nsid ? StoreWorld.error(502) : nil }
        #expect(await store.findBskyGraph() == .failed)
        world.services.answer()
        #expect(await store.findBskyGraph() == .found(.init(follows: [mira], blocks: [rude], here: [mira])), "and is asked again")
    }
}
