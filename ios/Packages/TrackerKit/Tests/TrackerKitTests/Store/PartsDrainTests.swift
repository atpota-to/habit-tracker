// What a pass sends of a form's rows, and what it leaves when the host turns
// one down (docs/ios/port/02-store.md §3.4, §3.5, vectors §5.31's world SW;
// `check-spaces.mjs` "the store: the drain sends a part only after the write
// it follows", "a refused write never lands half", "a refused write and its
// parts, write by write"): a part never goes before its entry, and no refusal
// takes a private value with it.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct PartsDrainTests {
    typealias V = StoreVectors
    typealias World = PartsWorld
    typealias Outcome = PartsWorld.Outcome

    static let ride = PartsWorld.ride

    // MARK: The order a pass sends in

    @Test func aPartGoesAfterItsEntry() async {
        let world = await World.signedIn()
        world.offline()
        let rkey = world.add([("km", 40), ("hr", 177)], on: "2026-10-08"), part = world.op("entryPart", rkey)
        world.edit(rkey, note: "Windy")
        #expect(part != nil && world.op("entryPart", rkey) == part && part?.ts ?? 0 < world.op("entry", rkey)?.ts ?? 0)
        // Not while the entry's put keeps failing.
        world.down.writes = [.entry: 502]
        world.services.forgetCalls()
        await world.drain()
        await world.drain()
        #expect(world.services.writes.count { $0.rkey == rkey } == 2 && world.sent(rkey).isEmpty)
        #expect(world.at(rkey) == World.At(entry: false, part: false, left: ["entry", "entryPart"]))
        world.down.writes = [:]
        await world.drain()
        #expect(world.sent(rkey) == ["put entry", "put entryPart"] && world.app.queued.isEmpty)
        #expect(World.words(world.hostPart(rkey)?["fields"]) == ["hr 177"] && world.hostEntry(rkey)?["note"] == "Windy")
    }

    static let home: JSONObject = ["$type": "to.atpota.tracker.folder", "name": "Home", "visibility": "unlisted", "members": [.string(ride)],
                                   "createdAt": .string(World.t0), "updatedAt": .string(World.t0)]
    static let homePart: JSONObject = ["$type": "to.atpota.tracker.folderPart", "folder": .string(V.uri("folder", "home")),
                                       "members": [.string(ride)], "createdAt": .string(World.t0)]

    /// Queued in any order: a part after its entry and its tracker, an area's
    /// after its folder, the rest in place.
    @Test func whateverTheQueueSays() async {
        let world = await World.signedIn()
        world.services.forgetCalls()
        world.queue(V.op("a", "entryPart", "q1", World.part("q1", [("hr", 131)]), space: V.personal, ts: 1000),
                    V.op("b", "folderPart", "home", Self.homePart, space: V.personal, ts: 1001),
                    V.op("c", "entry", "q1", World.entry([("km", 5)], on: "2026-10-09"), ts: 1002),
                    V.op("d", "dataset", "ride", world.hostRecord("dataset", "ride") ?? [:], ts: 1003),
                    V.op("e", "folder", "home", Self.home, ts: 1004),
                    V.op("f", "entry", "q2", World.entry([("km", 6)], on: "2026-10-09"), ts: 1005))
        await world.drain()
        #expect(world.sent() == ["put entry/q1", "put dataset/ride", "put entryPart/q1", "put folder/home", "put folderPart/home", "put entry/q2"])
    }

    @Test func anAreasPartWaitsToo() async {
        let world = await World.signedIn()
        world.services.forgetCalls()
        world.down.writes = [.folder: 502]
        world.queue(V.op("a", "folderPart", "home", Self.homePart, space: V.personal, ts: 1000), V.op("b", "folder", "home", Self.home, ts: 1001))
        await world.drain()
        await world.drain()
        #expect(world.sent().isEmpty && world.at("home").left == ["folder", "folderPart"])
        world.down.writes = [:]
        await world.drain()
        #expect(world.sent() == ["put folder/home", "put folderPart/home"] && world.app.queued.isEmpty)
    }

    // MARK: A refused write never lands half

    @Test func aNewRowRefused() async {
        let world = await World.signedIn()
        world.offline()
        let rkey = world.add([("km", 41), ("hr", 178)], on: "2026-10-10")
        #expect(await world.refused(rkey) == Outcome(joined: false))
        #expect(world.hostEntry(rkey) == nil && world.row(rkey) == nil && !world.isHeld(rkey))
    }

    @Test func anEditRefused() async {
        let world = await World.signedIn()
        world.offline()
        world.edit("r1", [("km", 11), ("hr", 199)])
        #expect(await world.refused("r1") == .kept150)
    }

    @Test func aDeleteRefused() async {
        let world = await World.signedIn()
        world.offline()
        world.delete("r1")
        #expect(await world.refused("r1") == .kept150 && world.hostEntry("r1") != nil)
    }

    /// An older part put may follow an entry that landed; an older delete
    /// goes with the refusal, however old.
    @Test func aPartOlderThanTheRefusedPut() async {
        let world = await World.signedIn()
        world.queue(V.op("a", "entryPart", "r2", World.part("r2", [("hr", 165)]), space: V.personal, ts: 1000),
                    V.op("b", "entry", "r2", World.entry([("km", 13)], on: "2026-10-02"), ts: 1001))
        #expect(await world.refused("r2") == Outcome(sent: ["put entryPart"], host: ["hr 165"], hr: 165))
        world.queue(V.delete("c", "entryPart", "r2", space: V.personal, ts: 3000),
                    V.op("d", "entry", "r2", World.entry([("km", 14)], on: "2026-10-02"), ts: 3001))
        #expect(await world.refused("r2") == Outcome(host: ["hr 165"], hr: 165))
    }

    @Test func aRefusedAreaTakesItsPart() async {
        let world = await World.signedIn()
        world.services.forgetCalls()
        world.queue(V.op("a", "folder", "home", Self.home, ts: 2000), V.op("b", "folderPart", "home", Self.homePart, space: V.personal, ts: 2001))
        await world.refuse(.folder)
        #expect(world.sent("home").isEmpty && world.app.queued.isEmpty && world.hostRecord("folderPart", "home", space: V.personal) == nil)
    }

    // MARK: Write by write

    /// Heart rate made Public, and saved: an edit then moves it to the entry and deletes the part.
    private func worldWithHrPublic() async -> World {
        let world = await World.signedIn()
        world.setColumn("hr", "public")
        await world.drain()
        return world
    }

    /// The later edit's op carries the first's stamp, and takes the part's delete with it.
    @Test func twoEditsAsOneOp() async throws {
        let world = await worldWithHrPublic()
        world.offline()
        world.edit("r1", note: "one")
        let first = try #require(world.op("entry", "r1")), delete = try #require(world.op("entryPart", "r1"))
        #expect(delete.type == .delete)
        world.edit("r1", note: "two")
        let second = try #require(world.op("entry", "r1"))
        #expect(world.op("entryPart", "r1")?.id == delete.id && delete.ts < second.ts && second.since == first.ts)
        #expect(await world.refused("r1") == .kept150)
    }

    /// The same where the first edit's put was tried and failed.
    @Test func aFailureBetweenTwoEdits() async {
        let world = await worldWithHrPublic()
        world.down.writes = [.entry: 502]
        world.edit("r1", note: "one")
        await world.drain()
        world.edit("r1", note: "two")
        #expect(await world.refused("r1") == .kept150)

        // A part's put riding with it may have a landed entry to follow: it is sent.
        let put = await World.signedIn()
        put.down.writes = [.entry: 502]
        put.edit("r1", [("km", 10), ("hr", 199)])
        await put.drain()
        put.edit("r1", note: "two")
        #expect(await put.refused("r1") == Outcome(sent: ["put entryPart"], host: ["hr 199"], hr: 199))
    }

    /// The refused edit's value goes, and the one that rode with the entry that landed is sent.
    @Test func anEditOverAPartStillWaiting() async {
        let world = await World.signedIn()
        world.offline()
        let rkey = world.add([("km", 42), ("hr", 177)], on: "2026-10-11")
        world.down.space = 502
        await world.drain()
        world.down.space = nil
        #expect(world.at(rkey) == World.At(entry: true, part: false, left: ["entryPart"]))
        world.offline()
        world.edit(rkey, [("km", 42), ("hr", 188)])
        #expect(await world.refused(rkey) == Outcome(sent: ["put entryPart"], host: ["hr 177"], hr: 177))
    }

    @Test func anEditWhileTheEntryIsOut() async {
        let world = await World.signedIn()
        world.offline()
        let rkey = world.add([("km", 43), ("hr", 177)], on: "2026-10-12")
        let put = world.services.hold { $0.puts(.entry) && $0.rkey == rkey }
        world.online()
        let pass = Task { await world.store.flush() }
        await world.app.settle()
        #expect(put.isWaiting)
        world.edit(rkey, [("km", 43), ("hr", 188)])
        world.down.space = 502
        put.open()
        await pass.value
        world.down.space = nil
        #expect(world.at(rkey) == World.At(entry: true, part: false, left: ["entry", "entryPart"]))
        #expect(await world.refused(rkey) == Outcome(sent: ["put entryPart"], host: ["hr 177"], hr: 177))
    }

    /// Edited again while the put that is refused is out: the part waits for the newer write.
    @Test(arguments: [true, false])
    func superseded(refusedToo: Bool) async {
        let world = await worldWithHrPublic()
        world.offline()
        world.edit("r1", note: "one")
        let put = world.services.hold { $0.puts(.entry) && $0.rkey == "r1" }
        world.services.forgetCalls()
        world.online()
        let pass = Task { await world.store.flush() }
        await world.app.settle()
        #expect(put.isWaiting)
        world.edit("r1", note: "two")
        put.open(StoreWorld.error(400))
        await pass.value
        #expect(world.sent("r1").isEmpty && world.at("r1") == World.At(entry: true, part: true, left: ["entry", "entryPart"]))
        if refusedToo {
            #expect(await world.refused("r1") == .kept150)
        } else {
            await world.drain()
            await world.reload()
            #expect(world.outcome("r1") == Outcome(sent: ["put entry", "delete entryPart"], hr: 150, joined: false))
            #expect(World.words(world.hostEntry("r1")?["fields"]) == ["km 10", "hr 150"] && world.hostEntry("r1")?["note"] == "two")
        }
    }

    /// A refusal's decision can't be left half made here: a sign-out comes
    /// before the answer, and the write is sent again, or after the decision.
    @Test(arguments: [true, false])
    func aSignOutBeforeTheRefusal(refusedAgain: Bool) async {
        let world = await worldWithHrPublic()
        world.offline()
        world.edit("r1", note: "windy")
        let put = world.services.hold { $0.puts(.entry) && $0.rkey == "r1" }
        world.services.forgetCalls()
        world.online()
        let pass = Task { await world.store.flush() }
        await world.app.settle()
        #expect(put.isWaiting)
        world.store.reset()
        put.open(StoreWorld.error(400))
        await pass.value
        #expect(world.sent("r1").isEmpty && world.at("r1") == World.At(entry: true, part: true, left: ["entry", "entryPart"]))

        if refusedAgain { world.down.writes = [.entry: 400] }
        await world.signIn()
        await world.drain()
        world.down.writes = [:]
        await world.reload()
        #expect(world.outcome("r1") == (refusedAgain ? .kept150 : Outcome(sent: ["put entry", "delete entryPart"], hr: 150, joined: false)))
        #expect(World.words(world.hostEntry("r1")?["fields"]) == (refusedAgain ? ["km 10"] : ["km 10", "hr 150"]))
    }

    /// The part's op leaves the queue's file before the refused one: a phone
    /// that stops between the two decides it again.
    @Test func thePartGoesFirst() async {
        let world = await worldWithHrPublic()
        world.offline()
        world.edit("r1", note: "gusty")
        let before = world.log.count
        world.down.writes = [.entry: 400]
        world.online()
        await world.store.flush()
        world.store.reset()
        let dropped = world.log.dropFirst(before).filter { $0.contains("::r1") }.map { $0.contains("entryPart") ? "part" : "entry" }
        #expect(dropped == ["part", "entry"] && world.app.queued.isEmpty)
        world.down.writes = [:]
        await world.signIn()
        #expect(await world.refused("r1") == .kept150)
    }

    // MARK: The queue's stamps

    /// A pass that stopped before a row's write leaves it unsent, so an edit
    /// over it is still the same write: refused, neither edit's value is kept.
    @Test func anEditOverAWriteThePassNeverSent() async throws {
        let world = await World.signedIn()
        world.offline()
        world.edit("r1", note: "first in the queue")
        world.edit("r2", [("km", 12), ("hr", 161)])
        let since = try #require(world.op("entry", "r2")?.since)
        world.down.rkeys = ["r1": 503]
        await world.drain()
        #expect(world.sent().isEmpty)
        world.offline()
        world.down.rkeys = [:]
        world.edit("r2", [("km", 13), ("hr", 162)])
        #expect(world.op("entry", "r2")?.since == since)
        await world.refuse()
        #expect(world.kept("r2") == World.Kept(host: 160, row: 160))
    }

    /// A phone whose clock was set back between two writes of a row: the
    /// second is still stamped after the part waiting there, so the part's
    /// value is never taken for a newer one.
    @Test func aClockSetBack() async throws {
        let world = await World.signedIn(), rkey = await world.landedRow()
        let part = try #require(world.op("entryPart", rkey))
        world.app.clock.advance(seconds: -3600)
        world.edit(rkey, note: "earlier")
        let entry = try #require(world.op("entry", rkey))
        #expect(world.op("entryPart", rkey)?.id == part.id)
        let since = try #require(entry.since), tag = try #require(part.versions?.last?.tag)
        #expect(entry.ts < part.ts && since > tag)
        await world.refuse()
        #expect(world.kept(rkey) == World.Kept(host: 150, row: 150))
    }

    /// The same with the part written again beside it, the two in one batch.
    @Test func aClockSetBackBeforeABatch() async throws {
        let world = await World.signedIn(), rkey = await world.landedRow()
        let tag = try #require(world.op("entryPart", rkey)?.versions?.last?.tag)
        world.app.clock.advance(seconds: -3600)
        world.edit(rkey, [("km", 11), ("hr", 199)])
        let since = try #require(world.op("entry", rkey)?.since)
        #expect(since > tag && world.op("entryPart", rkey)?.versions?.map(\.tag) == [tag, since])
        await world.refuse()
        #expect(world.kept(rkey) == World.Kept(host: 150, row: 150))
    }
}
